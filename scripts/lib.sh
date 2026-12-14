#!/usr/bin/env bash
# Ortak yardımcılar - tüm betikler bunu 'source' eder.
# Linux/macOS bash veya Windows'ta Git Bash ile çalışır (Docker Desktop gerekli).
set -euo pipefail
export MSYS_NO_PATHCONV=1   # Git Bash'in /yol argümanlarını Windows yoluna çevirmesini engeller

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Komut satırından verilen BENCH_*/S2_* değerleri .env'den önceliklidir
# (örn. BENCH_TIME=10 bash tests/perf/run_bench.sh baseline)
_overrides=$(export -p | grep -E '^declare -x (BENCH_|S2_)' || true)
if [[ -f "$ROOT_DIR/.env" ]]; then
  set -a; source "$ROOT_DIR/.env"; set +a
else
  echo "UYARI: .env bulunamadı, .env.example değerleri kullanılıyor" >&2
  set -a; source "$ROOT_DIR/.env.example"; set +a
fi
eval "$_overrides"; unset _overrides

PX_CONTAINER=vtys-proxysql
BENCH_CONTAINER=vtys-bench
BENCH_IMAGE=vtys-bench:latest
RESULTS_DIR="$ROOT_DIR/results"

ts()    { date '+%Y-%m-%d %H:%M:%S'; }
stamp() { date '+%Y%m%d_%H%M%S'; }
log()   { echo "[$(ts)] $*"; }
die()   { echo "[$(ts)] HATA: $*" >&2; exit 1; }
# Repo köküne göre göreli yol (sonuç dosyalarına makinenin tam yolu yazılmasın)
rel()   { echo "${1#"$ROOT_DIR"/}"; }

# ProxySQL admin (6032) yalnızca proxysql konteynerinin 127.0.0.1'inde dinler.
# Bu yüzden istemciyi proxysql'in ağ ad alanını paylaşan geçici bir konteynerde çalıştırırız.
px_admin() {
  docker run --rm -i --network "container:$PX_CONTAINER" -e MYSQL_PWD=admin "$BENCH_IMAGE" \
    mysql -h127.0.0.1 -P6032 -uadmin "$@"
}

# utf8mb4: konteynerde yerel ayar olmadığı için istemci latin1'e düşer ve 'yayında' gibi
# Türkçe değerler (ENUM dahil) veritabanına bozuk yazılır.
# ProxySQL uygulama portu (6033) üzerinden SQL: px_app <kullanıcı> <şifre> [mysql argümanları]
px_app() {
  local user=$1 pass=$2; shift 2
  docker exec -i -e MYSQL_PWD="$pass" "$BENCH_CONTAINER" \
    mysql -hproxysql -P6033 -u"$user" --connect-timeout=5 --default-character-set=utf8mb4 "$@"
}

# Bir MySQL node'una doğrudan root ile: node_sql <node1|node2|baseline> [mysql argümanları]
node_sql() {
  local host=$1; shift
  docker exec -i -e MYSQL_PWD="$MYSQL_ROOT_PASSWORD" "$BENCH_CONTAINER" \
    mysql -h"$host" -P3306 -uroot --connect-timeout=5 --default-character-set=utf8mb4 "$@"
}

# Konteyner healthy olana kadar bekle
wait_healthy() {
  local c=$1 limit=${2:-180} i=0
  until [[ "$(docker inspect -f '{{.State.Health.Status}}' "$c" 2>/dev/null)" == "healthy" ]]; do
    (( i++ >= limit )) && die "$c $limit sn içinde healthy olmadı"
    sleep 1
  done
}

require_running() {
  for c in "$@"; do
    [[ "$(docker inspect -f '{{.State.Running}}' "$c" 2>/dev/null)" == "true" ]] \
      || die "$c çalışmıyor. Önce: docker compose up -d"
  done
}
