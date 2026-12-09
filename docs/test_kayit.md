# Test Kayıt Tablosu

Her test çalıştırmasından sonra ilgili satırı güncelleyin. Testi tekrar çalıştırdıysanız satırı silmeyin, altına yeni tarihle bir satır daha ekleyin.

- **Kanıt:** `results/` altındaki çıktı dosyası, varsa ekran görüntüsü (`docs/ekran/` altına).
- **Durum:** GEÇTİ / KALDI / BEKLİYOR.

| Tarih | Kriter / Senaryo | Sahip | Beklenen | Gerçekleşen | Kanıt | Durum |
|---|---|---|---|---|---|---|
| 08.12.2026 | Ağ ve port kontrolü | Kişi 2 | Node'lar ve 6033 ağdan erişilebilir; 6032 ağdan kapalı | Tüm kontroller geçti | `results/network/20261208_185152.txt` | GEÇTİ |
| 08.12.2026 | PX-06 runtime / disk tutarlılığı | Kişi 2 | main = runtime = disk | Tutarlı, ancak kural dosyası (Kişi 1) yüklenmeden önce çalıştı: sunucu/kullanıcı/kural tabloları 0 satır | `results/px06/20261208_185210.txt` | Kural dosyası yüklendikten sonra tekrarlanacak |
| 09.12.2026 | PX-06 runtime / disk tutarlılığı (kural dosyası yüklü) | Kişi 1 | main = runtime = disk | servers 2, users 2, query_rules 2 satır; tümü TUTARLI | `results/px06/20261209_233610.txt` | GEÇTİ |
| 09.12.2026 | PX-06 kalıcılık (`docker restart vtys-proxysql` sonrası) | Kişi 1 | Yapılandırma diskten aynen yüklenir | Restart sonrası tümü TUTARLI, iki backend ONLINE | `results/px06/20261209_233638.txt` | GEÇTİ |
| 09.12.2026 | PX-06 kalıcılık, uptime kanıtlı tekrar (Kişi 2'nin betiğine uptime satırı eklendi) | Kişi 1 | Restart sonrası uptime sıfırlanır, yapılandırma diskten aynen yüklenir | Restart öncesi uptime 609 sn (başlangıç 20:36:29 UTC) → sonrası 10 sn (başlangıç 20:47:05 UTC); tümü TUTARLI, iki backend ONLINE | `results/px06/20261209_234637.txt` (önce), `results/px06/20261209_234715.txt` (sonra) | GEÇTİ |
| | AC-01 Node erişimi | Kişi 2 | İki node'a test hesabıyla bağlantı kurulur | | `results/ac01/` | BEKLİYOR |
| | AC-02 İki yönlü replikasyon | Kişi 3 | dba ile Node 2'ye yazılan kayıt Node 1'de görünür | | | BEKLİYOR |
| | AC-03 Okuma yönlendirmesi (S1, 100 okuma) | Kişi 1 | 100 SELECT'in tamamı hostgroup 20 | | `results/rw_100/`, `results/s1_rw_routing/` | BEKLİYOR |
| | AC-04 Yazma yönlendirmesi (S1, 100 yazma) | Kişi 1 | 100 INSERT'in tamamı hostgroup 10 | | `results/rw_100/`, `results/s1_rw_routing/` | BEKLİYOR |
| | AC-05 Veri doğruluğu | Kişi 3 | İki node'da satır sayısı ve CHECKSUM TABLE aynı | | | BEKLİYOR |
| | AC-06 Yanlış yönlendirme | Kişi 1 | Test sorgularında yanlış hostgroup görülmez | | `results/rw_100/` | BEKLİYOR |
| | AC-07, AC-09 Performans, hata oranı | Kişi 2 | Baseline ile QPS, ort./P95, CPU, hata oranı karşılaştırması | | `results/perf/` | BEKLİYOR |
| | AC-08 Replikasyon gecikmesi | Kişi 3 | Gecikme en çok 2 sn (O-07) | | | BEKLİYOR |
| | AC-10 Transaction (S3) | Kişi 1 | Transaction içindeki sorgular hostgroup 10; ROLLBACK sonrası COUNT = 0 | | `results/s3_transaction/` | BEKLİYOR |
| | AC-11 Yetkisiz erişim (S4) | Kişi 1 | app_ro: SELECT başarılı; INSERT ve DROP 1142, CREATE USER 1227 | | `results/s4_unauthorized/` | BEKLİYOR |
| | AC-12 Dokümantasyon | Kişi 1 | Final rapor ve kurulum belgesi tamam | | `docs/kurulum.md`, final rapor | BEKLİYOR |
| | AC-13 Backend sağlığı | Kişi 2 | İki backend ONLINE, ping hatası yok | | `results/ac13/` | BEKLİYOR |
| | S2 Node 2 arızası | Kişi 2 | Node 2 durunca ProxySQL davranışı kaydedilir, geri dönüş gözlenir | | `results/s2/` | BEKLİYOR |
