"""Web uygulamasının uçtan uca testi. vtys-app konteynerinde çalışır: bash tests/run_app_test.sh

Çalışan uygulamaya gerçek HTTP istekleri gönderir, oluşturduğu kayıtları sonunda siler.
Google girişi, Google'ın yanıtı taklit edilerek test edilir (gerçek hesap gerekmez).
"""
import io
import json
import os
import re
import sys
import time
from unittest import mock

import requests
from openpyxl import load_workbook

from formapp import create_app, db
from formapp.auth import oauth

BASE = "http://127.0.0.1:5000"
TAG = f"e2e{int(time.time())}"
http = requests.Session()
failures = 0


def check(name, ok, detail=""):
    global failures
    failures += not ok
    print(f"  {'GEÇTİ' if ok else 'KALDI'}  {name}{'' if ok else f'  -> {detail}'}")


def get(path, **kwargs):
    return http.get(BASE + path, timeout=30, **kwargs)


def post(path, data=None, page="/aktarim", **kwargs):
    token = re.search(r'name="csrf_token" value="([^"]+)"', get(page).text).group(1)
    return http.post(BASE + path, data=[("csrf_token", token), *(data or [])], timeout=30, **kwargs)


def alert(response):
    return " ".join(re.findall(r'role="alert">([^<]*)<', response.text))


def sql(statement, args=None):
    """Sonucu uygulamadan bağımsız doğrulamak için transaction içinde, yani Node 1'den okur."""
    connection = db.connect()
    try:
        connection.begin()
        with connection.cursor() as cur:
            cur.execute(statement, args)
            rows = cur.fetchall()
        connection.commit()
        return rows
    finally:
        connection.close()


print("Giriş")
check("girişsiz istek giriş sayfasına yönlenir", get("/formlar").url.endswith("/login"))
r = post("/login", [("email", os.environ["ADMIN_EMAIL"]), ("password", "yanlis")], page="/login")
check("yanlış şifre reddedilir", "hatalı" in alert(r), alert(r))
check("CSRF belirteci olmayan istek işlenmez",
      http.post(BASE + "/login", data={"email": os.environ["ADMIN_EMAIL"], "password": os.environ["ADMIN_PASSWORD"]},
                timeout=30).url.endswith("/login"))
r = post("/login", [("email", os.environ["ADMIN_EMAIL"]), ("password", os.environ["ADMIN_PASSWORD"])], page="/login")
check("yönetici girişi", r.url == BASE + "/", r.url)
if r.url != BASE + "/":
    sys.exit("Giriş yapılamadı, kalan testler atlandı.")

print("Ekranlar")
for path in ("/", "/kullanicilar", "/kullanicilar?sayfa=2", "/formlar", "/gonderimler", "/gonderimler?sayfa=2&durum=iptal",
             "/raporlar", "/aktarim", "/izleme", "/denetim"):
    check(f"GET {path}", get(path).status_code == 200, get(path).status_code)
check("olmayan kayıt 404", get("/formlar/999999999").status_code == 404)

print("Kullanıcı, form, gönderim")
email = f"{TAG}@example.com"
r = post("/kullanicilar/yeni", [("full_name", "Şule Çağrı Öğüt"), ("email", email)])
check("kullanıcı eklenir ve hemen listede görünür", "Şule Çağrı Öğüt" in r.text)
user_id = sql("SELECT user_id FROM Users WHERE email = %s", (email,))[0]["user_id"]
r = post("/kullanicilar/yeni", [("full_name", "Tekrar"), ("email", email)])
check("aynı e-posta reddedilir (1062)", "zaten mevcut" in alert(r), alert(r))
r = post("/formlar/yeni", [("title", f"{TAG} <b>anket</b>"), ("user_id", user_id), ("status", "yayında")])
form_id = int(r.url.rsplit("/", 1)[-1])
check("form eklenir, başlıktaki HTML çalıştırılmaz", "&lt;b&gt;anket" in r.text and "<b>anket" not in r.text)
r = post(f"/kullanicilar/{user_id}/sil")
check("formu olan kullanıcı silinemez (1451)", "silinemez" in alert(r), alert(r))
r = post(f"/formlar/{form_id}/gonder", [("field_name", "görüş"), ("answer_value", "=1+1"),
                                        ("field_name", "puan"), ("answer_value", "5")])
submission_id = int(r.url.rsplit("/", 1)[-1])
check("gönderim ve 2 cevabı yazılır",
      sql("SELECT COUNT(*) AS n FROM SubmissionAnswers WHERE submission_id = %s", (submission_id,))[0]["n"] == 2)
