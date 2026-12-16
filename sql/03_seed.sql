-- sql/03_seed.sql
-- Sentetik örnek veri (kişiler ve numaralar uydurmadır). Yalnızca Node 1'de çalıştırılır (scripts/seed.sh),
-- Node 2'ye replike olur. Node 1 auto_increment_increment=2 kullandığı için ID'ler 1,3,5... gider; bu yüzden
-- ilişkiler sabit ID yerine mevcut satırlardan türetilir.
-- Beklenen: 50 Users, 10 Forms, 125 Submissions, 375 SubmissionAnswers, 185 AuditLogs
--           (50 login; 10 form_insert ve 125 submission_insert kaydını tetikleyiciler yazar).

USE formdb;

INSERT INTO Users (full_name, email, phone, created_at) VALUES
  ('Ayşe Yıldız', 'ayse.yildiz@example.com', '0500 000 00 01', NOW() - INTERVAL 148 DAY),
  ('Mehmet Arslan', 'mehmet.arslan@example.com', '0500 000 00 02', NOW() - INTERVAL 146 DAY),
  ('Zeynep Güneş', 'zeynep.gunes@example.com', NULL, NOW() - INTERVAL 144 DAY),
  ('Mustafa Sezer', 'mustafa.sezer@example.com', '0500 000 00 04', NOW() - INTERVAL 142 DAY),
  ('Elif Şahin', 'elif.sahin@example.com', '0500 000 00 05', NOW() - INTERVAL 140 DAY),
  ('Ahmet Kurt', 'ahmet.kurt@example.com', NULL, NOW() - INTERVAL 138 DAY),
  ('Merve Bulut', 'merve.bulut@example.com', '0500 000 00 07', NOW() - INTERVAL 136 DAY),
  ('Ali Işık', 'ali.isik@example.com', '0500 000 00 08', NOW() - INTERVAL 134 DAY),
  ('Büşra Öztürk', 'busra.ozturk@example.com', NULL, NOW() - INTERVAL 132 DAY),
  ('Hasan Polat', 'hasan.polat@example.com', '0500 000 00 10', NOW() - INTERVAL 130 DAY),
  ('Esra Korkmaz', 'esra.korkmaz@example.com', '0500 000 00 11', NOW() - INTERVAL 128 DAY),
  ('Hüseyin Demir', 'huseyin.demir@example.com', NULL, NOW() - INTERVAL 126 DAY),
  ('Derya Koç', 'derya.koc@example.com', '0500 000 00 13', NOW() - INTERVAL 124 DAY),
  ('Emre Erdem', 'emre.erdem@example.com', '0500 000 00 14', NOW() - INTERVAL 122 DAY),
  ('Gizem Toprak', 'gizem.toprak@example.com', NULL, NOW() - INTERVAL 120 DAY),
  ('Burak Aydın', 'burak.aydin@example.com', '0500 000 00 16', NOW() - INTERVAL 118 DAY),
  ('Seda Aslan', 'seda.aslan@example.com', '0500 000 00 17', NOW() - INTERVAL 116 DAY),
  ('Can Uçar', 'can.ucar@example.com', NULL, NOW() - INTERVAL 114 DAY),
  ('Ceren Kaya', 'ceren.kaya@example.com', '0500 000 00 19', NOW() - INTERVAL 112 DAY),
  ('Onur Doğan', 'onur.dogan@example.com', '0500 000 00 20', NOW() - INTERVAL 110 DAY),
  ('Pınar Aksoy', 'pinar.aksoy@example.com', NULL, NOW() - INTERVAL 108 DAY),
  ('Murat Ateş', 'murat.ates@example.com', '0500 000 00 22', NOW() - INTERVAL 106 DAY),
  ('Tuğba Çelik', 'tugba.celik@example.com', '0500 000 00 23', NOW() - INTERVAL 104 DAY),
  ('Serkan Özdemir', 'serkan.ozdemir@example.com', NULL, NOW() - INTERVAL 102 DAY),
  ('Özge Tekin', 'ozge.tekin@example.com', '0500 000 00 25', NOW() - INTERVAL 100 DAY),
  ('Ayşe Şahin', 'ayse.sahin@example.com', '0500 000 00 26', NOW() - INTERVAL 98 DAY),
  ('Mehmet Kurt', 'mehmet.kurt@example.com', NULL, NOW() - INTERVAL 96 DAY),
  ('Zeynep Bulut', 'zeynep.bulut@example.com', '0500 000 00 28', NOW() - INTERVAL 94 DAY),
  ('Mustafa Işık', 'mustafa.isik@example.com', '0500 000 00 29', NOW() - INTERVAL 92 DAY),
  ('Elif Öztürk', 'elif.ozturk@example.com', NULL, NOW() - INTERVAL 90 DAY),
  ('Ahmet Polat', 'ahmet.polat@example.com', '0500 000 00 31', NOW() - INTERVAL 88 DAY),
  ('Merve Korkmaz', 'merve.korkmaz@example.com', '0500 000 00 32', NOW() - INTERVAL 86 DAY),
  ('Ali Demir', 'ali.demir@example.com', NULL, NOW() - INTERVAL 84 DAY),
  ('Büşra Koç', 'busra.koc@example.com', '0500 000 00 34', NOW() - INTERVAL 82 DAY),
  ('Hasan Erdem', 'hasan.erdem@example.com', '0500 000 00 35', NOW() - INTERVAL 80 DAY),
  ('Esra Toprak', 'esra.toprak@example.com', NULL, NOW() - INTERVAL 78 DAY),
  ('Hüseyin Aydın', 'huseyin.aydin@example.com', '0500 000 00 37', NOW() - INTERVAL 76 DAY),
  ('Derya Aslan', 'derya.aslan@example.com', '0500 000 00 38', NOW() - INTERVAL 74 DAY),
  ('Emre Uçar', 'emre.ucar@example.com', NULL, NOW() - INTERVAL 72 DAY),
  ('Gizem Kaya', 'gizem.kaya@example.com', '0500 000 00 40', NOW() - INTERVAL 70 DAY),
  ('Burak Doğan', 'burak.dogan@example.com', '0500 000 00 41', NOW() - INTERVAL 68 DAY),
  ('Seda Aksoy', 'seda.aksoy@example.com', NULL, NOW() - INTERVAL 66 DAY),
  ('Can Ateş', 'can.ates@example.com', '0500 000 00 43', NOW() - INTERVAL 64 DAY),
  ('Ceren Çelik', 'ceren.celik@example.com', '0500 000 00 44', NOW() - INTERVAL 62 DAY),
  ('Onur Özdemir', 'onur.ozdemir@example.com', NULL, NOW() - INTERVAL 60 DAY),
  ('Pınar Tekin', 'pinar.tekin@example.com', '0500 000 00 46', NOW() - INTERVAL 58 DAY),
  ('Murat Yıldız', 'murat.yildiz@example.com', '0500 000 00 47', NOW() - INTERVAL 56 DAY),
  ('Tuğba Arslan', 'tugba.arslan@example.com', NULL, NOW() - INTERVAL 54 DAY),
  ('Serkan Güneş', 'serkan.gunes@example.com', '0500 000 00 49', NOW() - INTERVAL 52 DAY),
  ('Özge Sezer', 'ozge.sezer@example.com', '0500 000 00 50', NOW() - INTERVAL 50 DAY);

