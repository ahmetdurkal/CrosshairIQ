FROM python:3.13-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY crosshairiq ./crosshairiq
ENV PORT=8787
# Cloud Run vb. PORT değişkenini kendisi verir.
CMD ["sh", "-c", "uvicorn crosshairiq.app:app --host 0.0.0.0 --port ${PORT}"]
