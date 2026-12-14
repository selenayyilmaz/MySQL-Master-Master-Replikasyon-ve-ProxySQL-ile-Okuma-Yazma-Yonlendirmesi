"""Dışa / içe aktarma: kullanıcılar, formlar ve gönderimler için JSON, XLSX, XML.

Üç biçim de aynı düz tabloyu taşır. İçe aktarma tek transaction'dır: bir satır hatalıysa
hiçbir satır yazılmaz. Zaten var olan kayıtlar (aynı e-posta / aynı ID) atlanır.
"""
import io
import json
import re
import zipfile
from datetime import datetime
from xml.etree import ElementTree

from defusedxml import DefusedXmlException
from defusedxml.ElementTree import fromstring as parse_xml
from flask import Blueprint, abort, flash, redirect, render_template, request, send_file, url_for
from openpyxl import Workbook, load_workbook
from openpyxl.styles import Font
from openpyxl.utils.exceptions import InvalidFileException

from . import db
from .auth import login_required
from .views import FORM_STATUSES, SUBMISSION_STATUSES

bp = Blueprint("transfer", __name__)

ENTITIES = {
    "kullanicilar": {"label": "Kullanıcılar", "icon": "people",
                     "columns": ["full_name", "email", "phone", "created_at"], "required": ["full_name", "email"]},
    "formlar": {"label": "Formlar", "icon": "ui-checks-grid",
                "columns": ["form_id", "title", "status", "owner_email", "created_at"],
                "required": ["title", "status", "owner_email"]},
    "gonderimler": {"label": "Gönderimler", "icon": "inbox",
                    "columns": ["submission_id", "form_id", "form_title", "status", "submitted_at",
                                "field_name", "answer_value"],
                    "required": ["submission_id", "form_id", "status"]},
}
MIME = {"json": "application/json",
        "xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        "xml": "application/xml"}
# XML 1.0 ve XLSX'in kabul etmediği kontrol karakterleri
CONTROL_CHARS = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\ufffe\uffff]")


class RowError(ValueError):
    """Kullanıcıya gösterilecek içe aktarma hatası."""


# --- Dışa aktarma ---------------------------------------------------------------------------

def _fetch(entity):
    if entity == "kullanicilar":
        phone = "phone" if db.has_column("Users", "phone") else "NULL AS phone"
        return db.query(f"SELECT full_name, email, {phone}, created_at FROM Users ORDER BY user_id")
    if entity == "formlar":
        return db.query("""SELECT f.form_id, f.title, f.status, u.email AS owner_email, f.created_at
                           FROM Forms f JOIN Users u ON u.user_id = f.user_id ORDER BY f.form_id""")
    return db.query("""SELECT s.submission_id, s.form_id, f.title AS form_title, s.status, s.submitted_at,
                              a.field_name, a.answer_value
                       FROM Submissions s JOIN Forms f ON f.form_id = s.form_id
                       LEFT JOIN SubmissionAnswers a ON a.submission_id = s.submission_id
                       ORDER BY s.submission_id, a.answer_id""")


def _text(value):
    if isinstance(value, datetime):
        return value.isoformat(sep=" ")
    return CONTROL_CHARS.sub("", value) if isinstance(value, str) else value


def dump(entity, rows, fmt):
    columns = ENTITIES[entity]["columns"]
    rows = [{c: _text(row[c]) for c in columns} for row in rows]
    if fmt == "json":
        return json.dumps(rows, ensure_ascii=False, indent=2).encode("utf-8")
    if fmt == "xml":
        root = ElementTree.Element(entity)
        for row in rows:
            item = ElementTree.SubElement(root, "kayit")
            for column in columns:
                if row[column] is not None:
                    ElementTree.SubElement(item, column).text = str(row[column])
        ElementTree.indent(root)
        return ElementTree.tostring(root, encoding="utf-8", xml_declaration=True)
    book = Workbook()
    sheet = book.active
    sheet.title = ENTITIES[entity]["label"]
    sheet.append(columns)
    for cell in sheet[1]:
        cell.font = Font(bold=True)
        sheet.column_dimensions[cell.column_letter].width = 24
    sheet.freeze_panes = "A2"
    for r, row in enumerate(rows, start=2):
        for c, column in enumerate(columns, start=1):
            cell = sheet.cell(row=r, column=c, value=row[column])
            if isinstance(row[column], str):
                cell.data_type = "s"    # '=' ile başlayan metin Excel'de formül olarak çalışmasın
    buffer = io.BytesIO()
    book.save(buffer)
    return buffer.getvalue()


# --- İçe aktarma ----------------------------------------------------------------------------

def parse(content, fmt):
    """Dosyayı [{sütun: metin}] listesine çevirir."""
    try:
        if fmt == "json":
            rows = json.loads(content.decode("utf-8-sig"))
            if not isinstance(rows, list) or not all(isinstance(row, dict) for row in rows):
                raise RowError("JSON dosyası kayıt listesi içermeli.")
        elif fmt == "xml":
            rows = [{child.tag: child.text for child in item} for item in parse_xml(content)]
        else:
            lines = load_workbook(io.BytesIO(content), read_only=True, data_only=True).active.iter_rows(values_only=True)
            header = next(lines, ())
            rows = [dict(zip(header, line)) for line in lines if any(v is not None for v in line)]
    except (UnicodeDecodeError, json.JSONDecodeError, ElementTree.ParseError, DefusedXmlException,
            zipfile.BadZipFile, InvalidFileException, KeyError) as err:
        raise RowError(f"Dosya geçerli bir {fmt.upper()} dosyası değil.") from err
    if not rows:
        raise RowError("Dosyada kayıt bulunamadı.")
    return [{key: "" if value is None else str(value).strip() for key, value in row.items()} for row in rows]


