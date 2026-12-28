FROM python:3.11-slim

WORKDIR /app

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    HF_HOME=/app/.cache/huggingface

COPY requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r /app/requirements.txt

COPY config.py /app/config.py
COPY app /app/app
COPY web /app/web
COPY models /app/models
COPY scripts /app/scripts

# Hugging Face Spaces runs containers as non-root UID 1000; ensure writable runtime folders.
RUN mkdir -p /app/data /app/uploads /app/.cache/huggingface && \
    chmod -R 777 /app/data /app/uploads /app/.cache

EXPOSE 7860

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "7860"]
