#!/usr/bin/env bash
# Rapor sorgularında ProxySQL sorgu önbelleğinin okuma yüküne etkisi (final sürüm).
# Raporlar ekranındaki 3 karmaşık sorgu N kez önbelleksiz, N kez önbellekli ('SELECT /* rapor_onbellek */')
# çalıştırılır. Her aşamada süre ve sorguların nereden yanıtlandığı (HG20 = veritabanı, -1 = önbellek) kaydedilir.
# Kullanım: bash tests/report_cache.sh [N=100]
# Çıktı:    results/report_cache/<zaman>.txt
source "$(dirname "$0")/../scripts/lib.sh"
require_running "$PX_CONTAINER" "$BENCH_CONTAINER" vtys-app
N=${1:-100}
DB=${APP_DB:?APP_DB gerekli}

OUT_DIR="$RESULTS_DIR/report_cache"; mkdir -p "$OUT_DIR"
exec > >(tee "$OUT_DIR/$(stamp).txt") 2>&1

# Sorgular uygulamanın kendisinden alınır (app/formapp/reports.py), böylece ekrandakiyle birebir aynıdır
sqls() {  # sqls <plain|cached>
  docker exec -e MODE="$1" vtys-app python -c '
import os
from formapp.reports import REPORTS, cached
for r in REPORTS:
    sql = r["sql"].strip()
    print((cached(sql) if os.environ["MODE"] == "cached" else sql) + ";")'
}

run_phase() {  # run_phase <plain|cached>
  local mode=$1 file t0 t1
  file=$(mktemp)
  local once; once=$(sqls "$mode")
  for _ in $(seq 1 "$N"); do echo "$once"; done > "$file"
  px_admin -e "SELECT COUNT(*) FROM stats_mysql_query_digest_reset" > /dev/null
  t0=$(date +%s%N)
  # --comments: mysql istemcisi yorumları varsayılan olarak siler; önbellek işareti korunmalı
  px_app app_rw "$APP_RW_PASSWORD" -D "$DB" --comments < "$file" > /dev/null
  t1=$(date +%s%N)
  rm -f "$file"
  local ms=$(( (t1 - t0) / 1000000 ))
  echo "-- $mode: $((N * 3)) rapor sorgusu, toplam ${ms} ms, sorgu başına $(awk -v m="$ms" -v n=$((N * 3)) 'BEGIN{printf "%.2f", m/n}') ms"
  px_admin --table -e "SELECT CASE hostgroup WHEN -1 THEN 'önbellek (-1)' ELSE 'HG' || hostgroup END AS yanitlayan,
                              SUM(count_star) AS sorgu, ROUND(SUM(sum_time)*1.0/SUM(count_star)/1000, 3) AS ort_ms
                       FROM stats_mysql_query_digest WHERE username = 'app_rw' AND digest_text LIKE 'SELECT%' AND digest_text NOT LIKE '%@@version_comment%'
                       GROUP BY hostgroup ORDER BY hostgroup;"
}

echo "Rapor sorguları ve ProxySQL sorgu önbelleği - $(ts)  (N=$N, önbellek süresi: kural 2, cache_ttl)"
px_admin --table -e "SELECT rule_id, match_pattern, destination_hostgroup, cache_ttl FROM runtime_mysql_query_rules WHERE rule_id = 2;"
run_phase plain
sleep 11   # önceki koşudan kalan önbellek kayıtlarının süresi dolsun
run_phase cached
px_admin --table -e "SELECT variable_name, variable_value FROM stats_mysql_global WHERE variable_name LIKE 'Query_Cache_count%';"
