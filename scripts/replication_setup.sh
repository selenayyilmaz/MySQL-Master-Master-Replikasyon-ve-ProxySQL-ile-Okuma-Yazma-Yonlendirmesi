#!/usr/bin/env bash
# İki yönlü (master-master) GTID replikasyonunu kurar, şemayı ve hesapları uygular.
#   1) repl hesabını iki node'da da binlog'a yazmadan açar (karşılıklı bağlanabilmek için)
#   2) node2 <- node1 ve node1 <- node2: CHANGE REPLICATION SOURCE ... SOURCE_AUTO_POSITION=1,
#      GET_SOURCE_PUBLIC_KEY=1; START REPLICA
#   3) sql/01_schema.sql ve sql/02_users_grants.sql'i node1'de çalıştırır (node2'ye replike olur)
#   4) node2 yetişene kadar bekler ve SHOW REPLICA STATUS özetini basar
# Kullanım: bash scripts/replication_setup.sh   (önce: docker compose up -d --build)
source "$(dirname "$0")/lib.sh"
require_running vtys-node1 vtys-node2 "$BENCH_CONTAINER"

REPL_USER=${REPL_USER:-repl}
REPL_PASSWORD=${REPL_PASSWORD:-Repl_Pass_2026}

log "node1 ve node2 healthy olana kadar bekleniyor"
wait_healthy vtys-node1
wait_healthy vtys-node2

# 1) repl hesabı: her node'da yerel (sql_log_bin=0), GTID üretmez
for n in node1 node2; do
  log "$n: '$REPL_USER' hesabı oluşturuluyor (binlog dışı)"
  node_sql "$n" <<SQL
SET sql_log_bin=0;
CREATE USER IF NOT EXISTS '${REPL_USER}'@'%' IDENTIFIED BY '${REPL_PASSWORD}';
GRANT REPLICATION SLAVE ON *.* TO '${REPL_USER}'@'%';
SQL
done

# 2) replikasyon: set_source <replika> <kaynak>
set_source() {
  log "$1 <- $2 replikasyonu kuruluyor"
  node_sql "$1" -e "STOP REPLICA" 2>/dev/null || true
  node_sql "$1" <<SQL
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='$2',
  SOURCE_PORT=3306,
  SOURCE_USER='${REPL_USER}',
  SOURCE_PASSWORD='${REPL_PASSWORD}',
  SOURCE_AUTO_POSITION=1,
  GET_SOURCE_PUBLIC_KEY=1;
START REPLICA;
SQL
}

wait_replica() {  # IO ve SQL thread'leri 'Yes' olana kadar bekle
  local n=$1 i=0 st
  while true; do
    st=$(node_sql "$n" -e "SHOW REPLICA STATUS\G" | tr -d '\r' \
         | grep -E 'Replica_(IO|SQL)_Running:' | awk '{print $2}' | tr '\n' ' ')
    [[ "$st" == "Yes Yes " ]] && break
    (( i++ >= 60 )) && die "$n replikasyonu 60 sn içinde başlamadı (IO/SQL: $st)"
    sleep 1
  done
  log "$n: IO ve SQL thread çalışıyor"
}

set_source node2 node1    # Node 2, Node 1'den alır
set_source node1 node2    # Node 1, Node 2'den alır
wait_replica node2
wait_replica node1

# 3) şema ve hesaplar: yalnızca node1'de çalıştırılır, node2'ye replike olur
log "node1: sql/01_schema.sql uygulanıyor"
node_sql node1 < "$ROOT_DIR/sql/01_schema.sql"
log "node1: sql/02_users_grants.sql uygulanıyor"
node_sql node1 < "$ROOT_DIR/sql/02_users_grants.sql"

# 4) node2'nin node1'deki her işlemi uygulamasını bekle
GTID=$(node_sql node1 -N -B -e "SELECT REPLACE(@@GLOBAL.gtid_executed, '\n', '')" | tr -d '\r')
log "node2 yetişiyor (GTID bekleniyor)"
rc=$(node_sql node2 -N -B -e "SELECT WAIT_FOR_EXECUTED_GTID_SET('$GTID', 60)" | tr -d '\r')
[[ "$rc" == "0" ]] || die "node2, node1'in işlemlerini 60 sn içinde uygulayamadı"

for n in node1 node2; do
  echo; echo "--- $n: SHOW REPLICA STATUS (özet) ---"
  node_sql "$n" -e "SHOW REPLICA STATUS\G" | tr -d '\r' \
    | grep -E 'Source_Host|Replica_(IO|SQL)_Running:|Seconds_Behind_Source|Last_(IO|SQL)_Error:|Executed_Gtid_Set'
done
echo
log "Replikasyon hazır. Sonraki adım: bash scripts/proxysql_setup.sh"
