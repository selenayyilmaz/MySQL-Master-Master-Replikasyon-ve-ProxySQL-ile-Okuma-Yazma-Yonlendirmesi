#!/usr/bin/env bash
# Replikasyon izleme ve gecikme logu (AC-08): iki node'da SHOW REPLICA STATUS örnekler.
# Kullanım: bash scripts/monitor_replication.sh [örnek_sayısı=15] [aralık_sn=1] [--yuk]
#   --yuk : örnekleme sırasında Node 1'e arka planda 1000 INSERT gönderir (AuditLogs, LOADTEST)
#   LAG_LIMIT=2 (sn) ortam değişkeniyle eşik değiştirilebilir (ProxySQL max_replication_lag ile aynı: 2).
# Çıktı: results/replication/<zaman>.log
# Çıkış kodu: 0 = tüm örneklerde IO/SQL=Yes ve gecikme <= eşik
source "$(dirname "$0")/lib.sh"
require_running vtys-node1 vtys-node2 "$BENCH_CONTAINER"

SAMPLES=${1:-15}
INTERVAL=${2:-1}
LOAD=${3:-}
LAG_LIMIT=${LAG_LIMIT:-2}

OUT_DIR="$RESULTS_DIR/replication"; mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/$(stamp).log"

status_line() {  # status_line <node> -> "IO SQL GECIKME"
  node_sql "$1" -e "SHOW REPLICA STATUS\G" | tr -d '\r' | awk '
    /Replica_IO_Running:/    {io=$2}
    /Replica_SQL_Running:/   {sql=$2}
    /Seconds_Behind_Source:/ {lag=$2}
    END {print io, sql, lag}'
}

fail=0; max_lag=0; load_pid=""
exec > >(tee "$OUT") 2>&1

echo "Replikasyon gecikme izleme - $(ts)"
echo "örnek=$SAMPLES aralık=${INTERVAL}sn eşik=${LAG_LIMIT}sn yük=${LOAD:-yok}"

if [[ "$LOAD" == "--yuk" ]]; then
  echo "Node 1'e arka planda 1000 INSERT gönderiliyor (AuditLogs, LOADTEST)"
  ( for i in $(seq 1 1000); do
      echo "INSERT INTO ${APP_DB}.AuditLogs (user_id, action_type) SELECT MIN(user_id), 'loadtest' FROM ${APP_DB}.Users;"
    done | node_sql node1 ) &
  load_pid=$!
fi

echo
printf '%-20s %-6s %-5s %-5s %-12s %s\n' ZAMAN NODE IO SQL GECIKME_SN SONUC
for ((i = 1; i <= SAMPLES; i++)); do
  for n in node1 node2; do
    read -r io sqlr lag <<<"$(status_line "$n")"
    ok=GEÇTİ
    if [[ "$io" != "Yes" || "$sqlr" != "Yes" || ! "$lag" =~ ^[0-9]+$ ]]; then
      ok=KALDI; fail=1
    elif (( lag > LAG_LIMIT )); then
      ok=KALDI; fail=1
    fi
    [[ "$lag" =~ ^[0-9]+$ ]] && (( lag > max_lag )) && max_lag=$lag
    printf '%-20s %-6s %-5s %-5s %-12s %s\n' "$(ts)" "$n" "$io" "$sqlr" "$lag" "$ok"
  done
  sleep "$INTERVAL"
done

[[ -n "$load_pid" ]] && wait "$load_pid" 2>/dev/null || true

echo
echo "En yüksek gecikme: ${max_lag} sn (eşik ${LAG_LIMIT} sn)"
if [[ $fail == 0 ]]; then
  echo "SONUÇ: AC-08 SAĞLANDI (IO/SQL çalışıyor, gecikme eşik içinde)"
else
  echo "SONUÇ: AC-08 BAŞARISIZ (thread durmuş ya da gecikme eşiği aşıldı)"
fi
log "Kaydedildi: $(rel "$OUT")"
exit $fail