-- Formlar: sahip (kullanıcı sırası), başlık, durum, kaç gün önce açıldı, son gönderim kaç gün önce, gönderim sayısı
CREATE TEMPORARY TABLE seed_forms (
  title VARCHAR(200) PRIMARY KEY, owner_rn INT, status VARCHAR(20), opened INT, last_day INT, adet INT);
INSERT INTO seed_forms VALUES
  ('Müşteri memnuniyeti anketi',          1, 'yayında', 60,  0, 38),
  ('Web sitesi geri bildirim formu',      2, 'yayında', 50,  0, 27),
  ('Çalışan bağlılığı anketi',            3, 'kapalı',  56, 21, 21),
  ('Eğitim değerlendirme formu',          1, 'yayında', 35,  0, 14),
  ('Teknik destek memnuniyeti',           4, 'yayında', 28,  0, 10),
  ('Etkinlik geri bildirim formu',        3, 'kapalı',  42, 30,  8),
  ('Yemekhane hizmeti anketi',            5, 'yayında', 18,  0,  5),
  ('Kargo ve teslimat değerlendirmesi',   4, 'kapalı',  25, 15,  2),
  ('Yeni ürün fikirleri anketi',          2, 'taslak',   6,  0,  0),
  ('2027 eğitim ihtiyaç analizi',         6, 'taslak',   3,  0,  0);

