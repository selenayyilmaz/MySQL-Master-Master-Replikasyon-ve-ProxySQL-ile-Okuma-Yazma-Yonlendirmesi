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

## 1. Yapılandırma

```bash
cp .env.example .env        # şifreleri gerekirse düzenleyin
```

`.env` içindeki `MONITOR_*`, `APP_RW_*`, `APP_RO_*` değerleri Kişi 3'ün `sql/02_users_grants.sql` ve Kişi 1'in `proxysql/01_servers_users_rules.sql` dosyalarındaki şifrelerle **aynı** olmalıdır.

MySQL yapılandırmaları (Kişi 3): `config/mysql/node1/*.cnf`, `config/mysql/node2/*.cnf`. Bu klasörlerdeki her `.cnf` açılışta konteynerdeki `/etc/mysql/conf.d/` içine 0644 izniyle kopyalanır (Windows'ta MySQL'in world-writable dosyaları yok sayması sorununu önler). cnf değiştirince: `docker compose restart node1 node2`.

## 2. Ortamı başlatma

```bash
docker compose up -d --build      # node1, node2, proxysql, bench
docker compose ps                 # node1/node2 "healthy" olmalı
```

İlk açılışta MySQL veri dizinini oluşturur (~30 sn). ProxySQL, iki node healthy olunca başlar.

## 3. Ağ ve port doğrulaması

```bash
bash scripts/check_network.sh
```

Kontroller: IP'ler, `ping`, node1/node2:3306 ve proxysql:6033 **açık**, proxysql:6032 ağdan **kapalı**, admin arayüzü yalnızca 127.0.0.1'de açık. Çıktı `results/network/` altına kaydedilir.

## 4. MySQL replikasyonu ve hesaplar (Kişi 3)

Kişi 3'ün `sql/` betikleri node'lara şu şekilde uygulanır (örnek):

```bash
set -a; source .env; set +a
docker exec -i vtys-node1 mysql -uroot -p"$MYSQL_ROOT_PASSWORD" < sql/02_users_grants.sql
docker exec -i vtys-node1 mysql -uroot -p"$MYSQL_ROOT_PASSWORD" < sql/01_schema.sql
```

Replikasyonda kaynak adresleri: Node 2 → `SOURCE_HOST='node1'`, Node 1 → `SOURCE_HOST='node2'` (port 3306).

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

## 6. Kabul testleri (Kişi 2)

| Kriter | Komut | Kanıt dosyası |
|---|---|---|
| AC-01 Node erişimi | `bash tests/ac01_node_access.sh` (hesap: app_ro; argümanla değiştirilebilir) | `results/ac01/` |
| AC-13 Backend sağlığı | `bash tests/ac13_backend_health.sh` | `results/ac13/` |
| S2 Node 2 arızası | `bash tests/s2_node2_failure.sh` | `results/s2/<zaman>/ozet.txt` |
| AC-07, AC-09 Performans | `bash tests/perf/run_bench.sh` ardından `python tests/perf/analyze.py results/perf/<zaman>` | `results/perf/<zaman>/summary.md`, `graphs/*.png` |

### Performans testi ayrıntısı

- İki mimari: **baseline** (bench → tek MySQL) ve **proxysql** (bench → ProxySQL → node1/node2).
- İş yükleri: `oltp_read_only`, `oltp_write_only`, `oltp_read_write`; thread: 1, 4, 8, 16; her koşu 60 sn (`.env` ile değişir).
- Veri: `sbtest` veritabanı, 4 tablo × 100.000 satır. Proxysql mimarisinde veri node1'de hazırlanır, node2'ye replike olması beklenir.
- Ölçülen: QPS, TPS, ortalama ve P95 gecikme, hata oranı (`ignored errors / (queries + errors)`), konteyner CPU'su (`docker stats`).
- Her proxysql koşusunda `stats_mysql_query_digest` sıfırlanır ve koşu sonu hostgroup dağılımı `hostgroup_*.txt` olarak saklanır (okumaların HG20'ye gittiğinin yük altında kanıtı).
- `BENCH_SKIP_TRX=on`: ProxySQL açık transaction içindeki tüm sorguları HG10'a sabitler; okuma/yazma ayrımını ölçebilmek için sysbench BEGIN/COMMIT göndermez. Bu ayar iki mimaride de aynıdır.
- Adil karşılaştırma için baseline.cnf'deki InnoDB ayarları node cnf'leriyle aynı tutulmalıdır.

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
| Git Bash'te yol hataları | Betikler `MSYS_NO_PATHCONV=1` ayarlar; komutları doğrudan yazarken siz de `export MSYS_NO_PATHCONV=1` yapın |
