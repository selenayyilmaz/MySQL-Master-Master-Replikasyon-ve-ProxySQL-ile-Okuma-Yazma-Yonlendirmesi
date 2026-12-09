#!/usr/bin/env bash
# PX-06: ProxySQL'in bellek (main), runtime ve disk yapılandırmalarının tutarlı olduğunu doğrular.
# Her tablo için iki yönlü EXCEPT ile fark satırı sayılır; 0 ise TUTARLI.
# Çıktı: results/px06/<zaman>.txt
source "$(dirname "$0")/lib.sh"
require_running "$PX_CONTAINER"

OUT_DIR="$RESULTS_DIR/px06"; mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/$(stamp).txt"

# tablo | karşılaştırılan kolonlar (runtime'da değişen status/şifre/frontend-backend hariç)
CHECKS=(
  "mysql_servers|hostgroup_id,hostname,port,weight,max_connections,max_replication_lag,use_ssl"
  "mysql_users|username,active,default_hostgroup,transaction_persistent,fast_forward,max_connections"
  "mysql_query_rules|rule_id,active,username,schemaname,match_digest,match_pattern,negate_match_pattern,destination_hostgroup,apply"
  "mysql_replication_hostgroups|writer_hostgroup,reader_hostgroup,check_type"
  "global_variables|variable_name,variable_value"
)

diff_count() {  # diff_count <cols> <tabloA> <tabloB>
  local cols=$1 a=$2 b=$3
  px_admin -N -B -e "SELECT
    (SELECT COUNT(*) FROM (SELECT DISTINCT $cols FROM $a EXCEPT SELECT DISTINCT $cols FROM $b)) +
    (SELECT COUNT(*) FROM (SELECT DISTINCT $cols FROM $b EXCEPT SELECT DISTINCT $cols FROM $a));"
}

fail=0
exec > >(tee "$OUT") 2>&1
{
  echo "PX-06 runtime / bellek / disk tutarlılık kontrolü - $(ts)"
  # Restart kanıtı: restart sonrası çalıştırmada uptime birkaç saniye, başlangıç zamanı yeni olmalı
  uptime=$(px_admin -N -B -e "SELECT variable_value FROM stats_mysql_global WHERE variable_name='ProxySQL_Uptime'")
  started=$(docker inspect -f '{{.State.StartedAt}}' "$PX_CONTAINER")
  echo "ProxySQL uptime: ${uptime} sn | konteyner başlangıcı (UTC): ${started}"
  printf '%-30s %8s %8s %8s %14s %14s  %s\n' TABLO main disk runtime "main<>disk" "main<>runtime" SONUC
  for c in "${CHECKS[@]}"; do
    t=${c%%|*}; cols=${c#*|}
    rt="runtime_$t"
    n_main=$(px_admin -N -B -e "SELECT COUNT(*) FROM main.$t")
    n_disk=$(px_admin -N -B -e "SELECT COUNT(*) FROM disk.$t")
    n_rt=$(px_admin -N -B -e "SELECT COUNT(*) FROM (SELECT DISTINCT $cols FROM $rt)")
    d_disk=$(diff_count "$cols" "main.$t" "disk.$t")
    d_rt=$(diff_count "$cols" "main.$t" "$rt")
    res=TUTARLI; if [[ "$d_disk" != 0 || "$d_rt" != 0 ]]; then res=FARK; fail=1; fi
    printf '%-30s %8s %8s %8s %14s %14s  %s\n' "$t" "$n_main" "$n_disk" "$n_rt" "$d_disk" "$d_rt" "$res"
  done

  if [[ $fail == 1 ]]; then
    echo; echo "Farklı global değişkenler (main vs runtime):"
    px_admin --table -e "SELECT 'main' AS kaynak, * FROM (SELECT variable_name, variable_value FROM main.global_variables
                           EXCEPT SELECT variable_name, variable_value FROM runtime_global_variables)
                         UNION ALL
                         SELECT 'runtime', * FROM (SELECT variable_name, variable_value FROM runtime_global_variables
                           EXCEPT SELECT variable_name, variable_value FROM main.global_variables);"
  fi

  echo; echo "runtime_mysql_servers:"
  px_admin --table -e "SELECT hostgroup_id, hostname, port, status, weight FROM runtime_mysql_servers ORDER BY hostgroup_id, hostname;"
  echo; echo "SONUÇ: $([[ $fail == 0 ]] && echo 'PX-06 SAĞLANDI (runtime = bellek = disk)' || echo 'PX-06 FARK VAR - LOAD/SAVE eksik')"
}

log "Kaydedildi: $(rel "$OUT")"
exit $fail