def _number(row, column):
    if not row.get(column):
        return None
    if not row[column].isdecimal():
        raise RowError(f"{column} sayı olmalı: {row[column]}")
    return int(row[column])


def _date(row, column):
    try:
        return datetime.fromisoformat(row[column]) if row.get(column) else datetime.now().replace(microsecond=0)
    except ValueError as err:
        raise RowError(f"{column} tarihi okunamadı: {row[column]}") from err


def _choice(row, allowed):
    if row["status"] not in allowed:
        raise RowError(f"geçersiz durum: {row['status']}")
    return row["status"]


def _import_user(cur, row, context):
    cur.execute("SELECT 1 FROM Users WHERE email = %s", (row["email"],))
    if cur.fetchone():
        return False
    if "@" not in row["email"]:
        raise RowError(f"geçersiz e-posta: {row['email']}")
    values = {"full_name": row["full_name"], "email": row["email"], "created_at": _date(row, "created_at")}
    if context["has_phone"]:
        values["phone"] = row.get("phone") or None
    cur.execute(f"INSERT INTO Users ({', '.join(values)}) VALUES ({', '.join(['%s'] * len(values))})",
                list(values.values()))
    return True


def _import_form(cur, row, _context):
    form_id = _number(row, "form_id")
    if form_id:
        cur.execute("SELECT 1 FROM Forms WHERE form_id = %s", (form_id,))
        if cur.fetchone():
            return False
    cur.execute("SELECT user_id FROM Users WHERE email = %s", (row["owner_email"],))
    owner = cur.fetchone()
    if owner is None:
        raise RowError(f"form sahibi bulunamadı: {row['owner_email']}")
    cur.execute("INSERT INTO Forms (form_id, user_id, title, status, created_at) VALUES (%s, %s, %s, %s, %s)",
                (form_id, owner["user_id"], row["title"], _choice(row, FORM_STATUSES), _date(row, "created_at")))
    return True


def _import_submission(cur, row, context):
    """Her satır bir cevaptır; aynı submission_id'li satırlar tek gönderimdir."""
    submission_id, form_id = _number(row, "submission_id"), _number(row, "form_id")
    created = submission_id not in context["seen"]
    if created:
        cur.execute("SELECT 1 FROM Submissions WHERE submission_id = %s", (submission_id,))
        context["seen"][submission_id] = cur.fetchone() is None
        if context["seen"][submission_id]:
            cur.execute("SELECT 1 FROM Forms WHERE form_id = %s", (form_id,))
            if not cur.fetchone():
                raise RowError(f"form bulunamadı: {form_id}")
            cur.execute("INSERT INTO Submissions (submission_id, form_id, status, submitted_at) "
                        "VALUES (%s, %s, %s, %s)",
                        (submission_id, form_id, _choice(row, SUBMISSION_STATUSES), _date(row, "submitted_at")))
    if not context["seen"][submission_id]:
        return False if created else None
    if row.get("field_name"):
        cur.execute("INSERT INTO SubmissionAnswers (submission_id, field_name, answer_value) VALUES (%s, %s, %s)",
                    (submission_id, row["field_name"], row.get("answer_value", "")))
    return True if created else None


IMPORTERS = {"kullanicilar": _import_user, "formlar": _import_form, "gonderimler": _import_submission}


def load(entity, rows):
    """(eklenen, atlanan) sayılarını döndürür."""
    context = {"seen": {}, "has_phone": db.has_column("Users", "phone")}
    added = skipped = 0
    with db.transaction() as cur:
        for number, row in enumerate(rows, start=1):
            missing = [c for c in ENTITIES[entity]["required"] if not row.get(c)]
            if missing:
                raise RowError(f"{number}. kayıt: {', '.join(missing)} boş olamaz.")
            try:
                result = IMPORTERS[entity](cur, row, context)
            except RowError as err:
                raise RowError(f"{number}. kayıt: {err}") from err
            added += result is True
            skipped += result is False
        db.audit(cur, f"import_{entity}")
    return added, skipped


@bp.get("/aktarim")
@login_required
def page():
    return render_template("transfer.html", entities=ENTITIES, formats=list(MIME))


@bp.get("/aktarim/<entity>.<fmt>")
@login_required
def export_file(entity, fmt):
    if entity not in ENTITIES or fmt not in MIME:
        abort(404)
    content = dump(entity, _fetch(entity), fmt)
    return send_file(io.BytesIO(content), mimetype=MIME[fmt], as_attachment=True,
                     download_name=f"{entity}_{datetime.now():%Y%m%d_%H%M%S}.{fmt}")


@bp.post("/aktarim/<entity>")
@login_required
def import_file(entity):
    if entity not in ENTITIES:
        abort(404)
    upload = request.files.get("file")
    fmt = upload.filename.rsplit(".", 1)[-1].lower() if upload and upload.filename else ""
    if fmt not in MIME:
        flash("JSON, XLSX veya XML dosyası seçin.", "danger")
        return redirect(url_for("transfer.page"))
    try:
        added, skipped = load(entity, parse(upload.read(), fmt))
    except RowError as err:
        flash(f"İçe aktarma yapılmadı, hiçbir kayıt değişmedi. {err}", "danger")
    else:
        flash(f"{ENTITIES[entity]['label']}: {added} kayıt eklendi, {skipped} kayıt zaten vardı.", "success")
    return redirect(url_for("transfer.page"))
