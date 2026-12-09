#!/usr/bin/env bash
# AC-13 - Backend sağlığı: ProxySQL monitor kayıtları ve runtime sunucu durumu.
# Çıktı: results/ac13/<zaman>.txt
source "$(dirname "$0")/../scripts/lib.sh"
require_running "$PX_CONTAINER"

OUT_DIR="$RESULTS_DIR/ac13"; mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/$(stamp).txt"
exec > >(tee "$OUT") 2>&1

q() { echo; echo "-- $1"; px_admin --table -e "$2"; }

echo "AC-13 Backend sağlığı - $(ts)"
q "runtime_mysql_servers (ONLINE beklenir)" \
  "SELECT hostgroup_id, hostname, port, status, weight, max_connections FROM runtime_mysql_servers ORDER BY hostgroup_id;"
q "monitor.mysql_server_ping_log (son 10)" \
  "SELECT hostname, port, datetime(time_start_us/1000000,'unixepoch','localtime') AS zaman,
          ping_success_time_us, IFNULL(ping_error,'-') AS hata
   FROM monitor.mysql_server_ping_log ORDER BY time_start_us DESC LIMIT 10;"
q "monitor.mysql_server_connect_log (son 6)" \
  "SELECT hostname, port, datetime(time_start_us/1000000,'unixepoch','localtime') AS zaman,
          connect_success_time_us, IFNULL(connect_error,'-') AS hata
   FROM monitor.mysql_server_connect_log ORDER BY time_start_us DESC LIMIT 6;"
q "monitor.mysql_server_read_only_log (son 6)" \
  "SELECT hostname, port, datetime(time_start_us/1000000,'unixepoch','localtime') AS zaman,
          read_only, IFNULL(error,'-') AS hata
   FROM monitor.mysql_server_read_only_log ORDER BY time_start_us DESC LIMIT 6;"
q "Son 5 dakikadaki ping hataları (0 beklenir)" \
  "SELECT hostname, COUNT(*) AS toplam_ping, SUM(ping_error IS NOT NULL) AS hatali
   FROM monitor.mysql_server_ping_log
   WHERE time_start_us > (strftime('%s','now') - 300) * 1000000
   GROUP BY hostname;"
q "stats_mysql_connection_pool" \
  "SELECT hostgroup, srv_host, status, ConnUsed, ConnFree, ConnOK, ConnERR, Queries, Latency_us
   FROM stats_mysql_connection_pool ORDER BY hostgroup;"

echo
bad=$(px_admin -N -B -e "SELECT COUNT(*) FROM runtime_mysql_servers WHERE status <> 'ONLINE'")
total=$(px_admin -N -B -e "SELECT COUNT(*) FROM runtime_mysql_servers")
if [[ "$total" -gt 0 && "$bad" == 0 ]]; then
  echo "SONUÇ: AC-13 SAĞLANDI ($total backend ONLINE)"; rc=0
else
  echo "SONUÇ: AC-13 SAĞLANMADI (toplam=$total, ONLINE olmayan=$bad)"; rc=1
fi
log "Kaydedildi: $(rel "$OUT")"
exit $rc