before = sql("SELECT COUNT(*) AS n FROM Submissions WHERE form_id = %s", (form_id,))[0]["n"]
post(f"/formlar/{form_id}/gonder", [("field_name", "x" * 101), ("answer_value", "uzun alan adı")])
after = sql("SELECT COUNT(*) AS n FROM Submissions WHERE form_id = %s", (form_id,))[0]["n"]
check("cevap yazılamazsa gönderim de geri alınır (ROLLBACK)", before == after, f"{before} -> {after}")
r = post(f"/gonderimler/{submission_id}/durum", [("status", "iptal")])
check("gönderim durumu güncellenir", "güncellendi" in alert(r), alert(r))
post(f"/formlar/{form_id}/duzenle", [("title", f"{TAG} anket"), ("user_id", user_id), ("status", "kapalı")])
r = post(f"/formlar/{form_id}/gonder", [("field_name", "a"), ("answer_value", "b")])
check("kapalı forma gönderim yapılamaz", "yayındaki" in alert(r), alert(r))
r = get("/denetim")
check("form değişikliği denetim kaydında ayrıntısıyla görünür (tetikleyici)", "durum: yayında -&gt; kapalı" in r.text)
r = post(f"/kullanicilar/{user_id}", [("full_name", "Şule Çağrı Öğüt"), ("email", email), ("phone", "abc")])
check("hatalı telefon anlaşılır mesajla reddedilir (3819)", "Telefon numarası" in alert(r), alert(r))
post("/kullanicilar/yeni", [("full_name", "Devir Testi"), ("email", f"{TAG}d@example.com")])
other_id = sql("SELECT user_id FROM Users WHERE email = %s", (f"{TAG}d@example.com",))[0]["user_id"]
r = post(f"/kullanicilar/{user_id}/devret", [("to_user_id", other_id)])
check("kullanıcının formları devredilir (yordam)",
      "1 form devredildi" in alert(r)
      and sql("SELECT user_id FROM Forms WHERE form_id = %s", (form_id,))[0]["user_id"] == other_id, alert(r))
post(f"/kullanicilar/{other_id}/devret", [("to_user_id", user_id)])
r = post(f"/kullanicilar/{other_id}/devret", [("to_user_id", user_id)])
check("devredilecek form yoksa yordamın mesajı gösterilir (SIGNAL)", "devredilecek formu yok" in alert(r), alert(r))
check("formları devredilen kullanıcı silinebilir", "silindi" in alert(post(f"/kullanicilar/{other_id}/sil")))

print("Raporlar")
r = get("/raporlar")
check("üç karmaşık sorgu da sonuç döndürür", r.text.count("<thead>") == 3 and "Bu rapor için kayıt yok" not in r.text)
time.sleep(3.5)   # yazmadan sonraki 3 sn (read-your-writes) geçsin: raporlar önbellek işaretiyle gider
first, second = get("/raporlar"), get("/raporlar")
check("önbellekten gelen rapor aynı sonucu verir", first.text.count("<thead>") == 3 and first.text == second.text)

print("Dışa / içe aktarma")
exports = {}
for fmt in ("json", "xlsx", "xml"):
    for entity in ("kullanicilar", "formlar", "gonderimler"):
        exports[entity, fmt] = get(f"/aktarim/{entity}.{fmt}").content
check("JSON Türkçe karakterleri korur", "Şule Çağrı Öğüt" in exports["kullanicilar", "json"].decode())
cells = [c for row in load_workbook(io.BytesIO(exports["gonderimler", "xlsx"])).active.iter_rows() for c in row]
check("XLSX'te '=' ile başlayan cevap formül olmaz", any(c.value == "=1+1" and c.data_type == "s" for c in cells))
for fmt in ("json", "xlsx", "xml"):
    post(f"/formlar/{form_id}/sil")
    post(f"/kullanicilar/{user_id}/sil")
    gone = not sql("SELECT 1 FROM Users WHERE email = %s", (email,))
    messages = [alert(post(f"/aktarim/{entity}", files={"file": (f"{entity}.{fmt}", exports[entity, fmt])}))
                for entity in ("kullanicilar", "formlar", "gonderimler")]
    rows = sql("""SELECT u.user_id, u.full_name, a.answer_value FROM Users u JOIN Forms f ON f.user_id = u.user_id
                  JOIN Submissions s ON s.form_id = f.form_id JOIN SubmissionAnswers a ON a.submission_id = s.submission_id
                  WHERE u.email = %s ORDER BY a.answer_id""", (email,))
    check(f"{fmt.upper()}: silinen kullanıcı, form ve cevaplar dosyadan geri yüklenir",
          gone and [x["answer_value"] for x in rows] == ["=1+1", "5"] and rows[0]["full_name"] == "Şule Çağrı Öğüt", messages)
    user_id = rows[0]["user_id"] if rows else user_id
