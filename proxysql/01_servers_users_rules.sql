-- ProxySQL sunucu, kullanıcı ve kural tanımları (Kişi 1; Rapor v3.x, 3.2 ve 4.2-b)
-- scripts/proxysql_setup.sh tarafından admin arayüzünde çalıştırılır.
-- Monitor hesabı ve LOAD/SAVE işlemleri o betikte yapılır, burada değil.
-- Parolalar .env.example ile aynı olmalı.

-- Tekrar çalıştırılabilsin diye önce eski kayıtlar silinir
DELETE FROM mysql_servers WHERE hostgroup_id IN (10, 20);
DELETE FROM mysql_users WHERE username IN ('app_rw', 'app_ro');
DELETE FROM mysql_query_rules WHERE rule_id IN (1, 2);

-- HG10 yazma (Node 1), HG20 okuma (Node 2); gecikme eşiği 2 sn (O-07)
-- Adresler: docs/ortam-plani.md
INSERT INTO mysql_servers (hostgroup_id, hostname, port, max_replication_lag)
VALUES (10, '172.28.0.11', 3306, 0),
       (20, '172.28.0.12', 3306, 2);

-- transaction_persistent=1: açık transaction'daki her sorgu Node 1'de kalır (PX-02, AC-10)
-- app_ro yazma denemeleri default_hostgroup 10'a gider ve 1142 ile reddedilir (AC-11)
INSERT INTO mysql_users (username, password, default_hostgroup, transaction_persistent)
VALUES ('app_rw', 'AppRw_Pass_2026', 10, 1);
INSERT INTO mysql_users (username, password, default_hostgroup)
VALUES ('app_ro', 'AppRo_Pass_2026', 10);

-- Kurala uymayan her şey (INSERT/UPDATE/DELETE/DDL) default_hostgroup 10'a gider
INSERT INTO mysql_query_rules (rule_id, active, match_digest, destination_hostgroup, apply)
VALUES (1, 1, '^SELECT .* FOR UPDATE', 10, 1),
       (2, 1, '^SELECT',               20, 1);
