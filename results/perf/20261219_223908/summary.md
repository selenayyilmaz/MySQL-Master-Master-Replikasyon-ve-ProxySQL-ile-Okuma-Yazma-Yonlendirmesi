| mimari | is_yuku | thread | qps | tps | lat_ort_ms | lat_p95_ms | hata_orani_pct | cpu_db_toplam_pct | cpu_proxysql_pct |
|---|---|---|---|---|---|---|---|---|---|
| baseline | oltp_read_only | 1 | 10,480.23 | 748.59 | 1.33 | 2.07 | 0.0000 | 69.60 | - |
| baseline | oltp_read_only | 4 | 20,914.45 | 1,493.89 | 2.68 | 3.07 | 0.0000 | 198.30 | - |
| baseline | oltp_read_only | 8 | 15,445.02 | 1,103.22 | 7.25 | 64.47 | 0.0000 | 191.30 | - |
| baseline | oltp_read_only | 16 | 21,998.44 | 1,571.32 | 10.18 | 84.47 | 0.0000 | 191.80 | - |
| proxysql | oltp_read_only | 1 | 6,251.84 | 446.56 | 2.24 | 3.19 | 0.0000 | 78.20 | 32.60 |
| proxysql | oltp_read_only | 4 | 15,267.82 | 1,090.56 | 3.67 | 5.09 | 0.0000 | 292.30 | 140.60 |
| proxysql | oltp_read_only | 8 | 20,221.54 | 1,444.40 | 5.54 | 8.74 | 0.0000 | 440.20 | 196.50 |
| proxysql | oltp_read_only | 16 | 21,616.39 | 1,544.03 | 10.36 | 47.47 | 0.0000 | 452.10 | 194.40 |
| baseline | oltp_read_write | 1 | 1,375.87 | 76.44 | 13.08 | 17.63 | 0.0000 | 25.00 | - |
| baseline | oltp_read_write | 4 | 3,354.10 | 186.28 | 21.47 | 27.66 | 0.0020 | 55.30 | - |
| baseline | oltp_read_write | 8 | 5,705.68 | 316.86 | 25.24 | 33.72 | 0.0023 | 92.20 | - |
| baseline | oltp_read_write | 16 | 9,776.60 | 542.85 | 29.47 | 40.37 | 0.0032 | 174.20 | - |
| proxysql | oltp_read_write | 1 | 647.45 | 35.97 | 27.80 | 36.24 | 0.0000 | 170.90 | 9.10 |
| proxysql | oltp_read_write | 4 | 1,986.44 | 110.36 | 36.24 | 47.47 | 0.0000 | 215.00 | 26.60 |
| proxysql | oltp_read_write | 8 | 3,585.15 | 199.11 | 40.17 | 53.85 | 0.0019 | 212.20 | 42.50 |
| proxysql | oltp_read_write | 16 | 5,951.41 | 330.43 | 48.40 | 64.47 | 0.0036 | 325.10 | 71.20 |
| baseline | oltp_write_only | 1 | 364.92 | 91.23 | 10.96 | 13.70 | 0.0000 | 17.80 | - |
| baseline | oltp_write_only | 4 | 817.55 | 204.37 | 19.57 | 25.28 | 0.0020 | 30.00 | - |
| baseline | oltp_write_only | 8 | 1,421.13 | 355.22 | 22.52 | 28.67 | 0.0059 | 51.60 | - |
| baseline | oltp_write_only | 16 | 2,489.62 | 622.12 | 25.71 | 34.33 | 0.0154 | 85.30 | - |
| proxysql | oltp_write_only | 1 | 227.99 | 57.00 | 17.54 | 22.69 | 0.0000 | 46.60 | 3.90 |
| proxysql | oltp_write_only | 4 | 517.47 | 129.37 | 30.91 | 41.85 | 0.0000 | 147.70 | 8.50 |
| proxysql | oltp_write_only | 8 | 844.99 | 211.21 | 37.86 | 51.94 | 0.0059 | 190.50 | 12.30 |
| proxysql | oltp_write_only | 16 | 1,556.10 | 388.84 | 41.13 | 56.84 | 0.0161 | 218.60 | 18.90 |

ProxySQL mimarisinin baseline'a göre farkı:

| is_yuku | thread | QPS | ort. gecikme | P95 | CPU (toplam) |
|---|---|---|---|---|---|
| oltp_read_only | 1 | -40.3% | +68.4% | +54.1% | +12.4% |
| oltp_read_only | 4 | -27.0% | +36.9% | +65.8% | +47.4% |
| oltp_read_only | 8 | +30.9% | -23.6% | -86.4% | +130.1% |
| oltp_read_only | 16 | -1.7% | +1.8% | -43.8% | +135.7% |
| oltp_read_write | 1 | -52.9% | +112.5% | +105.6% | +583.6% |
| oltp_read_write | 4 | -40.8% | +68.8% | +71.6% | +288.8% |
| oltp_read_write | 8 | -37.2% | +59.2% | +59.7% | +130.2% |
| oltp_read_write | 16 | -39.1% | +64.2% | +59.7% | +86.6% |
| oltp_write_only | 1 | -37.5% | +60.0% | +65.6% | +161.8% |
| oltp_write_only | 4 | -36.7% | +57.9% | +65.5% | +392.3% |
| oltp_write_only | 8 | -40.5% | +68.1% | +81.2% | +269.2% |
| oltp_write_only | 16 | -37.5% | +60.0% | +65.6% | +156.3% |
