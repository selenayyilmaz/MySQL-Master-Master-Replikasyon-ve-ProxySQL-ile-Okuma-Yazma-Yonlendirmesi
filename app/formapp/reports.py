"""Rapor ekranındaki karmaşık sorgular.

Sütunları ekran sorgu sonucundan üretir. Sorgular SELECT ile başlamalı (WITH ile başlayan sorgu
ProxySQL'de '^SELECT' kuralına uymaz ve Node 1'e gider). Açıklamalar: docs/veritabani.md

Okuma yükünü azaltma (final sürüm): cached() sorgunun başına 'SELECT /* rapor_onbellek */' işaretini koyar.
ProxySQL'in 2 numaralı kuralı (proxysql/01_servers_users_rules.sql) bu sorguların sonucunu 10 sn saklar;
bu sürede Raporlar ekranı veritabanına hiç gitmeden açılır. Kullanıcı az önce yazdıysa işaret eklenmez.
"""

CACHE_HINT = "/* rapor_onbellek */"


def cached(sql):
    """SELECT ... -> SELECT /* rapor_onbellek */ ... (ProxySQL sorgu önbelleği kuralı bu işarete bakar)."""
    text = sql.lstrip()
    assert text[:6].upper() == "SELECT"
    return f"SELECT {CACHE_HINT}{text[6:]}"


REPORTS = [
    {
        "title": "Form performansı",
        "description": "Her formun sahibi, gönderim sayısı, tamamlanma oranı, gönderim başına ortalama cevap "
                       "sayısı ve gönderim sayısına göre sırası.",
        "techniques": "4 tablo JOIN, GROUP BY, koşullu toplama, RANK() pencere fonksiyonu",
        "sql": """
SELECT RANK() OVER (ORDER BY COUNT(DISTINCT s.submission_id) DESC) AS `Sıra`,
       f.title AS `Form`,
       u.full_name AS `Form sahibi`,
       f.status AS `Durum`,
       COUNT(DISTINCT s.submission_id) AS `Gönderim`,
       ROUND(100 * COUNT(DISTINCT CASE WHEN s.status = 'tamamlandı' THEN s.submission_id END)
             / NULLIF(COUNT(DISTINCT s.submission_id), 0), 1) AS `Tamamlanma %`,
       ROUND(COUNT(a.answer_id) / NULLIF(COUNT(DISTINCT s.submission_id), 0), 1) AS `Ort. cevap`,
       MAX(s.submitted_at) AS `Son gönderim`
FROM Forms f
JOIN Users u ON u.user_id = f.user_id
LEFT JOIN Submissions s ON s.form_id = f.form_id
LEFT JOIN SubmissionAnswers a ON a.submission_id = s.submission_id
GROUP BY f.form_id, f.title, u.full_name, f.status
ORDER BY `Sıra`, f.title""",
    },
    {
        "title": "Ortalamanın üzerindeki form sahipleri",
        "description": "Formları, form başına düşen genel ortalamadan daha çok gönderim alan kullanıcılar ve "
                       "denetim kayıtlarındaki son işlemleri.",
        "techniques": "JOIN, GROUP BY, HAVING içinde iç içe alt sorgu, ilişkili alt sorgu",
        "sql": """
SELECT u.full_name AS `Kullanıcı`,
       u.email AS `E-posta`,
       COUNT(DISTINCT f.form_id) AS `Form`,
       COUNT(s.submission_id) AS `Gönderim`,
       ROUND(COUNT(s.submission_id) / COUNT(DISTINCT f.form_id), 1) AS `Form başına`,
       (SELECT MAX(l.created_at) FROM AuditLogs l WHERE l.user_id = u.user_id) AS `Son işlem`
FROM Users u
JOIN Forms f ON f.user_id = u.user_id
LEFT JOIN Submissions s ON s.form_id = f.form_id
GROUP BY u.user_id, u.full_name, u.email
HAVING COUNT(s.submission_id) / COUNT(DISTINCT f.form_id) >
       (SELECT AVG(t.adet)
        FROM (SELECT COUNT(s2.submission_id) AS adet
              FROM Forms f2 LEFT JOIN Submissions s2 ON s2.form_id = f2.form_id
              GROUP BY f2.form_id) t)
ORDER BY `Gönderim` DESC, u.full_name""",
    },
    {
        "title": "Haftalık gönderim eğilimi",
        "description": "Son 8 haftada gelen gönderimler, bir önceki haftaya göre değişim, birikimli toplam ve "
                       "haftanın en çok gönderim alan formu.",
        "techniques": "Türetilmiş tablo (iç içe alt sorgu), LAG(), birikimli SUM() OVER, ROW_NUMBER() ile grup içi birinci",
        "sql": """
SELECT DATE_FORMAT(h.hafta, '%d.%m.%Y') AS `Hafta başı`,
       h.adet AS `Gönderim`,
       h.adet - LAG(h.adet) OVER (ORDER BY h.hafta) AS `Önceki haftaya göre`,
       SUM(h.adet) OVER (ORDER BY h.hafta) AS `Birikimli`,
       h.title AS `Haftanın formu`,
       h.form_adet AS `Formun gönderimi`
FROM (SELECT t.hafta, t.title, t.form_adet,
             SUM(t.form_adet) OVER (PARTITION BY t.hafta) AS adet,
             ROW_NUMBER() OVER (PARTITION BY t.hafta ORDER BY t.form_adet DESC, t.title) AS sira
      FROM (SELECT DATE(s.submitted_at) - INTERVAL WEEKDAY(s.submitted_at) DAY AS hafta,
                   f.form_id, f.title, COUNT(*) AS form_adet
            FROM Submissions s
            JOIN Forms f ON f.form_id = s.form_id
            WHERE s.submitted_at >= CURDATE() - INTERVAL WEEKDAY(CURDATE()) + 49 DAY
            GROUP BY hafta, f.form_id, f.title) t) h
WHERE h.sira = 1
ORDER BY h.hafta DESC""",
    },
]
