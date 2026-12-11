#!/usr/bin/env bash
# sql/03_seed.sql'i Node 1'de çalıştırır (Node 2'ye replike olur). Users doluysa atlar.
# Kullanım: bash scripts/seed.sh
source "$(dirname "$0")/lib.sh"
require_running vtys-node1 vtys-node2 "$BENCH_CONTAINER"

n=$(node_sql node1 -N -B -e "SELECT COUNT(*) FROM ${APP_DB}.Users" | tr -d '\r')
if [[ "$n" != "0" ]]; then
  log "Users zaten dolu ($n satır), seed atlandı"
  exit 0
fi

log "node1: sql/03_seed.sql uygulanıyor"
node_sql node1 < "$ROOT_DIR/sql/03_seed.sql"

g=$(node_sql node1 -N -B -e "SELECT REPLACE(@@GLOBAL.gtid_executed, '\n', '')" | tr -d '\r')
rc=$(node_sql node2 -N -B -e "SELECT WAIT_FOR_EXECUTED_GTID_SET('$g', 60)" | tr -d '\r')
[[ "$rc" == "0" ]] || die "node2 seed verisini 60 sn içinde uygulayamadı"

echo
printf '%-20s %-10s %-10s\n' TABLO node1 node2
for t in Users Forms Submissions SubmissionAnswers AuditLogs; do
  c1=$(node_sql node1 -N -B -e "SELECT COUNT(*) FROM ${APP_DB}.$t" | tr -d '\r')
  c2=$(node_sql node2 -N -B -e "SELECT COUNT(*) FROM ${APP_DB}.$t" | tr -d '\r')
  printf '%-20s %-10s %-10s\n' "$t" "$c1" "$c2"
done
log "Seed tamam"
