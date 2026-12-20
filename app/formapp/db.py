"""Veritabanı erişimi: tüm uygulama sorguları ProxySQL'e (6033) app_rw ile gider.

- Tek başına SELECT         -> HG20 (Node 2)
- INSERT/UPDATE/DELETE      -> HG10 (Node 1)
- transaction() içindekiler -> HG10 (transaction_persistent=1)
"""
import os
import time
from contextlib import contextmanager

import pymysql
from flask import g, has_request_context, session

# Yazmadan sonra bu süre boyunca okumalar Node 1'den yapılır: kullanıcı az önce
# kaydettiği veriyi, Node 2 henüz yetişmemiş olsa bile görür (gecikme eşiği 2 sn, O-07).
READ_YOUR_WRITES_SECONDS = 3

USER_ERRORS = {
    1062: "Bu e-posta veya kayıt zaten mevcut.",
    1451: "Bu kayda bağlı başka kayıtlar olduğu için silinemez.",
    1452: "Seçilen bağlı kayıt bulunamadı.",
    1406: "Girilen değer izin verilenden uzun.",
    1265: "Girilen değer bu alan için geçerli değil.",
    3819: "Telefon numarası 10-19 karakter olmalı; yalnızca rakam, boşluk ve baştaki + kullanılabilir.",
}
SIGNAL_ERROR = 1644     # saklı yordam/tetikleyicideki SIGNAL SQLSTATE '45000'


def connect(**overrides):
    options = dict(
        host=os.environ.get("DB_HOST", "proxysql"),
        port=int(os.environ.get("DB_PORT", "6033")),
        user=os.environ.get("APP_RW_USER", "app_rw"),
        password=os.environ.get("APP_RW_PASSWORD", ""),
        database=os.environ.get("APP_DB", "formdb"),
        charset="utf8mb4",
        cursorclass=pymysql.cursors.DictCursor,
        autocommit=True,
        connect_timeout=5,
        read_timeout=20,
    )
    options.update(overrides)
    return pymysql.connect(**options)


def get():
    if "db" not in g:
        g.db = connect()
    return g.db


def close(_exc=None):
    connection = g.pop("db", None)
    if connection is not None:
        connection.close()


def is_fresh():
    """Kullanıcı son READ_YOUR_WRITES_SECONDS içinde yazdıysa True: okumalar Node 1'den, önbelleksiz yapılır."""
    return has_request_context() and session.get("fresh_until", 0) > time.time()


def query(sql, args=None):
    """SELECT çalıştırır, satırları dict listesi olarak döndürür."""
    connection = get()
    fresh = is_fresh()
    if fresh:
        connection.begin()
    with connection.cursor() as cur:
        cur.execute(sql, args)
        rows = cur.fetchall()
    if fresh:
        connection.commit()
    return list(rows)


def one(sql, args=None):
    rows = query(sql, args)
    return rows[0] if rows else None


@contextmanager
def transaction():
    """Yazma işlemleri. @app_user_id, denetim tetikleyicilerinin işlemi yapanı bilmesi içindir."""
    connection = get()
    connection.begin()
    try:
        with connection.cursor() as cur:
            cur.execute("SET @app_user_id = %s", (session.get("user_id"),))
            yield cur
        connection.commit()
    except BaseException:
        if connection.open:
            connection.rollback()
        raise
    session["fresh_until"] = time.time() + READ_YOUR_WRITES_SECONDS


def audit(cur, action, user_id=None):
    """Tetikleyicilerin göremeyeceği uygulama olayları (giriş, dışa/içe aktarma)."""
    cur.execute("INSERT INTO AuditLogs (user_id, action_type) VALUES (%s, %s)",
                (user_id or session["user_id"], action))


def has_column(table, column):
    return one("""SELECT 1 AS found FROM information_schema.COLUMNS
                  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = %s AND COLUMN_NAME = %s""",
               (table, column)) is not None


def is_user_error(err):
    return bool(err.args) and (err.args[0] in USER_ERRORS or err.args[0] == SIGNAL_ERROR)


def error_message(err):
    code = err.args[0] if err.args else None
    if code == SIGNAL_ERROR:
        return str(err.args[1])
    return USER_ERRORS.get(code, "Veritabanı şu anda yanıt vermiyor. Node durumlarını "
                                 "İzleme sayfasından kontrol edebilirsiniz.")
