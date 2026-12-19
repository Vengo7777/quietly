FROM python:3.12-slim
RUN apt-get update && apt-get install -y --no-install-recommends libgomp1 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY server/requirements.lock /app/server/requirements.lock
RUN pip install --no-cache-dir -r /app/server/requirements.lock
COPY server /app/server
COPY build/web /app/build/web
RUN useradd --uid 10001 --create-home quietly && mkdir -p /app/.runtime && chown -R quietly:quietly /app/.runtime
USER quietly
ENV QUIET_BIND=0.0.0.0 PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
EXPOSE 8877
HEALTHCHECK --interval=15s --timeout=5s --start-period=20s CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8877/readyz', timeout=3)"
CMD ["python", "server/app.py"]
