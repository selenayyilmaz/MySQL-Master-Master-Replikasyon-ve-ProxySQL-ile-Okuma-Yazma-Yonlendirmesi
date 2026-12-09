#!/usr/bin/env bash
# 100 yazma + 100 okuma testi (AC-03, AC-04, AC-06), kullanıcı: app_rw
# Kullanım: bash tests/run_rw_100.sh
# Çıktı:    results/rw_100/<zaman>.txt
source "$(dirname "$0")/../scripts/lib.sh"
require_running "$PX_CONTAINER" "$BENCH_CONTAINER"
DB=${APP_DB:?APP_DB gerekli (Kişi 3 şemasındaki veritabanı adı)}

OUT_DIR="$RESULTS_DIR/rw_100"; mkdir -p "$OUT_DIR"
exec > >(tee "$OUT_DIR/$(stamp).txt") 2>&1

RUN=$(stamp)
echo "100 yazma + 100 okuma - $(ts)"
px_admin -e "SELECT COUNT(*) FROM stats_mysql_query_digest_reset;" > /dev/null

for i in $(seq 1 100); do
  echo "INSERT INTO Users (full_name, email) VALUES ('RW $i', 'rw_${RUN}_${i}@example.com');"
done | px_app app_rw "$APP_RW_PASSWORD" -D "$DB"

for i in $(seq 1 100); do
  echo "SELECT user_id FROM Users WHERE email = 'rw_${RUN}_${i}@example.com';"
done | px_app app_rw "$APP_RW_PASSWORD" -D "$DB" > /dev/null

echo "-- Beklenen: INSERT 100 satırı hostgroup=10, SELECT 100 satırı hostgroup=20"
px_admin --table -e "SELECT hostgroup, digest_text, count_star FROM stats_mysql_query_digest
                     WHERE username = 'app_rw';"
