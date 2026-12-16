import os
import time
import smtplib
import logging
from email.message import EmailMessage
from datetime import datetime
import pymysql

logging.basicConfig(
    level=logging.INFO,
    format="[%(asctime)s] %(levelname)s: %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)

NODES = [
    {"name": "node1", "host": os.getenv("NODE1_HOST", "node1"), "port": 3306},
    {"name": "node2", "host": os.getenv("NODE2_HOST", "node2"), "port": 3306},
]

MONITOR_USER = os.getenv("MONITOR_USER", "monitor")
MONITOR_PASSWORD = os.getenv("MONITOR_PASSWORD", "Monitor_Pass_2026")
LAG_THRESHOLD = int(os.getenv("ALERT_LAG_THRESHOLD", "2"))
CHECK_INTERVAL = int(os.getenv("ALERT_CHECK_INTERVAL", "5"))
COOLDOWN_SECONDS = int(os.getenv("ALERT_COOLDOWN_SECONDS", "300"))

SMTP_HOST = os.getenv("SMTP_HOST", "")
SMTP_PORT = int(os.getenv("SMTP_PORT", "587"))
SMTP_USER = os.getenv("SMTP_USER", "")
SMTP_PASSWORD = os.getenv("SMTP_PASSWORD", "")
ALERT_TO = os.getenv("ALERT_EMAIL_TO", "")

last_alert_time = {}
active_incidents = set()


def send_email(subject: str, body: str) -> None:
    logging.warning("UYARI TETİKLENDİ -> %s | %s", subject, body.replace("\n", " "))
    if not (SMTP_HOST and SMTP_USER and SMTP_PASSWORD and ALERT_TO):
        logging.info("SMTP ayarları tanımlı değil, uyarı yalnızca konsol loguna yazıldı.")
        return

    msg = EmailMessage()
    msg["Subject"] = subject
    msg["From"] = SMTP_USER
    msg["To"] = ALERT_TO
    msg.set_content(body)

    try:
        with smtplib.SMTP(SMTP_HOST, SMTP_PORT, timeout=10) as server:
            server.starttls()
            server.login(SMTP_USER, SMTP_PASSWORD)
            server.send_message(msg)
        logging.info("Uyarı e-postası gönderildi: %s", ALERT_TO)
    except Exception as exc:
        logging.error("E-posta gönderim hatası: %s", exc)


def check_node(node: dict) -> str | None:
    """Node sağlıklıysa None, sorun varsa hata açıklamasını döndürür."""
    name = node["name"]
    try:
        conn = pymysql.connect(
            host=node["host"],
            port=node["port"],
            user=MONITOR_USER,
            password=MONITOR_PASSWORD,
            connect_timeout=3,
            read_timeout=3,
            cursorclass=pymysql.cursors.DictCursor,
        )
        with conn:
            with conn.cursor() as cur:
                cur.execute("SHOW REPLICA STATUS")
                status = cur.fetchone()

        if not status:
            return f"[{name}] SHOW REPLICA STATUS boş döndü (replikasyon yapılandırılmamış)."

        io_run = status.get("Replica_IO_Running")
        sql_run = status.get("Replica_SQL_Running")
        lag = status.get("Seconds_Behind_Source")
        last_err = status.get("Last_Error") or status.get("Last_IO_Error")

        if io_run != "Yes" or sql_run != "Yes":
            return f"[{name}] Replikasyon thread durdu! IO={io_run}, SQL={sql_run}, Hata={last_err}"
        if lag is None:
            return f"[{name}] Seconds_Behind_Source NULL döndü."
        if int(lag) > LAG_THRESHOLD:
            return f"[{name}] Replikasyon gecikmesi eşiği aştı: {lag} sn (Eşik: {LAG_THRESHOLD} sn)"

    except Exception as exc:
        return f"[{name}] NODE ERİŞİLEMİYOR (Down): {exc}"

    return None


def main() -> None:
    logging.info(
        "VTYS Uyarı Servisi başlatıldı (Eşik: %dsn, Kontrol Aralığı: %dsn)",
        LAG_THRESHOLD,
        CHECK_INTERVAL,
    )
    while True:
        current_issues = {}
        for node in NODES:
            issue = check_node(node)
            if issue:
                # Sabit anahtar: hata metni 'Connecting' -> 'No' olarak değişse bile
                # sorun devam ettiği sürece sahte 'normale döndü' maili gitmez.
                key = f"{node['name']}:health"
                current_issues[key] = issue

        now = time.time()
        for key, message in current_issues.items():
            active_incidents.add(key)
            if now - last_alert_time.get(key, 0) >= COOLDOWN_SECONDS:
                last_alert_time[key] = now
                timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
                send_email(
                    subject=f"[VTYS KRİTİK UYARI] {key.split(':')[0]} Sorunu",
                    body=f"Zaman: {timestamp}\nDetay: {message}\n",
                )

        resolved = active_incidents - set(current_issues.keys())
        for key in resolved:
            active_incidents.remove(key)
            last_alert_time.pop(key, None)
            node_name = key.split(":")[0]
            timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
            send_email(
                subject=f"[VTYS BİLGİ] {node_name} Normale Döndü",
                body=f"Zaman: {timestamp}\n{node_name} sunucusu ve replikasyon durumu normale döndü.\n",
            )

        time.sleep(CHECK_INTERVAL)


if __name__ == "__main__":
    main()
