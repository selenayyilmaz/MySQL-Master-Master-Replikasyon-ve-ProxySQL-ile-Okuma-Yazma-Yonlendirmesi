"""İzleme paneli: node durumu, replikasyon gecikmesi ve hostgroup dağılımı.

Node'lara monitor hesabıyla doğrudan bağlanılır (bir node kapalıyken de panel çalışsın diye).
Hostgroup istatistikleri ProxySQL'in salt okunur 'stats' hesabıyla, paylaşılan Unix soketinden
okunur; 6032 portu ağa kapalı kalır.
"""
import os
from concurrent.futures import ThreadPoolExecutor

import pymysql
from flask import Blueprint, jsonify, render_template

from . import db
from .auth import login_required

bp = Blueprint("monitor", __name__)

LAG_LIMIT = 2   # sn; proxysql/01_servers_users_rules.sql -> max_replication_lag ile aynı
NODES = (
    {"name": "Node 1", "role": "Yazıcı + ikincil okuyucu", "hostgroup": "10, 20", "host": os.environ.get("NODE1_HOST", "172.28.0.11")},
    {"name": "Node 2", "role": "Okuyucu", "hostgroup": 20, "host": os.environ.get("NODE2_HOST", "172.28.0.12")},
)


def _node_status(node):
    result = dict(node, online=False)
    try:
        connection = db.connect(host=node["host"], port=3306, database=None, connect_timeout=2, read_timeout=3,
                                user=os.environ.get("MONITOR_USER", "monitor"),
                                password=os.environ.get("MONITOR_PASSWORD", ""))
    except pymysql.MySQLError as err:
        return dict(result, error=str(err.args[-1]))
    try:
        with connection.cursor() as cur:
            cur.execute("SELECT @@version AS version, @@read_only AS read_only")
            result.update(cur.fetchone())
            cur.execute("SHOW GLOBAL STATUS LIKE 'Uptime'")
            result["uptime"] = int(cur.fetchone()["Value"])
            cur.execute("SHOW REPLICA STATUS")
            replica = cur.fetchone() or {}
    except pymysql.MySQLError as err:
        return dict(result, error=str(err.args[-1]))
    finally:
        connection.close()
    lag = replica.get("Seconds_Behind_Source")
    running = replica.get("Replica_IO_Running") == replica.get("Replica_SQL_Running") == "Yes"
    result.update(
        online=True, source=replica.get("Source_Host"), lag=lag,
        io=replica.get("Replica_IO_Running", "–"), sql=replica.get("Replica_SQL_Running", "–"),
        replication_ok=running and lag is not None and lag <= LAG_LIMIT,
        replication_error=replica.get("Last_IO_Error") or replica.get("Last_SQL_Error") or "",
    )
    return result


def _proxysql_status():
    try:
        connection = db.connect(unix_socket=os.environ.get("PROXYSQL_STATS_SOCKET", "/run/proxysql/admin.sock"),
                                user="stats", password="stats", database=None)
    except pymysql.MySQLError as err:
        return {"online": False, "error": str(err.args[-1])}
    try:
        with connection.cursor() as cur:
            cur.execute("SELECT hostgroup, srv_host, status, ConnUsed, ConnFree, ConnERR, Queries, Latency_us "
                        "FROM stats_mysql_connection_pool ORDER BY hostgroup")
            servers = cur.fetchall()
            cur.execute("SELECT hostgroup, digest_text, count_star, sum_time FROM stats_mysql_query_digest "
                        # hostgroup -1: ProxySQL sorgu önbelleğinden yanıtlanan (veritabanına gitmeyen) sorgular
                        "WHERE username = 'app_rw' AND hostgroup IN (10, 20, -1) "
                        # Oturum/transaction komutları sorgu dağılımını HG10 lehine çarpıtmasın
                        "AND digest_text NOT LIKE 'SET %' AND digest_text NOT IN ('BEGIN', 'COMMIT', 'ROLLBACK') ORDER BY count_star DESC")
            digests = cur.fetchall()
    except pymysql.MySQLError as err:
        return {"online": False, "error": str(err.args[-1])}
    finally:
        connection.close()
    totals = {"10": 0, "20": 0, "-1": 0}
    for row in digests:
        # ProxySQL istatistik sütunlarını metin olarak döndürür
        row["hostgroup"], row["count_star"] = int(row["hostgroup"]), int(row["count_star"])
        row["avg_ms"] = round(int(row.pop("sum_time")) / row["count_star"] / 1000, 2)
        totals[str(row["hostgroup"])] += row["count_star"]
    return {"online": True, "servers": servers, "totals": totals, "digests": digests[:12]}


def snapshot():
    with ThreadPoolExecutor(max_workers=3) as pool:
        proxysql = pool.submit(_proxysql_status)
        nodes = list(pool.map(_node_status, NODES))
        return {"nodes": nodes, "proxysql": proxysql.result(), "lag_limit": LAG_LIMIT}


@bp.get("/izleme")
@login_required
def page():
    return render_template("monitor.html")


@bp.get("/api/izleme")
@login_required
def data():
    return jsonify(snapshot())
