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
| 12.12.2026 | Temiz kurulum (`down -v` sonrası replikasyon + şema + seed) | Kişi 2 | İki yönlü replikasyon IO/SQL Yes, seed iki node'da aynı | IO/SQL Yes, gecikme 0; 50/10/125/375/175 satır iki node'da eşit | `scripts/replication_setup.sh`, `scripts/seed.sh` konsol çıktısı | GEÇTİ |
| 12.12.2026 | PX-06 runtime / disk tutarlılığı (temiz kurulum) | Kişi 2 | main = runtime = disk | servers 2, users 2, query_rules 2; tümü TUTARLI, iki backend ONLINE | `results/px06/20261212_163904.txt` | GEÇTİ |
| 12.12.2026 | Hata kodları (4.6) | Kişi 3 | 1062, 1452, 1451, 1290, 1142 tetiklenir | Beş hata kodu da beklendiği gibi döndü | `results/errors/20261212_164119.txt` | GEÇTİ |
| 12.12.2026 | AC-01 Node erişimi | Kişi 2 | İki node'a test hesabıyla bağlantı kurulur | app_ro ile node1 (read_only=0) ve node2 (read_only=1) bağlantısı başarılı, MySQL 8.4.13 | `results/ac01/20261212_163937.txt` | GEÇTİ |
| 12.12.2026 | AC-02 İki yönlü replikasyon | Kişi 3 | dba ile Node 2'ye yazılan kayıt Node 1'de görünür | dba ile Node 2'ye INSERT başarılı (1290 yok), kayıt Node 1'de görüldü, ID çift (Node 2 üretimi) | `results/ac/20261212_164053.txt` (Kişi 3'ün ilk koşusu: `results/ac/20261212_024800.txt`) | GEÇTİ |
| 12.12.2026 | AC-03 Okuma yönlendirmesi (S1, 100 okuma) | Kişi 1 | 100 SELECT'in tamamı hostgroup 20 | 100 SELECT → HG20 (count_star=100); S1'de SELECT HG20 | `results/rw_100/20261212_163935.txt`, `results/s1_rw_routing/20261212_163924.txt` | GEÇTİ |
| 12.12.2026 | AC-04 Yazma yönlendirmesi (S1, 100 yazma) | Kişi 1 | 100 INSERT'in tamamı hostgroup 10 | 100 INSERT → HG10 (count_star=100); S1'de INSERT/DELETE HG10 | `results/rw_100/20261212_163935.txt`, `results/s1_rw_routing/20261212_163924.txt` | GEÇTİ |
| 12.12.2026 | AC-05 Veri doğruluğu | Kişi 3 | İki node'da satır sayısı ve CHECKSUM TABLE aynı | 5 tabloda satır sayıları (Users 152, Forms 10, Submissions 125, SubmissionAnswers 375, AuditLogs 175) ve checksum'lar eşit | `results/ac/20261212_164053.txt` | GEÇTİ |
| 12.12.2026 | AC-06 Yanlış yönlendirme | Kişi 1 | Test sorgularında yanlış hostgroup görülmez | HG10'da SELECT, HG20'de INSERT yok | `results/rw_100/20261212_163935.txt` | GEÇTİ |
| 12.12.2026 | AC-07, AC-09 Performans, hata oranı | Kişi 2 | Baseline ile QPS, ort./P95, CPU, hata oranı karşılaştırması; hata oranı ≤ %1 | 3 iş yükü × 4 thread × 2 mimari (24 koşu, 60 sn) ölçüldü. En yüksek hata oranı %0,0166. ProxySQL mimarisi QPS'te çoğu koşuda geride (read_only −%28…−58, read_write −%21…−39, write_only 16 thread'de +%2,4); okuma yükünde 1 CPU'lu ProxySQL %96–99 CPU ile darboğaz. Yük altında okumalar HG20'de | `results/perf/20261212_164129/summary.md`, `graphs/` | GEÇTİ |
| 12.12.2026 | AC-08 Replikasyon gecikmesi | Kişi 3 | Gecikme en çok 2 sn (O-07) | 1000 INSERT yükü altında 20 örnek; IO/SQL hep Yes, en yüksek gecikme 1 sn | `results/replication/20261212_164102.log`, `results/ac/20261212_164053.txt` | GEÇTİ |
| 12.12.2026 | AC-10 Transaction (S3) | Kişi 1 | Transaction içindeki sorgular hostgroup 10; ROLLBACK sonrası COUNT = 0 | BEGIN, INSERT, transaction içi SELECT ve ROLLBACK HG10; ROLLBACK sonrası COUNT = 0 (HG20) | `results/s3_transaction/20261212_163927.txt` | GEÇTİ |
| 12.12.2026 | AC-11 Yetkisiz erişim (S4) | Kişi 1 | app_ro: SELECT başarılı; INSERT ve DROP 1142, CREATE USER 1227 | SELECT başarılı; INSERT 1142, DROP 1142, CREATE USER 1227 | `results/s4_unauthorized/20261212_163928.txt` | GEÇTİ |
| | AC-12 Dokümantasyon | Kişi 1 | Final rapor ve kurulum belgesi tamam | | `docs/kurulum.md`, final rapor | BEKLİYOR |
| 12.12.2026 | AC-13 Backend sağlığı | Kişi 2 | İki backend ONLINE, ping hatası yok | HG10 172.28.0.11 ve HG20 172.28.0.12 ONLINE; son 5 dk 19+19 ping, 0 hata; ConnERR 0 | `results/ac13/20261212_163938.txt` | GEÇTİ |
| 12.12.2026 | S2 Node 2 arızası | Kişi 2 | Node 2 durunca ProxySQL davranışı kaydedilir, geri dönüş gözlenir | Node 2 kapalıyken yazma 0 hata (HG10), okuma 2 hata (HG20'de başka sunucu yok, failover kapsam dışı); başlatmadan 4 sn sonra okumalar node2'ye döndü; replikasyon IO/SQL Yes, gecikme 0 | `results/s2/20261212_163945/` | GEÇTİ |
