#!/usr/bin/env bash
# AC-01 - Node erişimi: iki node'a test hesabıyla doğrudan bağlanılabildiğini gösterir.
# Kullanım:  tests/ac01_node_access.sh [kullanıcı] [şifre]
#            (varsayılan: .env'deki APP_RO_USER / APP_RO_PASSWORD; hesaplar Kişi 3'ün
#             sql/02_users_grants.sql dosyasıyla oluşturulur. Hesaplar yoksa: root)
# Çıktı: results/ac01/<zaman>.txt
source "$(dirname "$0")/../scripts/lib.sh"
require_running vtys-node1 vtys-node2 "$BENCH_CONTAINER"

USER_=${1:-$APP_RO_USER}
PASS_=${2:-$APP_RO_PASSWORD}
[[ "$USER_" == root && -z "${2:-}" ]] && PASS_=$MYSQL_ROOT_PASSWORD

OUT_DIR="$RESULTS_DIR/ac01"; mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/$(stamp).txt"
fail=0
exec > >(tee "$OUT") 2>&1

echo "AC-01 Node erişimi - $(ts) - hesap: $USER_ (istemci: bench konteyneri 172.28.0.40)"
for node in node1 node2; do
  echo; echo "== $node =="
  if docker exec -i -e MYSQL_PWD="$PASS_" "$BENCH_CONTAINER" \
       mysql -h"$node" -P3306 -u"$USER_" --connect-timeout=5 --table -e \
       "SELECT @@hostname AS host, @@server_id AS server_id, @@read_only AS read_only,
               @@version AS surum, CURRENT_USER() AS hesap, NOW() AS zaman;"; then
    echo "$node: BAĞLANTI BAŞARILI"
  else
    echo "$node: BAĞLANTI BAŞARISIZ"; fail=1
  fi
done
echo; echo "SONUÇ: $([[ $fail == 0 ]] && echo 'AC-01 SAĞLANDI' || echo 'AC-01 SAĞLANMADI')"
log "Kaydedildi: $(rel "$OUT")"
exit $fail
