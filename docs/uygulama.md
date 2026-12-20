# Web Uygulaması (Kişi 1 – Selenay)

**Karar:** Python 3.13 + Flask + Bootstrap 5. Uygulama `app` konteynerinde çalışır, adresi <http://localhost:5000>.
Yönetici hesabı `.env` içindeki `ADMIN_EMAIL` / `ADMIN_PASSWORD` değerleridir. Kurulum: [kurulum.md](kurulum.md).

## Veritabanına erişim

| İşlem | Yol | Nereye gider |
|---|---|---|
| Listeleme (`SELECT`) | ProxySQL 6033, `app_rw` | HG20: Node 2 (ağırlık 2), Node 1 (ağırlık 1) |
| Raporlar ekranındaki karmaşık sorgular | `SELECT /* rapor_onbellek */ ...` | ProxySQL sorgu önbelleği (10 sn), yoksa HG20 |
| Ekleme, güncelleme, silme | ProxySQL 6033, `app_rw`, transaction içinde | HG10, Node 1 |
| Yazmadan sonraki 3 sn içinde aynı kullanıcının okumaları | transaction içinde `SELECT` | HG10, Node 1 |
| İzleme: node durumu, gecikme | Node'lara doğrudan, `monitor` hesabı | Node 1 ve Node 2 |
| İzleme: hostgroup dağılımı | ProxySQL `stats` hesabı (salt okunur), Unix soketi | ProxySQL |

- Üçüncü satır, kullanıcının az önce kaydettiği veriyi Node 2 henüz yetişmemişken "kayıp" görmesini önler.
- 6032 portu ağa kapalı kalır. Panel, yalnızca `proxysql` ve `app` konteynerlerinin paylaştığı `/run/proxysql/admin.sock` soketini kullanır.
- Node 1, HG20'de ikincil okuyucudur (O-03, final sürüm). Node 2 kapalıyken okuma sayfaları Node 1'den çalışmaya devam eder (S2: 0 okuma hatası). İzleme sayfası düşen node'u gösterir.
- Rapor önbelleği: `reports.py` içindeki `cached()` sorgunun başına `/* rapor_onbellek */` ekler; ProxySQL kural 2 sonucu 10 sn saklar. Kullanıcı son 3 sn içinde yazdıysa işaret eklenmez, rapor güncel veriden hesaplanır. İzleme ekranında önbellekten yanıtlanan sorgular "Önbellek" (hostgroup -1) olarak görünür. Ölçüm: `bash tests/report_cache.sh`.

## Ekranlar ve özellikler (rapor ve sunum için)

Görüntüler `docs/ekran/uygulama/` altındadır.

| Görüntü | Açıklama |
|---|---|
| `11_giris.png` | **Giriş.** Kullanıcı, yönetici hesabıyla veya Google hesabıyla girer. Tüm formlar CSRF belirteciyle korunur. Giriş yapılmadan hiçbir sayfa açılmaz. |
| `12_ozet.png` | **Özet.** Kullanıcı, form ve gönderim sayılarını, son gönderimleri ve durum dağılımını tek ekranda gösterir. Sayılar ilgili listelere bağlantıdır. |
| `13_kullanicilar.png` | **Kullanıcılar.** Kullanıcılar aranır, eklenir, düzenlenir ve silinir. Aynı e-posta ikinci kez eklenemez (1062). Formu veya denetim kaydı olan kullanıcı silinemez (1451). |
| `14_formlar.png`, `15_form_detay.png` | **Formlar.** Formlar başlık, sahip ve duruma göre filtrelenir. Detay sayfası formun gönderimlerini listeler. Form silinince gönderimleri de silinir (CASCADE). |
| `17_gonderim_ekle.png`, `22_gonderim_detay.png` | **Gönderim ekleme.** Gönderim ve cevapları saklı yordamla tek transaction'da yazılır, biri başarısız olursa hiçbiri kalmaz. Yalnızca yayındaki formlar gönderim kabul eder. |
| `16_gonderimler.png` | **Gönderimler.** Tüm gönderimler duruma göre süzülür. Detay sayfasında cevaplar görülür ve durum değiştirilir. |
| `18_raporlar.png` | **Raporlar.** Üç karmaşık sorgunun sonucunu gösterir: form performansı, ortalamanın üzerindeki form sahipleri ve haftalık gönderim eğilimi. "Sorguyu göster" bağlantısı SQL'i ve kullanılan teknikleri açar. |
| `19_aktarim.png` | **Dışa / içe aktarma.** Kullanıcılar, formlar ve gönderimler JSON, XLSX ve XML olarak indirilir veya yüklenir. Var olan kayıtlar atlanır. Bir satır hatalıysa hiçbir kayıt yazılmaz. |
| `20_izleme.png` | **İzleme.** Node durumu, replikasyon gecikmesi ve sorguların hostgroup dağılımı 3 saniyede bir yenilenir. 2 saniyelik gecikme eşiği grafikte kesikli çizgidir. |
| `21_denetim.png` | **Denetim kayıtları.** AuditLogs tablosunu yeniden eskiye listeler: kim, ne zaman, hangi işlemi yaptı ve hangi değer değişti. Form ve gönderim kayıtlarını tetikleyiciler yazar. |
| `23_form_devret.png` | **Formları devret.** Formu olan kullanıcı silinemez; formları tek işlemde başka kullanıcıya devredilir (saklı yordam). Her devir denetim kaydına geçer. |

## Google ile girişi açma

1. <https://console.cloud.google.com> adresinde bir proje açın, **Google Auth Platform** bölümünde uygulama türünü **External** seçin ve girecek Gmail adreslerini **Test users** listesine ekleyin.
2. **Clients → Create client → Web application** yolunu izleyin. **Authorized redirect URIs** alanına şunu yazın: `http://localhost:5000/auth/google/callback`
3. Client ID ve secret değerlerini `.env` içindeki `GOOGLE_CLIENT_ID` ve `GOOGLE_CLIENT_SECRET` satırlarına yazın, `docker compose up -d app` çalıştırın.
4. Girecek kişiyi **Kullanıcılar → Yeni kullanıcı** ile Gmail adresiyle ekleyin. Kayıtlı olmayan Google hesapları giremez.

Uygulamayı `127.0.0.1` ile değil `localhost` ile açın; Google adresi birebir karşılaştırır.

## Veritabanı nesneleriyle bağlantı

Tetikleyiciler, saklı yordamlar, hata yönetimi ve karmaşık sorgular: [veritabani.md](veritabani.md).

- **Gönderim ekleme** `sp_submit_form`, **form devri** `sp_transfer_forms` yordamını çağırır. Yordamların `SIGNAL` mesajı kullanıcıya aynen gösterilir.
- Uygulama her yazmadan önce `SET @app_user_id = <kullanıcı>` çalıştırır; tetikleyiciler işlemi yapanı buradan okur.
- Uygulama AuditLogs'a yalnızca tetikleyicinin göremeyeceği olayları yazar: giriş ve içe aktarma.

## Test

```bash
bash tests/run_app_test.sh     # sonuç: results/app/<zaman>.txt
```

Betik çalışan uygulamaya gerçek HTTP istekleri gönderir, oluşturduğu kayıtları sonunda siler. Google girişi, Google'ın yanıtı taklit edilerek sınanır.
