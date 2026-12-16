#!/usr/bin/env bash
# Tetikleyici, saklı yordam ve hata yönetimi testi (sql/04_triggers.sql, sql/05_procedures.sql).
# İstekler uygulamanın yolundan gider: ProxySQL 6033, app_rw. Test kayıtları sonunda silinir.
# Kullanım: bash tests/db_objects.sh   (önce kurulum + seed + proxysql_setup)
# Çıktı:    results/db_objects/<zaman>.txt
source "$(dirname "$0")/../scripts/lib.sh"
require_running vtys-node1 vtys-node2 "$PX_CONTAINER" "$BENCH_CONTAINER"

OUT_DIR="$RESULTS_DIR/db_objects"; mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/$(stamp).txt"
exec > >(tee "$OUT") 2>&1
fail=0
TAG="dbtest_$(stamp)"

rw()   { px_app app_rw "$APP_RW_PASSWORD" -D "$APP_DB" -N -B -e "$1" 2>&1 | tr -d '\r' || true; }
n1()   { node_sql node1 -D "$APP_DB" -N -B -e "$1" | tr -d '\r'; }
check() {  # check <açıklama> <beklenen metin> <alınan>
  if [[ "$3" == *"$2"* ]]; then echo "  GEÇTİ  $1"; else echo "  KALDI  $1"; fail=1; fi
  echo "         ${3:-<boş>}" | head -3
}
equal() { if [[ "$3" == "$2" ]]; then echo "  GEÇTİ  $1 ($3)"; else echo "  KALDI  $1: beklenen=$2 alınan=$3"; fail=1; fi; }
last_log() { n1 "SELECT CONCAT(user_id, ' ', action_type, ' ', detail) FROM AuditLogs ORDER BY log_id DESC LIMIT 1"; }

echo "Tetikleyici ve saklı yordam testi - $(ts)"

rw "INSERT INTO Users (full_name, email) VALUES ('Test A', '${TAG}a@example.com'), ('Test B', '${TAG}b@example.com'), ('Test C', '${TAG}c@example.com')" >/dev/null
A=$(n1 "SELECT user_id FROM Users WHERE email='${TAG}a@example.com'")
B=$(n1 "SELECT user_id FROM Users WHERE email='${TAG}b@example.com'")
C=$(n1 "SELECT user_id FROM Users WHERE email='${TAG}c@example.com'")

echo; echo "== Tetikleyiciler =="
rw "INSERT INTO Forms (user_id, title, status) VALUES ($A, '$TAG', 'taslak')" >/dev/null
F=$(n1 "SELECT form_id FROM Forms WHERE title='$TAG'")
check "form ekleme kaydedilir, @app_user_id yoksa form sahibi yazılır" "$A form_insert" "$(last_log)"
rw "SET @app_user_id = $B; UPDATE Forms SET status='yayında' WHERE form_id=$F" >/dev/null
check "güncelleme işlemi yapan kullanıcıyla ve eski/yeni değerle kaydedilir" "$B form_update Form #$F durum: taslak -> yayında" "$(last_log)"
before=$(n1 "SELECT COUNT(*) FROM AuditLogs")
rw "UPDATE Forms SET status='yayında' WHERE form_id=$F" >/dev/null
equal "değişiklik yapmayan UPDATE kayıt üretmez" "$before" "$(n1 "SELECT COUNT(*) FROM AuditLogs")"

echo; echo "== sp_submit_form =="
S=$(rw "SET @app_user_id = $B; CALL sp_submit_form($F, '[{\"field\":\"Görüş\",\"value\":\"Çok iyi\"},{\"field\":\"Puan\",\"value\":\"5\"}]')")
equal "gönderim ve 2 cevap sırasıyla yazılır" "Görüş=Çok iyi,Puan=5" "$(n1 "SELECT GROUP_CONCAT(field_name, '=', answer_value ORDER BY answer_id) FROM SubmissionAnswers WHERE submission_id='$S'")"
check "gönderimi tetikleyici kaydeder" "$B submission_insert Gönderim #$S" "$(last_log)"
count() { n1 "SELECT CONCAT((SELECT COUNT(*) FROM Submissions), '/', (SELECT COUNT(*) FROM SubmissionAnswers), '/', (SELECT COUNT(*) FROM AuditLogs))"; }
before=$(count)
check "uzun alan adı özgün hatayla reddedilir (RESIGNAL, 1265)" "ERROR 1265" "$(rw "CALL sp_submit_form($F, JSON_ARRAY(JSON_OBJECT('field','Puan','value','5'), JSON_OBJECT('field',REPEAT('x',101),'value','a')))")"
check "boş cevap listesi reddedilir (SIGNAL)" "ERROR 1644 (45000)" "$(rw "CALL sp_submit_form($F, '[]')")"
check "olmayan form reddedilir (SIGNAL)" "Form bulunamadı" "$(rw "CALL sp_submit_form(999999999, '[{\"field\":\"a\",\"value\":\"b\"}]')")"
rw "START TRANSACTION; SELECT status FROM Forms WHERE form_id=$F FOR UPDATE; DO SLEEP(6); ROLLBACK" >/dev/null &
sleep 2
check "kilitli form anlaşılır mesaj verir (1205 HANDLER)" "ERROR 1644 (45000) at line 1: Form şu anda" "$(node_sql node1 -D "$APP_DB" -e "SET SESSION innodb_lock_wait_timeout=1; CALL sp_submit_form($F, '[{\"field\":\"a\",\"value\":\"b\"}]')" 2>&1 | tr -d '\r' || true)"
wait $! || true
equal "hatalı çağrılar hiçbir tabloda iz bırakmaz (gönderim/cevap/denetim)" "$before" "$(count)"

