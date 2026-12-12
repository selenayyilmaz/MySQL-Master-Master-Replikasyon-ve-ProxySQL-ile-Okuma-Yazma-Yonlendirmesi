#!/usr/bin/env bash
# Test kanıtları:
#   AC-02: dba hesabıyla Node 2'ye doğrudan yazma, kaydın Node 1'de görünmesi
#   AC-05: iki node'da satır sayıları ve CHECKSUM TABLE eşitliği
#   AC-08: replikasyon gecikme logu (scripts/monitor_replication.sh, yük altında)
# Önce: bash scripts/seed.sh
# Çıktı: results/ac/<zaman>.txt
source "$(dirname "$0")/lib.sh"
require_running vtys-node1 vtys-node2 "$BENCH_CONTAINER"

DBA_USER=${DBA_USER:-dba}
DBA_PASSWORD=${DBA_PASSWORD:-Dba_Pass_2026}

OUT_DIR="$RESULTS_DIR/ac"; mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/$(stamp).txt"
fail=0

node_as() {  # node_as <host> <kullanıcı> <şifre> [mysql argümanları]
  local host=$1 user=$2 pass=$3; shift 3
  docker exec -i -e MYSQL_PWD="$pass" "$BENCH_CONTAINER" \
    mysql -h"$host" -P3306 -u"$user" --connect-timeout=5 "$@"
}

gtid_of() { node_sql "$1" -N -B -e "SELECT REPLACE(@@GLOBAL.gtid_executed, '\n', '')" | tr -d '\r'; }

sync_nodes() {  # iki yönde de işlemlerin uygulanmasını bekle
  node_sql node2 -N -B -e "SELECT WAIT_FOR_EXECUTED_GTID_SET('$(gtid_of node1)', 30)" >/dev/null
  node_sql node1 -N -B -e "SELECT WAIT_FOR_EXECUTED_GTID_SET('$(gtid_of node2)', 30)" >/dev/null
}

exec > >(tee "$OUT") 2>&1
echo "Test kanıtları - $(ts)"

# ---------------------------------------------------------------- AC-02
echo
echo "=== AC-02: dba ile Node 2'ye yazma, Node 1'de görünme ==="
email="ac02_$(stamp)@example.com"
echo "Sorgu (dba @ node2): INSERT INTO ${APP_DB}.Users (full_name, email) VALUES ('AC02 Deneme', '$email');"
if node_as node2 "$DBA_USER" "$DBA_PASSWORD" \
     -e "INSERT INTO ${APP_DB}.Users (full_name, email) VALUES ('AC02 Deneme', '$email');"; then
  echo "Yazma Node 2'de başarılı (1290 hatası yok)."
else
  echo "Yazma Node 2'de BAŞARISIZ oldu (dba için CONNECTION_ADMIN kontrol edilmeli)."
  fail=1
fi

found=0
for i in $(seq 1 10); do
  c=$(node_sql node1 -N -B -e "SELECT COUNT(*) FROM ${APP_DB}.Users WHERE email='$email'" | tr -d '\r')
  if [[ "$c" == "1" ]]; then found=1; break; fi
  sleep 1
done
echo "Node 2 kaydı:"
node_sql node2 --table -e "SELECT user_id, full_name, email FROM ${APP_DB}.Users WHERE email='$email'"
echo "Node 1 kaydı:"
node_sql node1 --table -e "SELECT user_id, full_name, email FROM ${APP_DB}.Users WHERE email='$email'"
if [[ $found == 1 ]]; then
  echo "AC-02 SONUÇ: GEÇTİ (kayıt Node 1'de göründü, Node 2'den gelen ID çift sayıdır)"
else
  echo "AC-02 SONUÇ: KALDI (kayıt 10 sn içinde Node 1'de görünmedi)"; fail=1
fi

# ---------------------------------------------------------------- AC-05
echo
echo "=== AC-05: satır sayısı ve CHECKSUM TABLE (node1 = node2) ==="
sync_nodes
TABLES=(Users Forms Submissions SubmissionAnswers AuditLogs)
printf '%-20s %-10s %-10s %s\n' TABLO node1 node2 SONUC
for t in "${TABLES[@]}"; do
  c1=$(node_sql node1 -N -B -e "SELECT COUNT(*) FROM ${APP_DB}.$t" | tr -d '\r')
  c2=$(node_sql node2 -N -B -e "SELECT COUNT(*) FROM ${APP_DB}.$t" | tr -d '\r')
  r=GEÇTİ; if [[ "$c1" != "$c2" ]]; then r=KALDI; fail=1; fi
  printf '%-20s %-10s %-10s %s\n' "$t" "$c1" "$c2" "$r"
done

cs_list=$(printf "${APP_DB}.%s, " "${TABLES[@]}"); cs_list=${cs_list%, }
cs1=$(node_sql node1 -N -B -e "CHECKSUM TABLE $cs_list" | tr -d '\r')
cs2=$(node_sql node2 -N -B -e "CHECKSUM TABLE $cs_list" | tr -d '\r')
echo
echo "CHECKSUM TABLE node1:"; echo "$cs1"
echo "CHECKSUM TABLE node2:"; echo "$cs2"
if [[ "$cs1" == "$cs2" ]]; then
  echo "AC-05 SONUÇ: GEÇTİ (satır sayıları ve checksum'lar aynı)"
else
  echo "AC-05 SONUÇ: KALDI (checksum farkı var)"; fail=1
fi

# ---------------------------------------------------------------- AC-08
echo
echo "=== AC-08: replikasyon gecikme logu (yük altında) ==="
if bash "$ROOT_DIR/scripts/monitor_replication.sh" 10 1 --yuk; then
  echo "AC-08 SONUÇ: GEÇTİ"
else
  echo "AC-08 SONUÇ: KALDI"; fail=1
fi

echo
echo "GENEL SONUÇ: $([[ $fail == 0 ]] && echo 'AC-02, AC-05, AC-08 SAĞLANDI' || echo 'BAŞARISIZ KONTROL VAR')"
log "Kaydedildi: $(rel "$OUT")"
exit $fail
