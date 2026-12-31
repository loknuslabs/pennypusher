# A stand-in for the server image, so that the scripts can be tested with real containers but without a license.
FROM python:3.13-alpine
ARG VERSION
ARG MIGRATIONS=1
ARG BROKEN=
ENV STUB_VERSION=${VERSION} STUB_MIGRATIONS=${MIGRATIONS} STUB_BROKEN=${BROKEN} PYTHONUNBUFFERED=1
RUN pip install --no-cache-dir PyMySQL==1.2.4 cryptography \
    && adduser -D -u 1000 appuser \
    && mkdir -p /app/configuration /app/media /app/staticfiles /data /backups \
    && chown appuser /app/media /app/staticfiles /data /backups
WORKDIR /app
COPY manage.py /app/manage.py
COPY database.py /app/configuration/database.py
COPY healthcheck.sh /app/docker/healthcheck.sh
USER appuser
HEALTHCHECK --interval=5s --timeout=5s CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1:8000/api/health/live"]
ENTRYPOINT ["python", "/app/manage.py", "start"]
