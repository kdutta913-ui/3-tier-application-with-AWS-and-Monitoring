FROM python:3.12-slim
RUN apt-get update \
    && apt-get install -y --only-upgrade libzstd1 \
    && rm -rf /var/lib/apt/lists/*
RUN useradd -m pythonuser
WORKDIR /app
COPY requirements.txt /app/
RUN pip install --no-cache-dir -r requirements.txt
COPY --chown=pythonuser:pythonuser . .
USER pythonuser
EXPOSE 8001
ENV PYTHONUNBUFFERED=1
CMD ["gunicorn", "--bind", "0.0.0.0:8001", "--workers", "2", "--timeout", "120", "api:app"]