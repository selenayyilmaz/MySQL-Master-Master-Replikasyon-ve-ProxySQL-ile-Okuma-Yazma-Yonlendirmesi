#!/usr/bin/env bash
# S1/S3/S4 SQL testlerini ProxySQL üzerinden çalıştırır ve hostgroup dağılımını kaydeder.
# Kullanım: bash tests/run_sql_test.sh <s1_rw_routing|s3_transaction|s4_unauthorized> <app_rw|app_ro>
# Çıktı:    results/<test>/<zaman>.txt
source "$(dirname "$0")/../scripts/lib.sh"
require_running "$PX_CONTAINER" "$BENCH_CONTAINER"

TEST=${1:?test adı gerekli}; APP_USER=${2:?kullanıcı gerekli}
case "$APP_USER" in
  app_rw) PASS=$APP_RW_PASSWORD ;;
  app_ro) PASS=$APP_RO_PASSWORD ;;
  *) die "kullanıcı app_rw veya app_ro olmalı" ;;
esac
DB=${APP_DB:?APP_DB gerekli (Kişi 3 şemasındaki veritabanı adı)}

OUT_DIR="$RESULTS_DIR/$TEST"; mkdir -p "$OUT_DIR"
exec > >(tee "$OUT_DIR/$(stamp).txt") 2>&1

echo "$TEST ($APP_USER) - $(ts)"
px_admin -e "SELECT COUNT(*) FROM stats_mysql_query_digest_reset;" > /dev/null

# --force: S4'te ilk hatada durmasın; -vvv: her sorgu ve hata çıktıda görünsün
px_app "$APP_USER" "$PASS" -D "$DB" --force -vvv --table < "$(dirname "$0")/$TEST.sql" || true

echo; echo "-- Hostgroup dağılımı (10 = Node 1, 20 = Node 2)"
px_admin --table -e "SELECT hostgroup, digest_text, count_star FROM stats_mysql_query_digest
                     WHERE username = '$APP_USER' ORDER BY first_seen;"
