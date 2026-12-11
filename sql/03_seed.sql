-- sql/03_seed.sql
-- Sentetik test verisi. Yalnızca Node 1'de çalıştırılır (scripts/seed.sh), Node 2'ye replike olur.
-- Node 1 auto_increment_increment=2 kullandığı için ID'ler 1,3,5... gider; bu yüzden
-- ilişkiler sabit ID yerine mevcut satırlardan türetilir.
-- Beklenen: 50 Users, 10 Forms, ~125 Submissions, ~375 SubmissionAnswers, ~175 AuditLogs.

USE formdb;
SET SESSION cte_max_recursion_depth = 1000;

INSERT INTO Users (full_name, email)
WITH RECURSIVE seq (n) AS (
  SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 50
)
SELECT CONCAT('Test Kullanici ', LPAD(n, 3, '0')),
       CONCAT('user', LPAD(n, 3, '0'), '@example.com')
FROM seq;

-- İlk 10 kullanıcı birer form sahibi olur
INSERT INTO Forms (owner_user_id, title, description)
SELECT user_id, CONCAT('Anket ', LPAD(rn, 2, '0')), CONCAT('Sentetik test formu ', rn)
FROM (SELECT user_id, ROW_NUMBER() OVER (ORDER BY user_id) AS rn FROM Users) u
WHERE rn <= 10;

-- (form sırası + kullanıcı sırası) 4'e tam bölünen çiftler form doldurur
INSERT INTO Submissions (form_id, user_id)
SELECT f.form_id, u.user_id
FROM (SELECT form_id, ROW_NUMBER() OVER (ORDER BY form_id) AS rn FROM Forms) f
JOIN (SELECT user_id, ROW_NUMBER() OVER (ORDER BY user_id) AS rn FROM Users) u
  ON (f.rn + u.rn) % 4 = 0;

-- Her gönderim için 3 cevap
INSERT INTO SubmissionAnswers (submission_id, question_key, answer_text)
SELECT s.submission_id, q.k, CONCAT('Cevap ', q.k, ' / gonderim ', s.submission_id)
FROM Submissions s
CROSS JOIN (SELECT 'soru1' AS k UNION ALL SELECT 'soru2' UNION ALL SELECT 'soru3') q;

-- Denetim kayıtları
INSERT INTO AuditLogs (user_id, action, details)
SELECT user_id, 'LOGIN', 'seed' FROM Users;

INSERT INTO AuditLogs (user_id, action, details)
SELECT user_id, 'SUBMIT', CONCAT('submission ', submission_id) FROM Submissions;
