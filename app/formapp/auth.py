"""Giriş: .env'deki yönetici hesabı veya Google (OpenID Connect)."""
import hmac
import os
from functools import wraps

from authlib.integrations.base_client import OAuthError
from authlib.integrations.flask_client import OAuth
from flask import Blueprint, current_app, flash, redirect, render_template, request, session, url_for
from requests import RequestException

from . import db

bp = Blueprint("auth", __name__)
oauth = OAuth()


def init_app(app):
    app.config["GOOGLE_CLIENT_ID"] = os.environ.get("GOOGLE_CLIENT_ID", "")
    app.config["GOOGLE_CLIENT_SECRET"] = os.environ.get("GOOGLE_CLIENT_SECRET", "")
    oauth.init_app(app)
    oauth.register(
        "google",
        server_metadata_url="https://accounts.google.com/.well-known/openid-configuration",
        client_kwargs={"scope": "openid email profile", "timeout": 10},
        overwrite=True,
    )


def google_enabled():
    return bool(current_app.config["GOOGLE_CLIENT_ID"] and current_app.config["GOOGLE_CLIENT_SECRET"])


def login_required(view):
    @wraps(view)
    def wrapped(*args, **kwargs):
        if "user_id" not in session:
            return redirect(url_for("auth.login"))
        return view(*args, **kwargs)
    return wrapped


def _start_session(user_id, name, email):
    session.clear()
    session.update(user_id=user_id, name=name, email=email)


@bp.route("/login", methods=["GET", "POST"])
def login():
    if "user_id" in session:
        return redirect(url_for("views.dashboard"))
    if request.method == "POST":
        admin_email = os.environ.get("ADMIN_EMAIL", "")
        admin_password = os.environ.get("ADMIN_PASSWORD", "")
        email = request.form.get("email", "").strip().lower()
        password = request.form.get("password", "")
        valid = admin_password and hmac.compare_digest(email.encode(), admin_email.lower().encode()) \
            and hmac.compare_digest(password.encode(), admin_password.encode())
        if valid:
            with db.transaction() as cur:
                # İlk girişte yönetici Users tablosunda oluşur (AuditLogs.user_id bunu ister)
                cur.execute("SELECT user_id, full_name FROM Users WHERE email = %s FOR UPDATE", (admin_email,))
                user = cur.fetchone()
                if user is None:
                    cur.execute("INSERT INTO Users (full_name, email) VALUES (%s, %s)",
                                ("Sistem Yöneticisi", admin_email))
                    user = {"user_id": cur.lastrowid, "full_name": "Sistem Yöneticisi"}
                db.audit(cur, "login", user["user_id"])
            _start_session(user["user_id"], user["full_name"], admin_email)
            return redirect(url_for("views.dashboard"))
        flash("E-posta veya şifre hatalı.", "danger")
    return render_template("login.html", google_enabled=google_enabled())


@bp.get("/auth/google")
def google_login():
    if not google_enabled():
        flash("Google ile giriş henüz yapılandırılmadı.", "warning")
        return redirect(url_for("auth.login"))
    try:
        return oauth.google.authorize_redirect(url_for("auth.google_callback", _external=True))
    except RequestException:
        flash("Google'a ulaşılamadı. İnternet bağlantısını kontrol edin.", "danger")
        return redirect(url_for("auth.login"))


@bp.get("/auth/google/callback")
def google_callback():
    try:
        info = oauth.google.authorize_access_token()["userinfo"]
    except (OAuthError, RequestException, KeyError) as err:
        current_app.logger.warning("Google girişi başarısız: %s", err)
        flash("Google ile giriş tamamlanamadı, tekrar deneyin.", "danger")
        return redirect(url_for("auth.login"))
    if not info.get("email_verified"):
        flash("Google hesabınızın e-postası doğrulanmamış.", "danger")
        return redirect(url_for("auth.login"))

    # Yalnızca Users tablosunda kayıtlı e-postalar girebilir; herhangi bir Google hesabı değil
    user = db.one("SELECT * FROM Users WHERE email = %s", (info["email"],))
    linked = (user or {}).get("provider_user_id")
    if user is None or (linked and linked != info["sub"]):
        flash(f"{info['email']} bu uygulamada kayıtlı değil. Yöneticinizden hesabınızı eklemesini isteyin.",
              "danger")
        return redirect(url_for("auth.login"))
    with db.transaction() as cur:
        if "provider_user_id" in user and not linked:
            cur.execute("UPDATE Users SET auth_provider = 'google', provider_user_id = %s WHERE user_id = %s",
                        (info["sub"], user["user_id"]))
        db.audit(cur, "login_google", user["user_id"])
    _start_session(user["user_id"], user["full_name"], user["email"])
    return redirect(url_for("views.dashboard"))


@bp.post("/logout")
def logout():
    session.clear()
    return redirect(url_for("auth.login"))
