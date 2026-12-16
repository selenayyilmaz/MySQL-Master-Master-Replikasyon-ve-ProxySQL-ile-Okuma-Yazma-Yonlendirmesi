-- sql/02_users_grants.sql
-- Node 1'de çalıştırılır (scripts/replication_setup.sh bunu yapar); hesaplar GTID ile Node 2'ye akar.
-- Şifreler .env.example ile birebir aynıdır. Tekrar çalıştırılabilir.
-- Uygulama veritabanı: formdb (.env.example -> APP_DB=formdb)
--
-- monitor / app_rw / app_ro hesapları mysql_native_password ile açılır:
-- ProxySQL bu hesaplarla hem istemciyi doğrular hem arka uç node'lara bağlanır.
-- (MySQL 8.4'te bu eklenti yalnızca cnf'de mysql_native_password=ON ise yüklenir.)

-- Replikasyon hesabı: CHANGE REPLICATION SOURCE bununla bağlanır (caching_sha2, GET_SOURCE_PUBLIC_KEY=1).
-- NOT: İlk replikasyon kurulumu için bu hesap iki node'da da betik tarafından binlog'suz ayrıca açılır.
CREATE USER IF NOT EXISTS 'repl'@'%' IDENTIFIED BY 'Repl_Pass_2026';
GRANT REPLICATION SLAVE ON *.* TO 'repl'@'%';

-- ProxySQL izleme hesabı: bağlantı/ping + gecikme (SHOW REPLICA STATUS) için REPLICATION CLIENT şart
CREATE USER IF NOT EXISTS 'monitor'@'%' IDENTIFIED WITH mysql_native_password BY 'Monitor_Pass_2026';
GRANT USAGE ON *.* TO 'monitor'@'%';
GRANT REPLICATION CLIENT ON *.* TO 'monitor'@'%';

-- Uygulama yazma hesabı: formdb'de veri işlemleri, sbtest'te performans testi için tam yetki
CREATE USER IF NOT EXISTS 'app_rw'@'%' IDENTIFIED WITH mysql_native_password BY 'AppRw_Pass_2026';
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON formdb.* TO 'app_rw'@'%';   -- EXECUTE: sql/05_procedures.sql
GRANT ALL PRIVILEGES ON sbtest.* TO 'app_rw'@'%';

-- Uygulama okuma hesabı: yalnızca SELECT
CREATE USER IF NOT EXISTS 'app_ro'@'%' IDENTIFIED WITH mysql_native_password BY 'AppRo_Pass_2026';
GRANT SELECT ON formdb.* TO 'app_ro'@'%';

-- DBA hesabı: Node 2 read_only=1 olduğundan doğrudan yazma testi (AC-02) için CONNECTION_ADMIN gerekir;
-- yoksa Node 2'ye yazma 1290 (--read-only) hatası verir.
CREATE USER IF NOT EXISTS 'dba'@'%' IDENTIFIED BY 'Dba_Pass_2026';
GRANT ALL PRIVILEGES ON formdb.* TO 'dba'@'%';
GRANT CONNECTION_ADMIN ON *.* TO 'dba'@'%';
