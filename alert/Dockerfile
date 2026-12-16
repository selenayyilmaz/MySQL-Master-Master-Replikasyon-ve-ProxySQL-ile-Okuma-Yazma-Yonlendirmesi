FROM python:3.12-slim

WORKDIR /app
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    TZ=Europe/Istanbul

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY alert_service.py .

CMD ["python", "alert_service.py"]
