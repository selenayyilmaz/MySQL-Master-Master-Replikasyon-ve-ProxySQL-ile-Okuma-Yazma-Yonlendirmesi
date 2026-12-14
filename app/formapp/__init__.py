"""FormDB web uygulaması (Kişi 1). Veriye yalnızca ProxySQL (6033) üzerinden erişir."""
import os
import secrets

import pymysql
from flask import Flask, flash, redirect, render_template, request, url_for
from flask_wtf.csrf import CSRFError, CSRFProtect

from . import auth, db, monitor, transfer, views


def create_app():
    app = Flask(__name__)
    app.config.update(
        SECRET_KEY=os.environ.get("APP_SECRET_KEY") or secrets.token_hex(32),
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SAMESITE="Lax",
        MAX_CONTENT_LENGTH=5 * 1024 * 1024,   # içe aktarma dosyası en fazla 5 MB
    )
    CSRFProtect(app)
    app.teardown_appcontext(db.close)
    auth.init_app(app)
    for module in (auth, views, monitor, transfer):
        app.register_blueprint(module.bp)

    @app.template_filter("dt")
    def format_datetime(value):
        return value.strftime("%d.%m.%Y %H:%M") if value else "–"

    @app.errorhandler(pymysql.MySQLError)
    def database_error(err):
        app.logger.warning("Veritabanı hatası: %s", err)
        message = db.error_message(err)
        # Kısıt ihlalleri kullanıcı hatasıdır: formun olduğu sayfaya mesajla dön
        if request.method == "POST" and db.is_user_error(err):
            flash(message, "danger")
            return redirect(request.path if request.endpoint in views.FORM_PAGES
                            else url_for(views.LIST_PAGE.get(request.endpoint, "views.dashboard")))
        return render_template("error.html", title="Veritabanına ulaşılamadı", message=message), 503

    @app.errorhandler(CSRFError)
    def csrf_error(_err):
        flash("Oturumunuz zaman aşımına uğradı, işlemi tekrar deneyin.", "warning")
        return redirect(url_for("views.dashboard"))

    @app.errorhandler(404)
    def not_found(_err):
        return render_template("error.html", title="Sayfa bulunamadı",
                               message="Aradığınız kayıt silinmiş veya adres hatalı olabilir."), 404

    @app.errorhandler(413)
    def too_large(_err):
        return render_template("error.html", title="Dosya çok büyük",
                               message="İçe aktarma dosyası en fazla 5 MB olabilir."), 413

    return app
