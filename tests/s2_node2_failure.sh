#!/usr/bin/env bash
# S2 - Node 2 arızası: Node 2 durdurulur, ProxySQL'in davranışı ve geri dönüş kaydedilir.
#   Aşama 1  normal durum (okuma/yazma probları + sunucu durumu)
#   Aşama 2  docker stop vtys-node2, S2_DOWN_SECONDS boyunca prob
#   Aşama 3  docker start vtys-node2, okumalar tekrar node2'den dönene kadar prob
# Okuma probu : app_ro  -> SELECT @@hostname              (HG20 / node2 beklenir)
# Yazma probu : app_rw  -> SELECT @@hostname FOR UPDATE   (HG10 / node1 beklenir)
# Çıktı: results/s2/<zaman>/ (probes.csv, ozet.txt, durum_*.txt)
source "$(dirname "$0")/../scripts/lib.sh"
require_running vtys-node1 vtys-node2 "$PX_CONTAINER" "$BENCH_CONTAINER"

DOWN=${S2_DOWN_SECONDS:-30}
REC_TIMEOUT=${S2_RECOVERY_TIMEOUT:-180}
DIR="$RESULTS_DIR/s2/$(stamp)"; mkdir -p "$DIR"
PROBES="$DIR/probes.csv"
echo "zaman,asama,tip,sonuc,yanit_host,sure_ms,hata" > "$PROBES"

now_ms() { date +%s%3N; }

probe() {  # probe <asama> <okuma|yazma>; stdout: yanıt veren host ya da boş
  local phase=$1 kind=$2 user pass sql t0 t1 res rc
  if [[ $kind == okuma ]]; then user=$APP_RO_USER; pass=$APP_RO_PASSWORD; sql="SELECT @@hostname"
  else user=$APP_RW_USER; pass=$APP_RW_PASSWORD; sql="SELECT @@hostname FOR UPDATE"; fi
  t0=$(now_ms)
  res=$(timeout 20 docker exec -i -e MYSQL_PWD="$pass" "$BENCH_CONTAINER" \
          mysql -hproxysql -P6033 -u"$user" --connect-timeout=5 -N -B -e "$sql" 2>&1) && rc=0 || rc=$?
  t1=$(now_ms)
  res=$(echo "$res" | tr -d '\r' | tr '\n,' '  ' | sed 's/ *$//')
  if [[ $rc == 0 ]]; then
    echo "$(ts),$phase,$kind,OK,$res,$((t1-t0))," >> "$PROBES"; echo "$res"
  else
    echo "$(ts),$phase,$kind,HATA,,$((t1-t0)),\"$res\"" >> "$PROBES"; echo ""
  fi
}

snapshot() {  # snapshot <etiket>
  {
    echo "== $1 - $(ts) =="
    px_admin --table -e "SELECT hostgroup_id, hostname, status FROM runtime_mysql_servers ORDER BY hostgroup_id;"
    px_admin --table -e "SELECT hostgroup, srv_host, status, ConnOK, ConnERR, Queries FROM stats_mysql_connection_pool ORDER BY hostgroup;"
    px_admin --table -e "SELECT hostname, datetime(time_start_us/1000000,'unixepoch','localtime') AS zaman,
                          IFNULL(ping_error,'-') AS ping_hatasi
                         FROM monitor.mysql_server_ping_log ORDER BY time_start_us DESC LIMIT 6;"
  } > "$DIR/durum_$1.txt" 2>&1
  log "Durum kaydedildi: durum_$1.txt"
}

log "S2 başlıyor, çıktı: $DIR"

# --- Aşama 1: normal ---
snapshot 1_normal
for i in 1 2 3; do
  log "normal  okuma -> $(probe normal okuma)   yazma -> $(probe normal yazma)"; sleep 1
done

# --- Aşama 2: node2 durduruluyor ---
T_STOP=$(date +%s)
log ">>> docker stop vtys-node2"
docker stop vtys-node2 >/dev/null
end=$(( T_STOP + DOWN )); snap_done=0
while (( $(date +%s) < end )); do
  log "node2 KAPALI  okuma -> [$(probe node2_kapali okuma)]  yazma -> [$(probe node2_kapali yazma)]"
  if (( snap_done == 0 && $(date +%s) - T_STOP >= 10 )); then snapshot 2_node2_kapali; snap_done=1; fi
  sleep 1
done
(( snap_done == 0 )) && snapshot 2_node2_kapali

# --- Aşama 3: node2 geri açılıyor ---
T_START=$(date +%s)
log ">>> docker start vtys-node2"
docker start vtys-node2 >/dev/null
T_RECOVER=""
while (( $(date +%s) - T_START < REC_TIMEOUT )); do
  h=$(probe geri_donus okuma)
  log "geri dönüş  okuma -> [$h]"
  if [[ "$h" == node2* ]]; then T_RECOVER=$(date +%s); break; fi
  sleep 1
done
for i in 1 2 3; do
  log "sonrası  okuma -> $(probe sonrasi okuma)   yazma -> $(probe sonrasi yazma)"; sleep 1
done
snapshot 3_geri_donus
node_sql node2 -e "SHOW REPLICA STATUS\G" > "$DIR/node2_replica_status.txt" 2>&1 || true

# --- Özet ---
{
  echo "S2 - Node 2 arızası özeti ($(ts))"
  echo "Node 2 durdurma   : $(date -d @"$T_STOP" '+%H:%M:%S')"
  echo "Node 2 başlatma   : $(date -d @"$T_START" '+%H:%M:%S')"
  if [[ -n "$T_RECOVER" ]]; then
    echo "Okumalar node2'ye döndü: $(date -d @"$T_RECOVER" '+%H:%M:%S')  (başlatmadan $((T_RECOVER - T_START)) sn sonra)"
  else
    echo "Okumalar $REC_TIMEOUT sn içinde node2'ye DÖNMEDİ"
  fi
  echo
  echo "Aşama / tip / sonuç dağılımı:"
  tail -n +2 "$PROBES" | awk -F, '{k=$2" "$3" "$4; c[k]++} END {for (k in c) printf "  %-32s %d\n", k, c[k]}' | sort
  echo
  echo "Node 2 kapalıyken yazma (HG10) hatası: $(awk -F, '$2=="node2_kapali" && $3=="yazma" && $4=="HATA"' "$PROBES" | wc -l) adet"
  echo "Node 2 kapalıyken okuma (HG20) hatası: $(awk -F, '$2=="node2_kapali" && $3=="okuma" && $4=="HATA"' "$PROBES" | wc -l) adet"
  echo
  echo "Replikasyon (node2, geri dönüş sonrası):"
  grep -E 'Replica_IO_Running|Replica_SQL_Running:|Seconds_Behind_Source|Last_.*Error:' "$DIR/node2_replica_status.txt" || echo "  (replikasyon bilgisi yok)"
} | tee "$DIR/ozet.txt"
log "S2 tamamlandı: $(rel "$DIR")"
