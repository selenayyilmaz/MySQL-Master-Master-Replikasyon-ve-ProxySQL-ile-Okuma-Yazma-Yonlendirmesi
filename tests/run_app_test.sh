#!/usr/bin/env bash
# Web uygulamasının uçtan uca testi (giriş, CRUD, raporlar, aktarım, izleme).
# Kullanım: bash tests/run_app_test.sh   (önce kurulum + seed + proxysql_setup)
# Çıktı:    results/app/<zaman>.txt
source "$(dirname "$0")/../scripts/lib.sh"
require_running vtys-app "$PX_CONTAINER" vtys-node1 vtys-node2

OUT_DIR="$RESULTS_DIR/app"; mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/$(stamp).txt"
exec > >(tee "$OUT") 2>&1

echo "Web uygulaması uçtan uca test - $(ts)"
rc=0
docker exec -i -e PYTHONIOENCODING=utf-8 vtys-app python - < "$ROOT_DIR/tests/app_e2e.py" || rc=$?
log "Kaydedildi: $(rel "$OUT")"
exit $rc
