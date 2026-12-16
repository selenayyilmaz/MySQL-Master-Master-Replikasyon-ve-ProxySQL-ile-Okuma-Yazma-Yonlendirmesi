# VTYS Otomatik Uyarı Servisi (Alert Service)

Web uygulamasından bağımsız olarak çalışan bu servis, `node1` ve `node2` sunucularını düzenli aralıklarla (`ALERT_CHECK_INTERVAL`, varsayılan 5 sn) `monitor` kullanıcısı ile sorgular.

## Tetiklenen Durumlar
1. **Node Erişilemezliği (Down):** MySQL sunucusuna bağlantı kurulamazsa veya zaman aşımına uğrarsa.
2. **Replikasyon Durması:** `SHOW REPLICA STATUS` çıktısında `Replica_IO_Running` veya `Replica_SQL_Running` değeri `Yes` dışında bir değer alırsa.
3. **Yüksek Replikasyon Gecikmesi:** `Seconds_Behind_Source` değeri eşik süreyi (`ALERT_LAG_THRESHOLD`, varsayılan 2 sn) aşarsa.

## Kurulum ve Çalıştırma
```bash
docker compose -f docker-compose.yml -f docker-compose.alert.yml up -d --build alert
docker logs -f vtys-alert
```
