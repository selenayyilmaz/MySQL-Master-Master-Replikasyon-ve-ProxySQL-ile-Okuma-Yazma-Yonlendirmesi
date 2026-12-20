-- ProxySQL sunucu, kullanıcı ve kural tanımları (Kişi 1; final rapor 3.2 ve 4.3)
-- scripts/proxysql_setup.sh tarafından admin arayüzünde çalıştırılır.
-- Monitor hesabı ve LOAD/SAVE işlemleri o betikte yapılır, burada değil.
-- Parolalar .env.example ile aynı olmalı.

-- Tekrar çalıştırılabilsin diye önce eski kayıtlar silinir
DELETE FROM mysql_servers WHERE hostgroup_id IN (10, 20);
DELETE FROM mysql_users WHERE username IN ('app_rw', 'app_ro');
DELETE FROM mysql_query_rules WHERE rule_id IN (1, 2, 3);

-- HG10 yazma (Node 1), HG20 okuma (Node 2); gecikme eşiği 2 sn (O-07)
-- Final sürüm (O-03): Node 1 de HG20'de, daha düşük ağırlıkla. Okumaların yaklaşık 2/3'ü Node 2'ye,
-- 1/3'ü Node 1'e gider. Böylece okuma kapasitesi iki node'a yayılır ve Node 2 düşünce okumalar
-- kesilmez (S2). Node 1 kaynak olduğu için ondan yapılan okuma hiçbir zaman bayat değildir.
-- Gerekçe ve ölçümler: results/perf/ (final koşu), rapor 4.5.
-- Adresler: docs/ortam-plani.md
INSERT INTO mysql_servers (hostgroup_id, hostname, port, max_replication_lag, weight)
VALUES (10, '172.28.0.11', 3306, 0, 1),
       (20, '172.28.0.12', 3306, 2, 2),
       (20, '172.28.0.11', 3306, 0, 1);

-- transaction_persistent=1: açık transaction'daki her sorgu Node 1'de kalır (PX-02, AC-10)
-- app_ro yazma denemeleri default_hostgroup 10'a gider ve 1142 ile reddedilir (AC-11)
INSERT INTO mysql_users (username, password, default_hostgroup, transaction_persistent)
VALUES ('app_rw', 'AppRw_Pass_2026', 10, 1);
INSERT INTO mysql_users (username, password, default_hostgroup)
VALUES ('app_ro', 'AppRo_Pass_2026', 10);

-- Kurala uymayan her şey (INSERT/UPDATE/DELETE/DDL) default_hostgroup 10'a gider
INSERT INTO mysql_query_rules (rule_id, active, match_digest, destination_hostgroup, apply)
VALUES (1, 1, '^SELECT .* FOR UPDATE', 10, 1),
       (3, 1, '^SELECT',               20, 1);

-- Kural 2 - sorgu önbelleği (final sürüm): uygulamanın Raporlar ekranındaki karmaşık sorgular
-- 'SELECT /* rapor_onbellek */' ile başlar. ProxySQL sonucu 10 sn saklar; bu sürede aynı rapor
-- veritabanına hiç gitmeden yanıtlanır (stats_mysql_query_digest'te hostgroup = -1).
-- Uygulama, kullanıcı yazdıktan sonraki 3 sn içinde (read-your-writes) işareti eklemez; o sırada
-- raporlar her zaman güncel veriden hesaplanır. Ayrıntı: app/formapp/reports.py
INSERT INTO mysql_query_rules (rule_id, active, match_pattern, destination_hostgroup, cache_ttl, apply)
VALUES (2, 1, '^SELECT /\* rapor_onbellek \*/', 20, 10000, 1);
