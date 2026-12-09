#!/usr/bin/env bash
# Konteynerleri, IP planını ve 3306/6032/6033 portlarını doğrular.
# Çıktı: results/network/<zaman>.txt
source "$(dirname "$0")/lib.sh"
require_running vtys-node1 vtys-node2 "$PX_CONTAINER" "$BENCH_CONTAINER"

OUT_DIR="$RESULTS_DIR/network"; mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/$(stamp).txt"
fail=0
check() {  # check <açıklama> <beklenen: ok|kapali> <komut...>
  local desc=$1 expect=$2; shift 2
  if "$@" >/dev/null 2>&1; then got=ok; else got=kapali; fi
  if [[ $got == "$expect" ]]; then r=GEÇTİ; else r=KALDI; fail=1; fi
  printf '  %-58s beklenen=%-7s sonuç=%-7s %s\n' "$desc" "$expect" "$got" "$r"
}
nc_from_bench() { docker exec "$BENCH_CONTAINER" nc -z -w3 "$1" "$2"; }

exec > >(tee "$OUT") 2>&1
{
  echo "Ağ ve port doğrulaması - $(ts)"
  echo; echo "Konteynerler ve IP adresleri:"
  for c in vtys-node1 vtys-node2 vtys-proxysql vtys-baseline vtys-bench; do
    if docker inspect "$c" >/dev/null 2>&1; then
      docker inspect -f '  {{.Name}}  {{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}  durum={{.State.Status}}' "$c" | sed 's#/##'
    else
      echo "  $c  (yok / başlatılmadı)"
    fi
  done

  echo; echo "ICMP (bench -> node'lar):"
  for h in node1 node2 proxysql; do check "ping $h" ok docker exec "$BENCH_CONTAINER" ping -c1 -W2 "$h"; done

  echo; echo "TCP portları (bench konteynerinden, yani ağ üzerinden):"
  check "node1:3306 (MySQL)"                   ok     nc_from_bench node1 3306
  check "node2:3306 (MySQL)"                   ok     nc_from_bench node2 3306
  check "proxysql:6033 (uygulama)"             ok     nc_from_bench proxysql 6033
  check "proxysql:6032 (admin, ağdan KAPALI olmalı)" kapali nc_from_bench proxysql 6032

  echo; echo "ProxySQL admin (proxysql konteyneri içinden 127.0.0.1:6032):"
  check "admin arayüzü loopback'te erişilebilir" ok px_admin -e "SELECT 1"
  echo "  admin-mysql_ifaces = $(px_admin -N -B -e "SELECT variable_value FROM runtime_global_variables WHERE variable_name='admin-mysql_ifaces'")"
  echo "  mysql-interfaces   = $(px_admin -N -B -e "SELECT variable_value FROM runtime_global_variables WHERE variable_name='mysql-interfaces'")"

  echo; echo "Host'a yayınlanan portlar:"
  docker ps --filter "name=vtys-" --format '  {{.Names}}: {{.Ports}}'

  echo; echo "SONUÇ: $([[ $fail == 0 ]] && echo 'TÜM KONTROLLER GEÇTİ' || echo 'BAŞARISIZ KONTROL VAR')"
}
log "Kaydedildi: $(rel "$OUT")"
exit $fail
