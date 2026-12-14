# Ortam Kararı ve IP/Port Planı (Kişi 2 – Enes Kılıç)

## Karar: Docker Compose

| Seçenek | Artı | Eksi |
|---|---|---|
| 3 VM | Gerçek ağ, ayrı işletim sistemleri | Dizüstünde ~6 GB RAM + 3 OS kurulumu, elle tekrarlanması zor |
| **Docker Compose (seçilen)** | Tek komutla kurulur/silinir, `docker-compose.yml` kod paketine girer (NFR-05), sabit IP'li ayrı ağ, CPU/RAM limitleri ile adil ölçüm | Konteynerler aynı çekirdeği paylaşır (performans sonuçları mutlak değil, göreli yorumlanmalı) |

Gerekçe: Görev planındaki risk maddesi (“Üç VM bir dizüstüne sığmazsa Docker Compose tercih edilir; bu aynı zamanda kod paketini tekrarlanabilir yapar”). Her ekip üyesi aynı ortamı `docker compose up -d` ile kurabilir.

Sürümler (`.env` ile değiştirilebilir, MySQL sürümü O-06'ya göre Kişi 3 tarafından kesinleştirilir):

| Bileşen | İmaj |
|---|---|
| MySQL (node1, node2, baseline) | `mysql:8.4` (LTS) |
| ProxySQL | `proxysql/proxysql:2.7.1` |
| Test istemcisi | `vtys-bench` (Ubuntu 24.04 + sysbench 1.0.20 + mysql-client 8.0) |

## Ağ

Docker bridge ağı **`vtysnet`**, alt ağ **`172.28.0.0/24`**. Konteynerler birbirine hem IP hem de hostname ile erişir.

| Konteyner | Hostname | IP | İç port | Host'tan erişim | Rol | CPU / RAM limiti |
|---|---|---|---|---|---|---|
| vtys-node1 | node1 | 172.28.0.11 | 3306 | 127.0.0.1:3307 | MySQL Node 1, yazıcı (read_only=0), **HG10** | 2 / 2 GB |
| vtys-node2 | node2 | 172.28.0.12 | 3306 | 127.0.0.1:3308 | MySQL Node 2, okuyucu (read_only=1), **HG20** | 2 / 2 GB |
| vtys-proxysql | proxysql | 172.28.0.20 | 6033 / 6032 | 127.0.0.1:6033 (6032 **yok**) | ProxySQL | 1 / 512 MB |
| vtys-baseline | baseline | 172.28.0.30 | 3306 | 127.0.0.1:3309 | Tek node karşılaştırma (yalnız `--profile baseline`) | 2 / 2 GB |
| vtys-bench | bench | 172.28.0.40 | – | – | sysbench / test istemcisi | 2 / 1 GB |
| vtys-app | app | 172.28.0.50 | 5000 | 127.0.0.1:5000 | Web uygulaması (Flask) | – |

## Port politikası

| Port | Nerede açık | Neden |
|---|---|---|
| 3306 | `vtysnet` içinde node1/node2/baseline | Replikasyon (repl), ProxySQL backend ve monitor bağlantıları |
| 6033 | `vtysnet` + host loopback | Uygulama trafiği (app_rw, app_ro) yalnızca bu porttan |
| 6032 | **Sadece ProxySQL konteynerinin 127.0.0.1'i** ve yalnızca `app` ile paylaşılan Unix soketi (`admin-mysql_ifaces=127.0.0.1:6032;/run/proxysql/admin.sock`) | Admin arayüzü ağdan erişilemez; ağ doğrulamasında `proxysql:6032` bağlantısının **reddedildiği** kanıtlanır |

Host'a yayınlanan tüm portlar `127.0.0.1`'e bağlıdır; LAN'dan erişilemez.

## ProxySQL'e verilecek backend bilgileri (Kişi 1'in kural dosyası için)

```
node1  172.28.0.11:3306  -> hostgroup 10 (yazma)
node2  172.28.0.12:3306  -> hostgroup 20 (okuma)
monitor hesabı: .env -> MONITOR_USER / MONITOR_PASSWORD (scripts/proxysql_setup.sh yazar)
```
