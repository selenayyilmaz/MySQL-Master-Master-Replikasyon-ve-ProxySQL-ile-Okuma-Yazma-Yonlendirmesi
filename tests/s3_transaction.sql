-- S3 / AC-10: transaction içindeki her şey Node 1'de kalır, ROLLBACK sonrası kayıt yok (kullanıcı: app_rw)
-- Çalıştırma ve kanıt: bash tests/run_sql_test.sh s3_transaction app_rw

BEGIN;
INSERT INTO Users (full_name, email) VALUES ('Gecici', 'gecici@example.com');
SELECT * FROM Users WHERE email = 'gecici@example.com';
ROLLBACK;
SELECT COUNT(*) FROM Users WHERE email = 'gecici@example.com'; -- beklenen: 0
-- Beklenen: transaction içindeki INSERT ve SELECT hostgroup=10