r = post("/aktarim/kullanicilar", files={"file": ("k.json", exports["kullanicilar", "json"])})
check("aynı dosya ikinci kez kayıt çoğaltmaz", " 0 kayıt eklendi" in alert(r), alert(r))
bad = json.dumps([{"full_name": "Geçerli", "email": f"{TAG}b@example.com"}, {"full_name": "Eksik"}]).encode()
r = post("/aktarim/kullanicilar", files={"file": ("k.json", bad)})
check("hatalı satır varsa hiçbir kayıt yazılmaz",
      "2. kayıt" in alert(r) and not sql("SELECT 1 FROM Users WHERE email = %s", (f"{TAG}b@example.com",)), alert(r))
for fmt in ("json", "xlsx", "xml"):
    r = post("/aktarim/formlar", files={"file": (f"bozuk.{fmt}", b"bozuk")})
    check(f"bozuk {fmt.upper()} dosyası anlaşılır hata verir", r.status_code == 200 and "geçerli bir" in alert(r), alert(r))
bomb = b'<!DOCTYPE a [<!ENTITY x "y">]><a><kayit><title>&x;</title></kayit></a>'
check("ENTITY içeren XML reddedilir", "geçerli bir" in alert(post("/aktarim/formlar", files={"file": ("e.xml", bomb)})))

print("İzleme")
data = get("/api/izleme").json()
for node in data["nodes"]:
    check(f"{node['name']} çalışıyor, replikasyon sağlıklı, gecikme <= 2 sn", node["online"] and node.get("replication_ok"), node)
check("Node 1 yazılabilir, Node 2 read_only", [n.get("read_only") for n in data["nodes"]] == [0, 1])
px = data["proxysql"]
check("ProxySQL istatistikleri okunur, iki arka uç ONLINE",
      px["online"] and {s["status"] for s in px["servers"]} == {"ONLINE"}, px)
check("hostgroup dağılımı: HG10 ve HG20 sorguları var", px["online"] and px["totals"]["10"] > 0 and px["totals"]["20"] > 0, px)
check("rapor sorguları ProxySQL önbelleğinden yanıtlandı (hostgroup -1)", px["online"] and px["totals"]["-1"] > 0, px)
writes = [d for d in px.get("digests", []) if d["digest_text"].startswith(("INSERT", "UPDATE", "DELETE"))]
check("yazma sorguları yalnızca HG10'da", all(d["hostgroup"] == 10 for d in writes), writes)

print("Google ile giriş (Google yanıtı taklit)")
app = create_app()
app.config.update(GOOGLE_CLIENT_ID="test", GOOGLE_CLIENT_SECRET="test")


def google_login(address, verified=True):
    client = app.test_client()
    info = {"userinfo": {"email": address, "email_verified": verified, "sub": TAG}}
    with mock.patch.object(oauth.google, "authorize_access_token", return_value=info):
        location = client.get("/auth/google/callback").location
    return location


check("kayıtlı e-posta girer", google_login(email) == "/")
linked = sql("SELECT auth_provider, provider_user_id FROM Users WHERE user_id = %s", (user_id,))[0]
check("Google kimliği kullanıcıya bağlanır", linked == {"auth_provider": "google", "provider_user_id": TAG}, linked)
check("kayıtlı olmayan Google hesabı giremez", google_login(f"{TAG}yok@example.com") == "/login")
check("doğrulanmamış e-posta giremez", google_login(email, verified=False) == "/login")
check("sahte callback (state yok) reddedilir", app.test_client().get("/auth/google/callback?code=x&state=y").location == "/login")

print("Temizlik")
connection = db.connect()
with connection.cursor() as cur:
    cur.execute("DELETE FROM Forms WHERE user_id = %s", (user_id,))
    cur.execute("DELETE FROM AuditLogs WHERE user_id = %s", (user_id,))
    cur.execute("DELETE FROM Users WHERE user_id = %s", (user_id,))
connection.close()
check("test kayıtları silindi", not sql("SELECT 1 FROM Users WHERE email LIKE %s", (f"{TAG}%",)))
post("/logout")
check("çıkıştan sonra sayfalar kapanır", get("/").url.endswith("/login"))

print(f"\nSONUÇ: {'TÜM KONTROLLER GEÇTİ' if not failures else f'{failures} KONTROL KALDI'}")
sys.exit(bool(failures))
