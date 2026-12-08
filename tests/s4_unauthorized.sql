-- S4 / AC-11: app_ro yalnızca SELECT yapabilir, diğerleri reddedilmeli (kullanıcı: app_ro)
-- Çalıştırma ve kanıt: bash tests/run_sql_test.sh s4_unauthorized app_ro

SELECT COUNT(*) FROM Users;                                          -- başarılı
INSERT INTO Users (full_name, email) VALUES ('X', 'x@example.com');  -- 1142
DROP TABLE Users;                                                    -- 1142
CREATE USER 'hack'@'%' IDENTIFIED BY 'Hack123!';                     -- 1227
