| mimari | is_yuku | thread | qps | tps | lat_ort_ms | lat_p95_ms | hata_orani_pct | cpu_db_toplam_pct | cpu_proxysql_pct |
|---|---|---|---|---|---|---|---|---|---|
| baseline | oltp_read_only | 1 | 7,325.19 | 523.23 | 1.91 | 3.13 | 0.0000 | 67.10 | - |
| baseline | oltp_read_only | 4 | 13,857.31 | 989.81 | 4.04 | 5.99 | 0.0000 | 193.00 | - |
| baseline | oltp_read_only | 8 | 11,953.17 | 853.80 | 9.37 | 65.65 | 0.0000 | 193.30 | - |
| baseline | oltp_read_only | 16 | 17,620.38 | 1,258.60 | 12.70 | 86.00 | 0.0000 | 193.50 | - |
| proxysql | oltp_read_only | 1 | 5,134.13 | 366.72 | 2.72 | 4.91 | 0.0000 | 76.70 | 33.60 |
| proxysql | oltp_read_only | 4 | 6,698.45 | 478.46 | 8.36 | 37.56 | 0.0000 | 198.10 | 95.80 |
| proxysql | oltp_read_only | 8 | 8,636.29 | 616.88 | 12.97 | 64.47 | 0.0000 | 211.50 | 98.50 |
| proxysql | oltp_read_only | 16 | 7,470.69 | 533.62 | 29.98 | 82.96 | 0.0000 | 212.60 | 96.90 |
| baseline | oltp_read_write | 1 | 1,015.92 | 56.44 | 17.71 | 27.66 | 0.0000 | 29.70 | - |
| baseline | oltp_read_write | 4 | 2,426.82 | 134.81 | 29.66 | 42.61 | 0.0007 | 71.30 | - |
| baseline | oltp_read_write | 8 | 5,171.52 | 287.17 | 27.85 | 40.37 | 0.0029 | 92.80 | - |
| baseline | oltp_read_write | 16 | 8,472.20 | 470.44 | 34.00 | 50.11 | 0.0029 | 172.60 | - |
| proxysql | oltp_read_write | 1 | 642.79 | 35.71 | 28.00 | 38.25 | 0.0000 | 160.60 | 8.30 |
| proxysql | oltp_read_write | 4 | 1,918.96 | 106.61 | 37.51 | 51.94 | 0.0000 | 203.20 | 24.20 |
| proxysql | oltp_read_write | 8 | 3,409.68 | 189.36 | 42.23 | 58.92 | 0.0020 | 189.30 | 38.70 |
| proxysql | oltp_read_write | 16 | 5,136.78 | 285.19 | 56.04 | 68.05 | 0.0039 | 319.60 | 69.50 |
| baseline | oltp_write_only | 1 | 276.71 | 69.18 | 14.45 | 20.74 | 0.0000 | 19.30 | - |
| baseline | oltp_write_only | 4 | 649.69 | 162.41 | 24.62 | 36.89 | 0.0026 | 35.00 | - |
| baseline | oltp_write_only | 8 | 880.15 | 219.98 | 36.35 | 52.89 | 0.0095 | 65.50 | - |
| baseline | oltp_write_only | 16 | 1,404.89 | 351.05 | 45.56 | 68.05 | 0.0166 | 113.20 | - |
| proxysql | oltp_write_only | 1 | 210.97 | 52.74 | 18.96 | 27.17 | 0.0000 | 42.60 | 3.40 |
| proxysql | oltp_write_only | 4 | 466.74 | 116.67 | 34.27 | 51.94 | 0.0036 | 132.80 | 6.90 |
| proxysql | oltp_write_only | 8 | 795.44 | 198.85 | 40.22 | 56.84 | 0.0021 | 173.20 | 10.70 |
| proxysql | oltp_write_only | 16 | 1,438.44 | 359.47 | 44.47 | 62.19 | 0.0127 | 201.70 | 16.00 |

ProxySQL mimarisinin baseline'a göre farkı:

| is_yuku | thread | QPS | ort. gecikme | P95 | CPU (toplam) |
|---|---|---|---|---|---|
| oltp_read_only | 1 | -29.9% | +42.4% | +56.9% | +14.3% |
| oltp_read_only | 4 | -51.7% | +106.9% | +527.0% | +2.6% |
| oltp_read_only | 8 | -27.7% | +38.4% | -1.8% | +9.4% |
| oltp_read_only | 16 | -57.6% | +136.1% | -3.5% | +9.9% |
| oltp_read_write | 1 | -36.7% | +58.1% | +38.3% | +440.7% |
| oltp_read_write | 4 | -20.9% | +26.5% | +21.9% | +185.0% |
| oltp_read_write | 8 | -34.1% | +51.6% | +45.9% | +104.0% |
| oltp_read_write | 16 | -39.4% | +64.8% | +35.8% | +85.2% |
| oltp_write_only | 1 | -23.8% | +31.2% | +31.0% | +120.7% |
| oltp_write_only | 4 | -28.2% | +39.2% | +40.8% | +279.4% |
| oltp_write_only | 8 | -9.6% | +10.6% | +7.5% | +164.4% |
| oltp_write_only | 16 | +2.4% | -2.4% | -8.6% | +78.2% |