echo; echo "== sp_transfer_forms =="
check "formu olan kullanıcı silinemez" "ERROR 1451" "$(rw "DELETE FROM Users WHERE user_id=$A")"
check "aynı kullanıcıya devir reddedilir" "aynı kullanıcıya" "$(rw "CALL sp_transfer_forms($A, $A)")"
check "olmayan kullanıcıya devir reddedilir" "Kullanıcı bulunamadı" "$(rw "CALL sp_transfer_forms($A, 999999999)")"
check "formu olmayan kullanıcıdan devir reddedilir" "devredilecek formu yok" "$(rw "CALL sp_transfer_forms($C, $A)")"
equal "formlar devredilir" 1 "$(rw "SET @app_user_id = $B; CALL sp_transfer_forms($A, $C)")"
check "devir denetim kaydına yazılır" "$B form_update Form #$F sahip: #$A -> #$C" "$(last_log)"

echo; echo "== Durum, silme ve yetki =="
rw "SET @app_user_id = $B; UPDATE Submissions SET status='iptal' WHERE submission_id=$S" >/dev/null
check "gönderim durumu değişikliği kaydedilir" "submission_update Gönderim #$S durum: tamamlandı -> iptal" "$(last_log)"
rw "UPDATE Forms SET status='kapalı' WHERE form_id=$F" >/dev/null
check "kapalı forma gönderim reddedilir (SIGNAL)" "Yalnızca yayındaki" "$(rw "CALL sp_submit_form($F, '[{\"field\":\"a\",\"value\":\"b\"}]')")"
check "app_ro yordam çalıştıramaz (1370)" "ERROR 1370" "$(px_app app_ro "$APP_RO_PASSWORD" -D "$APP_DB" -e "CALL sp_transfer_forms($A, $B)" 2>&1 | tr -d '\r' || true)"
rw "SET @app_user_id = $B; DELETE FROM Forms WHERE form_id=$F" >/dev/null
check "form silme, CASCADE ile silinen gönderim sayısıyla kaydedilir" "$B form_delete Form #$F \"$TAG\", birlikte silinen gönderim: 1" "$(last_log)"

echo; echo "== Yeni Users sütunları =="
check "hatalı telefon reddedilir (CHECK, 3819)" "ERROR 3819" "$(rw "UPDATE Users SET phone='abc' WHERE user_id=$A")"
equal "geçerli telefon kabul edilir" "+90 500 000 00 99" "$(rw "UPDATE Users SET phone='+90 500 000 00 99' WHERE user_id=$A"; n1 "SELECT phone FROM Users WHERE user_id=$A")"
rw "UPDATE Users SET auth_provider='google', provider_user_id='$TAG' WHERE user_id=$A" >/dev/null
check "aynı Google kimliği ikinci kullanıcıya bağlanamaz (1062)" "ERROR 1062" "$(rw "UPDATE Users SET auth_provider='google', provider_user_id='$TAG' WHERE user_id=$B")"

echo; echo "== Temizlik ve replikasyon =="
n1 "DELETE FROM AuditLogs WHERE user_id IN ($A, $B, $C); DELETE FROM Users WHERE user_id IN ($A, $B, $C)"
g=$(node_sql node1 -N -B -e "SELECT REPLACE(@@GLOBAL.gtid_executed, '\n', '')" | tr -d '\r')
node_sql node2 -N -B -e "SELECT WAIT_FOR_EXECUTED_GTID_SET('$g', 30)" >/dev/null
equal "test kayıtları silindi" 0 "$(n1 "SELECT COUNT(*) FROM Users WHERE email LIKE '${TAG}%'")"
cs="CHECKSUM TABLE Users, Forms, Submissions, SubmissionAnswers, AuditLogs"
equal "tablolar iki node'da aynı, tetikleyici Node 2'de ikinci kez çalışmadı" "$(n1 "$cs")" "$(node_sql node2 -D "$APP_DB" -N -B -e "$cs" | tr -d '\r')"
objs="SELECT CONCAT((SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA='$APP_DB'), ' tetikleyici, ', (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA='$APP_DB'), ' yordam')"
equal "Node 2'de de 6 tetikleyici ve 2 yordam var" "6 tetikleyici, 2 yordam" "$(node_sql node2 -N -B -e "$objs" | tr -d '\r')"

echo; echo "SONUÇ: $([[ $fail == 0 ]] && echo 'TÜM KONTROLLER GEÇTİ' || echo 'KALAN KONTROL VAR')"
log "Kaydedildi: $(rel "$OUT")"
exit $fail
