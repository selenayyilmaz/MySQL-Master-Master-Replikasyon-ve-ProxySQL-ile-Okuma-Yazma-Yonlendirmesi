-- S1 / AC-03, AC-04: yazma Node 1'e, okuma Node 2'ye gider (kullanıcı: app_rw)
-- Çalıştırma ve kanıt: bash tests/run_sql_test.sh s1_rw_routing app_rw

-- Tekrar çalıştırılabilsin diye önceki test kaydı silinir (email UNIQUE, aksi halde 1062)
DELETE FROM Users WHERE email = 'test1@example.com';
INSERT INTO Users (full_name, email) VALUES ('Test Kullanici', 'test1@example.com');
-- Kaydın Node 2'ye replike olması için kısa bekleme (SLEEP de SELECT olduğundan HG20'ye gider)
SELECT SLEEP(1);
SELECT * FROM Users WHERE email = 'test1@example.com';
-- Beklenen: DELETE ve INSERT hostgroup=10, SELECT'ler hostgroup=20
