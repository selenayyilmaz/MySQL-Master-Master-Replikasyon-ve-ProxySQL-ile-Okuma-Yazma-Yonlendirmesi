# Veritabanı Nesneleri (Kişi 2 – Enes)

Raporun **3 (Veri Yapısı)**, **4 (Sorgular)** ve **5 (VTYS Araç Kullanımı)** bölümleri ile sunum için özet.
Nesneler `scripts/replication_setup.sh` ile yalnızca Node 1'de oluşturulur, Node 2'ye replike olur.

## 1. Şema değişiklikleri (`sql/01_schema.sql`)

ER diyagramına eklenecek 4 sütun:

| Tablo | Sütun | Tür | Amaç |
|---|---|---|---|
| Users | `phone` | VARCHAR(20), boş olabilir | SMS uyarısı. `CHECK` kısıtı hatalı numarayı reddeder (3819). |
| Users | `auth_provider` | ENUM('local','google'), varsayılan 'local' | Giriş yöntemi |
| Users | `provider_user_id` | VARCHAR(255), boş olabilir | Google hesabının değişmeyen kimliği. `(auth_provider, provider_user_id)` UNIQUE: bir Google hesabı tek kullanıcıya bağlanır. |
| AuditLogs | `detail` | VARCHAR(600), boş olabilir | Hangi kaydın hangi değerden hangi değere geçtiği. Yalnızca işlem türü, neyin değiştiğini göstermiyordu. |

## 2. Tetikleyiciler (`sql/04_triggers.sql`)

**Amaç:** Form ve gönderim değişikliklerini, hangi yoldan yapılırsa yapılsın denetim kaydına almak (DBR-11).

| Tetikleyici | Ne zaman | AuditLogs kaydı |
|---|---|---|
| `trg_forms_after_insert` | Form eklenince | `form_insert` |
| `trg_forms_after_update` | Başlık, durum veya sahip değişince | `form_update`, eski -> yeni değer |
| `trg_forms_before_delete` | Form silinmeden önce | `form_delete`, birlikte silinen gönderim sayısı |
| `trg_submissions_after_insert` | Gönderim eklenince | `submission_insert` |
| `trg_submissions_after_update` | Gönderim durumu değişince | `submission_update`, eski -> yeni durum |
| `trg_submissions_after_delete` | Gönderim silinince | `submission_delete` |

- **İşlemi yapan:** Uygulama `SET @app_user_id` ile bildirir; bildirilmemişse form sahibi yazılır.
- **Form silme neden BEFORE:** MySQL, `ON DELETE CASCADE` ile silinen satırlar için tetikleyici çalıştırmaz. Gönderimler bu yüzden silinmeden önce sayılır.
- **Replikasyon:** `binlog_format=ROW` olduğundan tetikleyici yalnızca yazmanın yapıldığı node'da çalışır; denetim kaydı diğer node'da ikinci kez oluşmaz (testte CHECKSUM ile doğrulandı).

## 3. Saklı yordamlar (`sql/05_procedures.sql`)

| Yordam | Amaç | Uygulamadaki yeri |
|---|---|---|
| `sp_submit_form(form_id, cevaplar JSON)` | Formun yayında olduğunu denetler, gönderimi ve bütün cevaplarını tek transaction'da yazar | Formlar → form → Gönderim ekle (`views.py`, `create_submission`) |
| `sp_transfer_forms(eski_sahip, yeni_sahip)` | Bir kullanıcının bütün formlarını başkasına devreder. Formu olan kullanıcı silinemediği (1451) için gerekir. | Kullanıcılar → kullanıcı → Formları devret (`views.py`, `user_transfer`) |

- `SQL SECURITY INVOKER`: yordam çağıranın yetkileriyle çalışır. `app_rw` hesabında `EXECUTE` vardır, `app_ro` çağıramaz (1370).
- `CALL`, `^SELECT` kuralına uymadığı için ProxySQL tarafından Node 1'e (HG10) gönderilir.

## 4. Hata yönetimi (yordamların içinde)

| Yapı | Kullanım |
|---|---|
| `CONTINUE HANDLER FOR NOT FOUND` | Form bulunamazsa yordam kesilmez, anlaşılır mesaj üretilir |
| `EXIT HANDLER FOR SQLEXCEPTION` + `RESIGNAL` | Her hatada `ROLLBACK`; hata özgün koduyla uygulamaya iletilir |
| `EXIT HANDLER FOR 1205, 1213` | Kilit beklemesi ve deadlock "tekrar deneyin" mesajına çevrilir |
| `SIGNAL SQLSTATE '45000'` | İş kuralı ihlali (hata 1644); mesaj ekranda aynen görünür |

Örnek: kapalı forma gönderim denenirse ekranda "Yalnızca yayındaki formlara gönderim yapılabilir." yazar, hiçbir tabloya kayıt düşmez.

## 5. Karmaşık sorgular (`app/formapp/reports.py`, Raporlar ekranı)

| Sorgu | Ne gösterir | Teknikler |
|---|---|---|
| Form performansı | Formların gönderim sayısı, tamamlanma oranı ve sırası | 4 tablo JOIN, GROUP BY, koşullu toplama, `RANK()` |
| Ortalamanın üzerindeki form sahipleri | Form başına genel ortalamadan çok gönderim alan kullanıcılar ve son işlemleri | HAVING içinde iç içe alt sorgu, ilişkili alt sorgu |
| Haftalık gönderim eğilimi | Son 8 hafta: gönderim, önceki haftaya göre fark, birikimli toplam, haftanın formu | İç içe türetilmiş tablo, `LAG()`, birikimli `SUM() OVER`, `ROW_NUMBER()` |

İlk iki sorguyu Kişi 1 yazdı, Kişi 2 gözden geçirip aynen bıraktı; üçüncüyü Kişi 2 ekledi. Üçü de `SELECT` ile başladığı için Node 2'den okunur.

## 6. Demo sırası (sunum ve video)

1. **Yordam + tetikleyici:** Yayındaki bir forma gönderim ekleyin, sonra **Denetim kayıtları**nı açın: en üstte `submission_insert` görünür.
2. **SIGNAL:** Yayındaki bir formun "Gönderim ekle" sayfasını açık bırakın, formu başka sekmede "kapalı" yapın, sonra gönderin: yordamın mesajı görünür.
3. **Devir:** Formu olan bir kullanıcıyı silmeyi deneyin (reddedilir), formlarını devredin, denetim kaydında sahip değişikliğini gösterin.
4. **Karmaşık sorgu:** **Raporlar** → "Sorguyu göster".

## 7. Test

```bash
bash tests/db_objects.sh     # sonuç: results/db_objects/<zaman>.txt
```

Son sonuç: `results/db_objects/20261216_143229.txt`, tüm kontroller geçti.
