# ---------- Étape 1 : installation des dépendances ----------
FROM python:3.15-slim AS builder

WORKDIR /app
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

COPY requirements.txt .
# pip ne sert qu'à l'installation : on le retire du venv une fois les dépendances installées
# (il embarque une copie vulnérable de setuptools, et n'a rien à faire à l'exécution).
RUN pip install --no-cache-dir -r requirements.txt \
 && python -m pip uninstall -y pip

# ---------- Étape 2 : image finale, la plus légère possible ----------
FROM python:3.15-slim

ENV PATH="/opt/venv/bin:$PATH" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

# Même chose pour le pip du Python de l'image de base : inutile pour faire tourner l'API.
RUN /usr/local/bin/python -m pip uninstall -y pip \
 && useradd --create-home --uid 10001 appuser

WORKDIR /app
COPY --from=builder /opt/venv /opt/venv
COPY --chown=appuser:appuser main.py .

USER appuser

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:8000/health')" || exit 1

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]