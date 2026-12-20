# Kurulum Kılavuzu (NFR-05)

Bu kılavuz ortamı sıfırdan, aynı sonuçla tekrar kurmak içindir. Ortam kararı ve IP/port planı: [ortam-plani.md](ortam-plani.md).

## 0. Gereksinimler

| Araç | Not |
|---|---|
| Docker Desktop (Windows/macOS) veya Docker Engine + Compose v2 (Linux) | Windows'ta WSL2 arka ucu açık olmalı |
| Bash | Linux/macOS yerleşik; Windows'ta **Git Bash** |
| Python 3.10+ | Yalnızca performans analizi/grafikleri için (`pip install -r tests/perf/requirements.txt`) |
| Donanım | En az 4 çekirdek, 8 GB RAM önerilir |

Tüm komutlar repo kök dizininde çalıştırılır.

## Hızlı kurulum (sıfırdan, tam sıra)

```bash
cp .env.example .env
docker compose up -d --build          # 2. ortam
bash scripts/check_network.sh         # 3. ağ / port
bash scripts/replication_setup.sh     # 4. replikasyon + şema + hesaplar
bash scripts/seed.sh                  # 4. sentetik veri
bash scripts/proxysql_setup.sh        # 5. ProxySQL + PX-06
bash tests/run_app_test.sh            # web uygulaması testi, ardından http://localhost:5000
# 6. kabul testleri (tabloya bakın)
```