INSERT INTO Forms (user_id, title, status, created_at)
SELECT u.user_id, sf.title, sf.status, NOW() - INTERVAL sf.opened DAY
FROM seed_forms sf
JOIN (SELECT user_id, ROW_NUMBER() OVER (ORDER BY user_id) AS rn FROM Users) u ON u.rn = sf.owner_rn
ORDER BY sf.opened DESC;

-- Gönderim zamanı formun açık olduğu aralığa, durum yaklaşık %70 / %20 / %10 dağıtılır.
-- CRC32 rastgele görünen ama her kurulumda aynı çıkan bir dağılım verir.
INSERT INTO Submissions (form_id, status, submitted_at)
WITH RECURSIVE seq (n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 38)
SELECT f.form_id,
       CASE WHEN CRC32(CONCAT('durum', f.form_id, '-', n)) % 10 < 7 THEN 'tamamlandı'
            WHEN CRC32(CONCAT('durum', f.form_id, '-', n)) % 10 < 9 THEN 'beklemede'
            ELSE 'iptal' END,
       NOW() - INTERVAL (sf.last_day * 1440
                         + CRC32(CONCAT('zaman', f.form_id, '-', n)) % ((sf.opened - sf.last_day) * 1440)) MINUTE AS zaman
FROM seed_forms sf
JOIN Forms f ON f.title = sf.title
JOIN seq ON seq.n <= sf.adet
ORDER BY zaman;

DROP TEMPORARY TABLE seed_forms;

-- Her gönderim için 3 cevap
INSERT INTO SubmissionAnswers (submission_id, field_name, answer_value)
SELECT s.submission_id, q.soru,
       CASE q.sira
         WHEN 1 THEN 1 + GREATEST(CRC32(CONCAT('a', s.submission_id)) % 5, CRC32(CONCAT('b', s.submission_id)) % 5)
         WHEN 2 THEN ELT(1 + CRC32(CONCAT('c', s.submission_id)) % 4, 'Evet', 'Evet', 'Kararsızım', 'Hayır')
         ELSE ELT(1 + CRC32(CONCAT('d', s.submission_id)) % 6,
                  'Genel olarak memnunum.', 'Süreç daha hızlı olabilir.', 'İlgili ve çözüm odaklı bir ekip.',
                  'Bilgilendirme yetersizdi.', 'Beklentimi karşıladı.', 'Eklemek istediğim bir şey yok.')
       END
FROM Submissions s
CROSS JOIN (SELECT 1 AS sira, 'Puan (1-5)' AS soru UNION ALL SELECT 2, 'Tavsiye eder misiniz?'
            UNION ALL SELECT 3, 'Görüşünüz') q
ORDER BY s.submission_id, q.sira;

-- Uygulama olayı örnekleri; form ve gönderim kayıtlarını tetikleyiciler yazar
INSERT INTO AuditLogs (user_id, action_type)
SELECT user_id, 'login' FROM Users;
