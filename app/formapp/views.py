"""Uygulama ekranları: özet, kullanıcılar, formlar, gönderimler, raporlar, denetim kayıtları."""
import json

from flask import Blueprint, abort, flash, redirect, render_template, request, url_for

from . import db
from .auth import login_required
from .reports import REPORTS, cached

bp = Blueprint("views", __name__)

PAGE_SIZE = 15
FORM_STATUSES = ("taslak", "yayında", "kapalı")
SUBMISSION_STATUSES = ("beklemede", "tamamlandı", "iptal")

# Veritabanı bir yazmayı reddederse dönülecek sayfa (bkz. __init__.database_error)
FORM_PAGES = {"views.user_edit", "views.user_new", "views.form_edit", "views.form_new", "views.submission_new"}
LIST_PAGE = {"views.user_delete": "views.users", "views.user_transfer": "views.users", "views.form_delete": "views.forms",
             "views.submission_status": "views.submissions", "views.submission_delete": "views.submissions",
             "transfer.import_file": "transfer.page"}


def paginate(select, from_where, args, order):
    """Toplam sayı + istenen sayfa. SQL parçaları sabittir, kullanıcı girdisi yalnızca args'tadır."""
    total = db.one(f"SELECT COUNT(*) AS n {from_where}", args)["n"]
    pages = max(1, -(-total // PAGE_SIZE))
    page = min(max(request.args.get("sayfa", 1, type=int), 1), pages)
    rows = db.query(f"SELECT {select} {from_where} ORDER BY {order} LIMIT %s OFFSET %s",
                    (*args, PAGE_SIZE, (page - 1) * PAGE_SIZE))
    return {"rows": rows, "total": total, "page": page, "pages": pages}


def like(text):
    escaped = text.replace("\\", "\\\\").replace("%", r"\%").replace("_", r"\_")
    return f"%{escaped}%"


def find_or_404(sql, key):
    return db.one(sql, (key,)) or abort(404)


@bp.get("/")
@login_required
def dashboard():
    counts = db.one("""SELECT (SELECT COUNT(*) FROM Users) AS users, (SELECT COUNT(*) FROM Forms) AS forms,
                              (SELECT COUNT(*) FROM Forms WHERE status = 'yayında') AS live_forms,
                              (SELECT COUNT(*) FROM Submissions) AS submissions""")
    statuses = {row["status"]: row["n"] for row in
                db.query("SELECT status, COUNT(*) AS n FROM Submissions GROUP BY status")}
    recent = db.query("""SELECT s.submission_id, s.status, s.submitted_at, f.title
                         FROM Submissions s JOIN Forms f ON f.form_id = s.form_id
                         ORDER BY s.submitted_at DESC, s.submission_id DESC LIMIT 8""")
    top_forms = db.query("""SELECT f.form_id, f.title, COUNT(s.submission_id) AS n
                            FROM Forms f LEFT JOIN Submissions s ON s.form_id = f.form_id
                            GROUP BY f.form_id, f.title ORDER BY n DESC, f.title LIMIT 6""")
    return render_template("dashboard.html", counts=counts, statuses=statuses, recent=recent,
                           top_forms=top_forms, submission_statuses=SUBMISSION_STATUSES)


# --- Kullanıcılar ---------------------------------------------------------------------------

@bp.get("/kullanicilar")
@login_required
def users():
    q = request.args.get("q", "").strip()
    where, args = ("WHERE u.full_name LIKE %s OR u.email LIKE %s", (like(q), like(q))) if q else ("", ())
    result = paginate("u.*, (SELECT COUNT(*) FROM Forms f WHERE f.user_id = u.user_id) AS form_count",
                      f"FROM Users u {where}", args, "u.user_id DESC")
    return render_template("users.html", result=result, q=q, has_phone=db.has_column("Users", "phone"))


def _save_user(user_id=None):
    values = {"full_name": request.form.get("full_name", "").strip(),
              "email": request.form.get("email", "").strip().lower()}
    if not values["full_name"] or "@" not in values["email"]:
        flash("Ad soyad ve geçerli bir e-posta girin.", "danger")
        return None
    if db.has_column("Users", "phone"):     # sütunu Kişi 2'nin şema güncellemesi ekler
        values["phone"] = request.form.get("phone", "").strip() or None
    columns = list(values)
    with db.transaction() as cur:
        if user_id is None:
            cur.execute(f"INSERT INTO Users ({', '.join(columns)}) VALUES ({', '.join(['%s'] * len(columns))})",
                        list(values.values()))
        else:
            cur.execute(f"UPDATE Users SET {', '.join(c + ' = %s' for c in columns)} WHERE user_id = %s",
                        [*values.values(), user_id])
    flash("Kullanıcı kaydedildi.", "success")
    return redirect(url_for("views.users"))


@bp.route("/kullanicilar/yeni", methods=["GET", "POST"])
@login_required
def user_new():
    saved = _save_user() if request.method == "POST" else None
    return saved or render_template("user_form.html", user=request.form, is_new=True,
                                    has_phone=db.has_column("Users", "phone"))


@bp.route("/kullanicilar/<int:user_id>", methods=["GET", "POST"])
@login_required
def user_edit(user_id):
    user = find_or_404("SELECT * FROM Users WHERE user_id = %s", user_id)
    saved = _save_user(user_id) if request.method == "POST" else None
    if saved:
        return saved
    form_count = db.one("SELECT COUNT(*) AS n FROM Forms WHERE user_id = %s", (user_id,))["n"]
    others = db.query("SELECT user_id, full_name, email FROM Users WHERE user_id <> %s ORDER BY full_name",
                      (user_id,)) if form_count else []
    return render_template("user_form.html", user=user, is_new=False, has_phone="phone" in user,
                           form_count=form_count, others=others)


@bp.post("/kullanicilar/<int:user_id>/devret")
@login_required
def user_transfer(user_id):
    """Kullanıcının bütün formlarını sp_transfer_forms ile başka kullanıcıya devreder."""
    target = request.form.get("to_user_id", type=int) or abort(400)
    with db.transaction() as cur:
        cur.execute("CALL sp_transfer_forms(%s, %s)", (user_id, target))
        count = cur.fetchone()["transferred"]
    flash(f"{count} form devredildi.", "success")
    return redirect(url_for("views.users"))


@bp.post("/kullanicilar/<int:user_id>/sil")
@login_required
def user_delete(user_id):
    with db.transaction() as cur:
        cur.execute("DELETE FROM Users WHERE user_id = %s", (user_id,))
    flash("Kullanıcı silindi.", "success")
    return redirect(url_for("views.users"))


# --- Formlar --------------------------------------------------------------------------------

@bp.get("/formlar")
@login_required
def forms():
    q, status = request.args.get("q", "").strip(), request.args.get("durum", "")
    conditions, args = ["1 = 1"], []
    if q:
        conditions.append("(f.title LIKE %s OR u.full_name LIKE %s)")
        args += [like(q), like(q)]
    if status in FORM_STATUSES:
        conditions.append("f.status = %s")
        args.append(status)
    result = paginate("f.*, u.full_name, (SELECT COUNT(*) FROM Submissions s WHERE s.form_id = f.form_id) AS n",
                      f"FROM Forms f JOIN Users u ON u.user_id = f.user_id WHERE {' AND '.join(conditions)}",
                      args, "f.form_id DESC")
    return render_template("forms.html", result=result, q=q, status=status, statuses=FORM_STATUSES)


def _save_form(form_id=None):
    title, status = request.form.get("title", "").strip(), request.form.get("status")
    owner = request.form.get("user_id", type=int)
    if not title or status not in FORM_STATUSES or not owner:
        flash("Başlık, sahip ve durum alanlarını doldurun.", "danger")
        return None
    with db.transaction() as cur:
        if form_id is None:
            cur.execute("INSERT INTO Forms (title, user_id, status) VALUES (%s, %s, %s)", (title, owner, status))
            form_id = cur.lastrowid
        else:
            cur.execute("UPDATE Forms SET title = %s, user_id = %s, status = %s WHERE form_id = %s",
                        (title, owner, status, form_id))
    flash("Form kaydedildi.", "success")
    return redirect(url_for("views.form_detail", form_id=form_id))


def _form_page(form, is_new):
    owners = db.query("SELECT user_id, full_name, email FROM Users ORDER BY full_name")
    return render_template("form_form.html", form=form, is_new=is_new, owners=owners, statuses=FORM_STATUSES)


@bp.route("/formlar/yeni", methods=["GET", "POST"])
@login_required
def form_new():
    saved = _save_form() if request.method == "POST" else None
    return saved or _form_page(request.form, True)


@bp.route("/formlar/<int:form_id>/duzenle", methods=["GET", "POST"])
@login_required
def form_edit(form_id):
    form = find_or_404("SELECT * FROM Forms WHERE form_id = %s", form_id)
    saved = _save_form(form_id) if request.method == "POST" else None
    return saved or _form_page(form, False)


@bp.get("/formlar/<int:form_id>")
@login_required
def form_detail(form_id):
    form = find_or_404("""SELECT f.*, u.full_name, u.email FROM Forms f JOIN Users u ON u.user_id = f.user_id
                          WHERE f.form_id = %s""", form_id)
    result = paginate("s.*, (SELECT COUNT(*) FROM SubmissionAnswers a WHERE a.submission_id = s.submission_id) AS n",
                      "FROM Submissions s WHERE s.form_id = %s", (form_id,), "s.submission_id DESC")
    return render_template("form_detail.html", form=form, result=result)


@bp.post("/formlar/<int:form_id>/sil")
@login_required
def form_delete(form_id):
    with db.transaction() as cur:
        cur.execute("DELETE FROM Forms WHERE form_id = %s", (form_id,))
    flash("Form, gönderimleriyle birlikte silindi.", "success")
    return redirect(url_for("views.forms"))


# --- Gönderimler ----------------------------------------------------------------------------

def create_submission(form_id, answers):
    """Gönderimi ve cevaplarını sp_submit_form ile tek transaction'da yazar (sql/05_procedures.sql).

    Kurallara uymayan istekte yordam SIGNAL verir, mesajı kullanıcıya __init__.database_error gösterir.
    """
    payload = json.dumps([{"field": name, "value": value} for name, value in answers], ensure_ascii=False)
    with db.transaction() as cur:
        cur.execute("CALL sp_submit_form(%s, %s)", (form_id, payload))
        return cur.fetchone()["submission_id"]


@bp.get("/gonderimler")
@login_required
def submissions():
    status = request.args.get("durum", "")
    where, args = ("WHERE s.status = %s", (status,)) if status in SUBMISSION_STATUSES else ("", ())
    result = paginate("s.*, f.title, (SELECT COUNT(*) FROM SubmissionAnswers a "
                      "WHERE a.submission_id = s.submission_id) AS n",
                      f"FROM Submissions s JOIN Forms f ON f.form_id = s.form_id {where}", args, "s.submission_id DESC")
    return render_template("submissions.html", result=result, status=status, statuses=SUBMISSION_STATUSES)


@bp.route("/formlar/<int:form_id>/gonder", methods=["GET", "POST"])
@login_required
def submission_new(form_id):
    form = find_or_404("SELECT * FROM Forms WHERE form_id = %s", form_id)
    if request.method == "POST":
        pairs = zip(request.form.getlist("field_name"), request.form.getlist("answer_value"))
        answers = [(name.strip(), value.strip()) for name, value in pairs if name.strip() and value.strip()]
        if not answers:
            flash("En az bir alanı doldurun.", "danger")
        else:
            submission_id = create_submission(form_id, answers)
            flash("Gönderim kaydedildi.", "success")
            return redirect(url_for("views.submission_detail", submission_id=submission_id))
    # Şemada soru tablosu yok; alan adları formun önceki cevaplarından önerilir
    fields = [row["field_name"] for row in db.query(
        """SELECT a.field_name, MIN(a.answer_id) AS first_id FROM SubmissionAnswers a
           JOIN Submissions s ON s.submission_id = a.submission_id
           WHERE s.form_id = %s GROUP BY a.field_name ORDER BY first_id LIMIT 20""", (form_id,))]
    return render_template("submission_form.html", form=form, fields=fields or [""])


@bp.get("/gonderimler/<int:submission_id>")
@login_required
def submission_detail(submission_id):
    submission = find_or_404("""SELECT s.*, f.title FROM Submissions s JOIN Forms f ON f.form_id = s.form_id
                                WHERE s.submission_id = %s""", submission_id)
    answers = db.query("SELECT * FROM SubmissionAnswers WHERE submission_id = %s ORDER BY answer_id", (submission_id,))
    return render_template("submission_detail.html", submission=submission, answers=answers,
                           statuses=SUBMISSION_STATUSES)


@bp.post("/gonderimler/<int:submission_id>/durum")
@login_required
def submission_status(submission_id):
    status = request.form.get("status")
    if status not in SUBMISSION_STATUSES:
        abort(400)
    with db.transaction() as cur:
        cur.execute("UPDATE Submissions SET status = %s WHERE submission_id = %s", (status, submission_id))
    flash("Gönderim durumu güncellendi.", "success")
    return redirect(url_for("views.submission_detail", submission_id=submission_id))


@bp.post("/gonderimler/<int:submission_id>/sil")
@login_required
def submission_delete(submission_id):
    with db.transaction() as cur:
        cur.execute("DELETE FROM Submissions WHERE submission_id = %s", (submission_id,))
    flash("Gönderim silindi.", "success")
    return redirect(url_for("views.submissions"))


# --- Raporlar ve denetim --------------------------------------------------------------------

@bp.get("/raporlar")
@login_required
def reports():
    # Yazmadan sonraki 3 sn dışında raporlar ProxySQL sorgu önbelleğinden (10 sn) gelebilir
    use_cache = not db.is_fresh()
    return render_template("reports.html", reports=[
        dict(r, rows=db.query(cached(r["sql"]) if use_cache else r["sql"])) for r in REPORTS])


@bp.get("/denetim")
@login_required
def audit():
    result = paginate("l.*, u.full_name, u.email", "FROM AuditLogs l JOIN Users u ON u.user_id = l.user_id", (),
                      "l.log_id DESC")
    return render_template("audit.html", result=result)
