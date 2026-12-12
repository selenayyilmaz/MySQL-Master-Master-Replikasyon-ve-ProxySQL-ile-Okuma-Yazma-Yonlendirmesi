#!/usr/bin/env bash
# Baseline ve performans testleri (AC-07, AC-09).
# Aynı sysbench iş yükü iki mimaride çalıştırılır:
#   proxysql : bench -> ProxySQL:6033 -> node1 (HG10 yazma) / node2 (HG20 okuma)
#   baseline : bench -> baseline:3306 (tek MySQL node)
# Her koşuda sysbench çıktısı + docker stats CPU örnekleri kaydedilir.
# Analiz ve grafikler: python tests/perf/analyze.py results/perf/<koşu>
#
# Kullanım: tests/perf/run_bench.sh [proxysql|baseline|all]   (varsayılan: all)
source "$(dirname "$0")/../../scripts/lib.sh"

TARGETS=${1:-all}
[[ $TARGETS == all ]] && TARGETS="baseline proxysql"
RUN_DIR="$RESULTS_DIR/perf/$(stamp)"; mkdir -p "$RUN_DIR"
read -r -a THREADS   <<< "$BENCH_THREADS"
read -r -a WORKLOADS <<< "$BENCH_WORKLOADS"

# Tüm koşularda ortak sysbench parametreleri
# --auto_inc=off: id'ler 1..N açıkça yazılır. Node'larda auto_increment_increment=2
#   olduğundan aksi halde id'ler 1,3,5.. olur ve point select'lerin yarısı boş döner.
# --db-ps-mode=disable: iki mimaride de düz metin sorgu (ProxySQL kuralları regex ile eşleşir).
COMMON=(--db-driver=mysql --mysql-db="$BENCH_DB" --tables="$BENCH_TABLES"
        --table-size="$BENCH_TABLE_SIZE" --auto_inc=off --db-ps-mode=disable)
RUN_OPTS=(--time="$BENCH_TIME" --report-interval=10 --percentile=95
          --mysql-ignore-errors=all --skip_trx="$BENCH_SKIP_TRX")

{
  echo "tarih=$(ts)"
  echo "hedefler=$TARGETS"
  echo "is_yukleri=${WORKLOADS[*]}"
  echo "thread=${THREADS[*]}"
  echo "sure_sn=$BENCH_TIME tablo=$BENCH_TABLES tablo_boyutu=$BENCH_TABLE_SIZE skip_trx=$BENCH_SKIP_TRX"
  echo "mysql_image=$MYSQL_IMAGE proxysql_image=$PROXYSQL_IMAGE"
  echo "host_cpu=$(nproc 2>/dev/null || echo ?)"
} > "$RUN_DIR/meta.txt"

sb() { docker exec "$BENCH_CONTAINER" sysbench "$@"; }

prepare_data() {  # prepare_data <ddl_host>
  local host=$1
  log "[$host] $BENCH_DB veritabanı hazırlanıyor ($BENCH_TABLES x $BENCH_TABLE_SIZE satır)"
  node_sql "$host" <<SQL
DROP DATABASE IF EXISTS \`$BENCH_DB\`;
CREATE DATABASE \`$BENCH_DB\` CHARACTER SET utf8mb4;
CREATE USER IF NOT EXISTS '$BENCH_USER'@'%' IDENTIFIED BY '$BENCH_PASSWORD';
GRANT SELECT, INSERT, UPDATE, DELETE ON \`$BENCH_DB\`.* TO '$BENCH_USER'@'%';
SQL
  sb oltp_common "${COMMON[@]}" --mysql-host="$host" --mysql-port=3306 \
     --mysql-user=root --mysql-password="$MYSQL_ROOT_PASSWORD" --threads="$BENCH_TABLES" prepare \
     > "$RUN_DIR/prepare_$host.log" 2>&1 || { cat "$RUN_DIR/prepare_$host.log"; die "sysbench prepare başarısız"; }
}

wait_replicated() {  # node1'de hazırlanan verinin node2'ye ulaşmasını bekle
  local want="$BENCH_TABLE_SIZE" got i=0
  log "node2'ye replikasyon bekleniyor..."
  until got=$(node_sql node2 -N -B -e "SELECT COUNT(*) FROM \`$BENCH_DB\`.sbtest$BENCH_TABLES" 2>/dev/null) \
        && [[ "$got" == "$want" ]]; do
    (( i++ >= 300 )) && die "300 sn içinde node2'de $BENCH_DB.sbtest$BENCH_TABLES = $want satır olmadı (replikasyon çalışıyor mu?)"
    sleep 1
  done
  log "node2 güncel ($got satır)"
}

cpu_sampler() {  # cpu_sampler <csv> <konteyner...>  (arka planda çalışır)
  local out=$1; shift
  echo "epoch,container,cpu_pct,mem" > "$out"
  while true; do
    docker stats --no-stream --format '{{.Name}},{{.CPUPerc}},{{.MemUsage}}' "$@" 2>/dev/null \
      | sed "s/^/$(date +%s),/" >> "$out" || true
  done
}

run_target() {
  local arch=$1 host port containers ddl_host
  if [[ $arch == baseline ]]; then
    log "Baseline konteyneri başlatılıyor"
    (cd "$ROOT_DIR" && docker compose --profile baseline up -d baseline >/dev/null)
    wait_healthy vtys-baseline
    host=baseline; port=3306; ddl_host=baseline; containers=(vtys-baseline)
    prepare_data baseline
  else
    require_running vtys-node1 vtys-node2 "$PX_CONTAINER"
    host=proxysql; port=6033; ddl_host=node1; containers=(vtys-node1 vtys-node2 vtys-proxysql)
    prepare_data node1
    wait_replicated
  fi
  require_running "$BENCH_CONTAINER"

  for wl in "${WORKLOADS[@]}"; do
    for t in "${THREADS[@]}"; do
      local tag="${arch}_${wl}_t${t}"
      log "KOŞU $tag  ($BENCH_TIME sn)"
      [[ $arch == proxysql ]] && px_admin -e "SELECT COUNT(*) FROM stats_mysql_query_digest_reset" >/dev/null
      sleep 3   # sistem sakinleşsin
      cpu_sampler "$RUN_DIR/cpu_$tag.csv" "${containers[@]}" vtys-bench &
      local spid=$!
      sb "$wl" "${COMMON[@]}" "${RUN_OPTS[@]}" --threads="$t" \
         --mysql-host="$host" --mysql-port="$port" \
         --mysql-user="$BENCH_USER" --mysql-password="$BENCH_PASSWORD" run \
         > "$RUN_DIR/sysbench_$tag.log" 2>&1 || log "UYARI: sysbench çıkış kodu $? ($tag)"
      kill "$spid" 2>/dev/null; wait "$spid" 2>/dev/null || true
      if [[ $arch == proxysql ]]; then
        px_admin --table -e "SELECT hostgroup, COUNT(*) AS digest_sayisi, SUM(count_star) AS sorgu_sayisi
                             FROM stats_mysql_query_digest GROUP BY hostgroup ORDER BY hostgroup;" \
          > "$RUN_DIR/hostgroup_$tag.txt" 2>&1 || true
      fi
      grep -E 'queries:|transactions:|ignored errors:|avg:|95th' "$RUN_DIR/sysbench_$tag.log" | sed 's/^/    /' || true
    done
  done
}

log "Performans testi başlıyor -> $RUN_DIR"
for target in $TARGETS; do run_target "$target"; done
log "Bitti. Analiz için:  python tests/perf/analyze.py \"$(rel "$RUN_DIR")\""
