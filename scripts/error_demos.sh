#!/usr/bin/env bash
# MySQL hata kodu örnekleri: 1062, 1451, 1452, 1290, 1142.
# Her örnek sorguyu ilgili hesapla çalıştırır, dönen hata kodunu beklenenle karşılaştırır.
# 1451 için önce seed gerekir (bash scripts/seed.sh): Forms'ta satırı olan bir kullanıcı silinmeye çalışılır.
# Çıktı: results/errors/<zaman>.txt
source "$(dirname "$0")/lib.sh"
require_running vtys-node1 vtys-node2 "$BENCH_CONTAINER" "$PX_CONTAINER"

OUT_DIR="$RESULTS_DIR/errors"; mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/$(stamp).txt"
fail=0

sql_as() {  # sql_as <host> <port> <kullanıcı> <şifre> <sql>
  docker exec -i -e MYSQL_PWD="$4" "$BENCH_CONTAINER" \
    mysql -h"$1" -P"$2" -u"$3" --connect-timeout=5 -e "$5" 2>&1 || true
}

demo() {  # demo <beklenen_kod> <açıklama> <host> <port> <kullanıcı> <şifre> <sql>
  local want=$1 desc=$2; shift 2
  local out got res
  out=$(sql_as "$@" | tr -d '\r')
  got=$(grep -o 'ERROR [0-9]*' <<<"$out" | head -1 | awk '{print $2}' || true)
  if [[ "$got" == "$want" ]]; then res=GEÇTİ; else res=KALDI; fail=1; fi
  echo "[$want] $desc"
  echo "  Bağlantı : $3 hesabı -> $1:$2"
  echo "  Sorgu    : $5"
  echo "  Çıktı    : ${out:-<hata yok, sorgu başarılı oldu>}"
  echo "  Beklenen=$want  Alınan=${got:-yok}  $res"
  echo
}

exec > >(tee "$OUT") 2>&1
echo "Hata kodu örnekleri - $(ts)"
echo

demo 1062 "Tekrar eden e-posta (Users.email UNIQUE)" \
  node1 3306 app_rw "$APP_RW_PASSWORD" \
  "INSERT INTO ${APP_DB}.Users (full_name, email) VALUES ('Ilk', 'hata1062@example.com'); INSERT INTO ${APP_DB}.Users (full_name, email) VALUES ('Ikinci', 'hata1062@example.com');"

demo 1452 "Olmayan kullanıcıya form ekleme (yabancı anahtar ihlali)" \
  node1 3306 app_rw "$APP_RW_PASSWORD" \
  "INSERT INTO ${APP_DB}.Forms (owner_user_id, title) VALUES (999999999, 'Sahipsiz form');"

demo 1451 "Formu olan kullanıcıyı silme (üst satır başka tabloda kullanımda)" \
  node1 3306 app_rw "$APP_RW_PASSWORD" \
  "DELETE FROM ${APP_DB}.Users WHERE user_id = (SELECT owner_user_id FROM ${APP_DB}.Forms ORDER BY form_id LIMIT 1);"

demo 1290 "read_only Node 2'ye doğrudan yazma (CONNECTION_ADMIN yok)" \
  node2 3306 app_rw "$APP_RW_PASSWORD" \
  "INSERT INTO ${APP_DB}.Users (full_name, email) VALUES ('Node2 yazma', 'hata1290@example.com');"

demo 1142 "app_ro ile yazma denemesi (ProxySQL üzerinden, yetki yok)" \
  proxysql 6033 app_ro "$APP_RO_PASSWORD" \
  "INSERT INTO ${APP_DB}.Users (full_name, email) VALUES ('Yetkisiz', 'hata1142@example.com');"

echo "SONUÇ: $([[ $fail == 0 ]] && echo 'TÜM HATA KODLARI BEKLENDİĞİ GİBİ' || echo 'BEKLENMEYEN SONUÇ VAR')"
log "Kaydedildi: $OUT"
exit $fail
