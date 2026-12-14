# Web uygulaması (Kişi 1): Python + Flask + Bootstrap
FROM python:3.13-slim
WORKDIR /srv
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY formapp ./formapp
EXPOSE 5000
# Tek süreç + thread: oturum anahtarı .env'de boşsa süreç başında üretilen anahtar ortak kalsın
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "1", "--threads", "8", "--access-logfile", "-", "formapp:create_app()"]
