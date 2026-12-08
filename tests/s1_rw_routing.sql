-- S1 / AC-03, AC-04: yazma Node 1'e, okuma Node 2'ye gider (kullanıcı: app_rw)
-- Çalıştırma ve kanıt: bash tests/run_sql_test.sh s1_rw_routing app_rw
-- Tekrar çalıştırırken e-posta UNIQUE olduğu için 1062 verir; önce kaydı sil.

INSERT INTO Users (full_name, email) VALUES ('Test Kullanici', 'test1@example.com');
SELECT * FROM Users WHERE email = 'test1@example.com';
-- Beklenen: INSERT hostgroup=10, SELECT hostgroup=20
