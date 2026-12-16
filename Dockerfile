# ── Étape 1 : installation des dépendances ───────────────────────────────────
FROM python:3.12-slim AS build

WORKDIR /install

COPY requirements.txt .
RUN pip install --prefix=/install --no-cache-dir -r requirements.txt


# ── Étape 2 : image finale ────────────────────────────────────────────────────
FROM python:3.12-slim

ARG APP_VERSION=0.0.0-dev
ENV APP_VERSION=${APP_VERSION} \
    VINCITASKS_DB=/tmp/vincitasks.db \
    PYTHONPATH=/app \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

# Copier uniquement les packages installés à l'étape build
COPY --from=build /install /usr/local

# Créer l'utilisateur non-root
RUN groupadd --gid 10001 appgroup && \
    useradd --uid 10001 --gid 10001 --no-create-home --shell /bin/false appuser

WORKDIR /app

# Copier le code applicatif
COPY app/ ./app/
COPY wsgi.py .

RUN chown -R appuser:appgroup /app

USER 10001

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:8000/health')"

CMD ["gunicorn", "-b", "0.0.0.0:8000", "wsgi:app"]
