| mimari | is_yuku | thread | qps | tps | lat_ort_ms | lat_p95_ms | hata_orani_pct | cpu_db_toplam_pct | cpu_proxysql_pct |
|---|---|---|---|---|---|---|---|---|---|
| proxysql | oltp_read_only | 1 | 6,561.58 | 468.68 | 2.13 | 3.13 | 0.0000 | 77.00 | 31.60 |
| proxysql | oltp_read_only | 4 | 12,867.14 | 919.08 | 4.35 | 6.67 | 0.0000 | 300.20 | 146.70 |
| proxysql | oltp_read_only | 8 | 18,713.68 | 1,336.69 | 5.98 | 15.27 | 0.0000 | 433.40 | 192.50 |
| proxysql | oltp_read_only | 16 | 20,764.58 | 1,483.18 | 10.78 | 47.47 | 0.0000 | 441.20 | 191.80 |
| proxysql | oltp_read_write | 1 | 852.57 | 47.36 | 21.11 | 28.16 | 0.0000 | 51.60 | 8.70 |
| proxysql | oltp_read_write | 4 | 1,673.20 | 92.96 | 43.02 | 74.46 | 0.0000 | 115.40 | 18.50 |
| proxysql | oltp_read_write | 8 | 3,226.04 | 179.19 | 44.63 | 68.05 | 0.0010 | 243.90 | 40.10 |
| proxysql | oltp_read_write | 16 | 4,770.99 | 264.88 | 60.38 | 102.97 | 0.0038 | 309.40 | 61.70 |
