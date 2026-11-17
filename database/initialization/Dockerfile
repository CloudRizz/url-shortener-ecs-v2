FROM python:3.12-slim

# Prevent Python from writing bytecode files at runtime.
ENV PYTHONDONTWRITEBYTECODE=1

WORKDIR /app

RUN pip install --no-cache-dir psycopg2-binary==2.9.9 'boto3>=1.35,<2'

COPY database/migrations/ database/migrations/
COPY database/provisioning/ database/provisioning/
COPY database/initialization/run_migrations.py /app/run_migrations.py
COPY database/initialization/provision_credentials.py /app/provision_credentials.py

COPY certs/rds-ca-bundle.pem /etc/ssl/certs/rds-ca-bundle.pem

USER 65532:65532

CMD ["python", "/app/run_migrations.py"]