Her adım bir öncekinin bitmesini bekler; sıra değiştirilmemelidir (ProxySQL'in monitor ve uygulama hesapları 4. adımda oluşur).

## 1. Yapılandırma

```bash
cp .env.example .env        # şifreleri gerekirse düzenleyin
```

`.env` içindeki `MONITOR_*`, `APP_RW_*`, `APP_RO_*`, `REPL_*`, `DBA_*` değerleri Kişi 3'ün `sql/02_users_grants.sql` ve Kişi 1'in `proxysql/01_servers_users_rules.sql` dosyalarındaki şifrelerle **aynı** olmalıdır. `APP_DB=formdb` (uygulama veritabanı) boş bırakılmamalıdır; testler bu değeri kullanır.

MySQL yapılandırmaları (Kişi 3): `config/mysql/node1/*.cnf`, `config/mysql/node2/*.cnf`. Öne çıkan ayarlar: `binlog_format=ROW`, GTID açık, `auto_increment_increment=2` (Node 1 tek, Node 2 çift ID), Node 2'de `read_only=1`, `mysql_native_password=ON` (ProxySQL uyumluluğu için). Bu klasörlerdeki her `.cnf` açılışta konteynerdeki `/etc/mysql/conf.d/` içine 0644 izniyle kopyalanır (Windows'ta MySQL'in world-writable dosyaları yok sayması sorununu önler). cnf değiştirince: `docker compose restart node1 node2`.

## 2. Ortamı başlatma

```bash
docker compose up -d --build      # node1, node2, proxysql, bench, app
docker compose ps                 # node1/node2 "healthy" olmalı
```

İlk açılışta MySQL veri dizinini oluşturur (~30 sn). ProxySQL, iki node healthy olunca başlar.

## 3. Ağ ve port doğrulaması

```bash
bash scripts/check_network.sh
```

Kontroller: IP'ler, `ping`, node1/node2:3306 ve proxysql:6033 **açık**, proxysql:6032 ağdan **kapalı**, admin arayüzü yalnızca 127.0.0.1'de açık. Çıktı `results/network/` altına kaydedilir.

## 4. MySQL replikasyonu ve hesaplar (Kişi 3)

```bash
bash scripts/replication_setup.sh
bash scripts/seed.sh
```

`replication_setup.sh` sırasıyla:
1. `repl` hesabını iki node'da binlog'a yazmadan (`sql_log_bin=0`) açar,
2. iki yönlü GTID replikasyonunu kurar: Node 2 → `SOURCE_HOST='node1'`, Node 1 → `SOURCE_HOST='node2'` (port 3306, `SOURCE_AUTO_POSITION=1`, `GET_SOURCE_PUBLIC_KEY=1`),
3. `sql/01_schema.sql` (veritabanları `formdb` ve `sbtest`, 5 tablo), `sql/02_users_grants.sql` (`repl`, `monitor`, `app_rw`, `app_ro`, `dba`), `sql/04_triggers.sql` (6 tetikleyici) ve `sql/05_procedures.sql` (2 yordam) dosyalarını **yalnızca Node 1'de** çalıştırır; Node 2'ye replikasyonla geçer,
4. Node 2'nin GTID olarak yetişmesini bekler ve iki node'un `SHOW REPLICA STATUS` özetini basar (IO/SQL `Yes`, `Seconds_Behind_Source: 0` beklenir).

`seed.sh`, `sql/03_seed.sql`'i Node 1'de çalıştırır (Users doluysa atlar) ve iki node'daki satır sayılarını yan yana gösterir. Beklenen: 50 Users, 10 Forms, 125 Submissions, 375 SubmissionAnswers, 185 AuditLogs; iki sütun aynı olmalıdır.

Replikasyonu sonradan izlemek için: `bash scripts/monitor_replication.sh [örnek=15] [aralık_sn=1] [--yuk]` → `results/replication/`.

## 5. ProxySQL yapılandırması

```bash
bash scripts/proxysql_setup.sh
```

Betik sırasıyla:
1. `.env`'deki monitor kullanıcı adı ve şifresini yazar,
2. `proxysql/01_servers_users_rules.sql` (Kişi 1) varsa admin arayüzünde çalıştırır,
3. tüm modüller için `LOAD ... TO RUNTIME` ve `SAVE ... TO DISK` yapar,
4. **PX-06** kontrolünü (`scripts/check_px06.sh`) çalıştırır: main / runtime / disk tablolarını karşılaştırır.

Admin arayüzüne elle bağlanmak için (6032 yalnızca konteyner içi loopback'te açık):

```bash
docker run --rm -it --network container:vtys-proxysql vtys-bench:latest mysql -h127.0.0.1 -P6032 -uadmin -padmin
```

Kalıcılık testi (PX-06): `docker restart vtys-proxysql` sonrası `bash scripts/check_px06.sh` yine TUTARLI çıkmalıdır (yapılandırma `/var/lib/proxysql/proxysql.db`'den yüklenir).
`docker compose down` ProxySQL konteynerini siler, yapılandırma `proxysql.cnf`'e döner; `scripts/proxysql_setup.sh` yeniden çalıştırılır.

## 6. Kabul testleri

| Kriter | Sahip | Komut | Kanıt dosyası |
|---|---|---|---|
| AC-01 Node erişimi | Kişi 2 | `bash tests/ac01_node_access.sh` (hesap: app_ro; argümanla değiştirilebilir) | `results/ac01/` |
| AC-02, AC-05, AC-08 Replikasyon, veri doğruluğu, gecikme | Kişi 3 | `bash scripts/ac_kanit.sh` | `results/ac/`, `results/replication/` |
| S1 Okuma/yazma yönlendirmesi | Kişi 1 | `bash tests/run_sql_test.sh s1_rw_routing app_rw` | `results/s1_rw_routing/` |
| AC-03, AC-04, AC-06 100 okuma + 100 yazma | Kişi 1 | `bash tests/run_rw_100.sh` | `results/rw_100/` |
| AC-10 Transaction (S3) | Kişi 1 | `bash tests/run_sql_test.sh s3_transaction app_rw` | `results/s3_transaction/` |
| AC-11 Yetkisiz erişim (S4) | Kişi 1 | `bash tests/run_sql_test.sh s4_unauthorized app_ro` | `results/s4_unauthorized/` |
| Hata kodları (1062, 1451, 1452, 1290, 1142) | Kişi 3 | `bash scripts/error_demos.sh` | `results/errors/` |
| AC-13 Backend sağlığı | Kişi 2 | `bash tests/ac13_backend_health.sh` | `results/ac13/` |
| Tetikleyici, saklı yordam, hata yönetimi | Kişi 2 | `bash tests/db_objects.sh` ([veritabani.md](veritabani.md)) | `results/db_objects/` |
| Web uygulaması uçtan uca | Kişi 1 | `bash tests/run_app_test.sh` ([uygulama.md](uygulama.md)) | `results/app/` |
| S2 Node 2 arızası | Kişi 2 | `bash tests/s2_node2_failure.sh` | `results/s2/<zaman>/ozet.txt` |
| Rapor önbelleği (okuma yükü) | Kişi 2 | `bash tests/report_cache.sh [N]` | `results/report_cache/` |
| AC-07, AC-09 Performans | Kişi 2 | `bash tests/perf/run_bench.sh` ardından `python tests/perf/analyze.py results/perf/<zaman>` | `results/perf/<zaman>/summary.md`, `graphs/*.png` |

S2 testi Node 2'yi gerçekten durdurur ve yeniden başlatır; diğer testlerle aynı anda çalıştırılmamalıdır. Node 2 kapalıyken okumalar HG20'deki Node 1'den sürer (final sürüm, O-03); yazmalar Node 1 üzerinden sürer. Otomatik yazıcı failover'ı kapsam dışıdır.

### Performans testi ayrıntısı

- İki mimari: **baseline** (bench → tek MySQL) ve **proxysql** (bench → ProxySQL → node1/node2).
- İş yükleri: `oltp_read_only`, `oltp_write_only`, `oltp_read_write`; thread: 1, 4, 8, 16; her koşu 60 sn (`.env` ile değişir).
- Veri: `sbtest` veritabanı, 4 tablo × 100.000 satır. Proxysql mimarisinde veri node1'de hazırlanır, node2'ye replike olması beklenir.
- Ölçülen: QPS, TPS, ortalama ve P95 gecikme, hata oranı (`ignored errors / (queries + errors)`), konteyner CPU'su (`docker stats`).
- Her proxysql koşusunda `stats_mysql_query_digest` sıfırlanır ve koşu sonu hostgroup dağılımı `hostgroup_*.txt` olarak saklanır (okumaların HG20'ye gittiğinin yük altında kanıtı).
- `BENCH_SKIP_TRX=on`: ProxySQL açık transaction içindeki tüm sorguları HG10'a sabitler; okuma/yazma ayrımını ölçebilmek için sysbench BEGIN/COMMIT göndermez. Bu ayar iki mimaride de aynıdır.
- Adil karşılaştırma için `baseline.cnf`'deki binlog/InnoDB ayarları (`log_bin`, `binlog_format=ROW`, `sync_binlog=1`, `innodb_flush_log_at_trx_commit=1`, GTID) node cnf'leriyle aynı tutulmalıdır; yalnızca replikasyona özgü ayarlar baseline'da yoktur.

## 7. Durdurma / sıfırlama

```bash
docker compose --profile baseline stop      # durdur (veri korunur)
docker compose --profile baseline down      # konteynerleri sil (veri volume'lerde kalır)
docker compose --profile baseline down -v   # her şeyi sil (MySQL verisi dahil) - sıfırdan kurulum
```

## Sorun giderme

| Belirti | Çözüm |
|---|---|
| `MYSQL_ROOT_PASSWORD ... .env dosyası yok` | `cp .env.example .env` |
| node "unhealthy" | `docker logs vtys-node1`; cnf hatası varsa düzeltip `docker compose restart node1` |
| `World-writable config file ... is ignored` | cnf'yi doğrudan `/etc/mysql/conf.d`'ye bağlamayın; `config/mysql/nodeX/` klasörünü kullanın |
| ProxySQL backend `SHUNNED` | monitor hesabı/şifresi node'larda yok veya `.env` ile farklı: `bash tests/ac13_backend_health.sh` hatalara bakın |
| `Access denied ... caching_sha2_password` (ProxySQL üzerinden) | Kimlik doğrulama uyumsuzluğu riski; hesapları `mysql_native_password` ile oluşturun (MySQL 8.4'te `mysql_native_password=ON` gerekir) |
| `replication_setup.sh`: "replikasyonu 60 sn içinde başlamadı" | `docker exec vtys-node2 mysql -uroot -p... -e "SHOW REPLICA STATUS\G"` ile `Last_IO_Error`'a bakın; eski veriyle çakışma varsa `docker compose --profile baseline down -v` ile sıfırlayıp baştan kurun |
| Uygulamada form kaydederken "değer geçerli değil", durumlar `yayÄ±nda` gibi bozuk | Veritabanı 15.12.2026 öncesi `lib.sh` ile kurulmuş (istemci latin1). `docker compose --profile baseline down -v` ile sıfırlayıp baştan kurun |
| Uygulamada gönderim eklerken hata, `PROCEDURE ... does not exist` veya `Unknown column 'detail'` | Veritabanı 16.12.2026 öncesi şemayla kurulmuş. `docker compose --profile baseline down -v` ile sıfırlayıp baştan kurun |
| Uygulamaya girilemiyor | `.env` içinde `ADMIN_EMAIL` ve `ADMIN_PASSWORD` olmalı (`.env.example`'dan ekleyin), sonra `docker compose up -d app` |
| İzleme sayfasında "ProxySQL istatistikleri okunamadı" | ProxySQL konteyneri eski yapılandırmayla açılmış: `docker compose up -d --force-recreate proxysql` ve `bash scripts/proxysql_setup.sh` |
| Testlerde `APP_DB gerekli` hatası | `.env` içinde `APP_DB=formdb` olmalı |
| Git Bash'te yol hataları | Betikler `MSYS_NO_PATHCONV=1` ayarlar; komutları doğrudan yazarken siz de `export MSYS_NO_PATHCONV=1` yapın |

## 8. Otomatik Uyarı (Alert) Servisi

Web uygulamasından bağımsız olarak çalışan Python servisi (`alert/alert_service.py`), node kesintisi veya 2 saniyeyi aşan replikasyon gecikmesinde SMTP üzerinden e-posta gönderir. Başlatmak için `.env` dosyasında `SMTP_USER`, `SMTP_PASSWORD` ve `ALERT_EMAIL_TO` alanlarını doldurup şu komutu çalıştırın:

```bash
docker compose -f docker-compose.yml -f docker-compose.alert.yml up -d --build alert
docker logs -f vtys-alert
```
