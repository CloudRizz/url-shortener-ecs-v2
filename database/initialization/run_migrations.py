import os
from pathlib import Path

import psycopg2
import boto3

from provision_credentials import provision_credentials

BASE = Path("/app/database")

FILES = [
    BASE / "migrations/001_initial_schema.sql",
    BASE / "migrations/002_database_permissions.sql",
    BASE / "provisioning/001_service_logins.sql",
]


def main():
    required = ["PGHOST", "PGUSER", "PGPASSWORD", "PGDATABASE"]
    missing = [key for key in required if not os.environ.get(key)]

    if missing:
        raise RuntimeError(
            f"Missing required configuration: {', '.join(missing)}"
        )

    options = {
        "host": os.environ["PGHOST"],
        "port": int(os.environ.get("PGPORT", "5432")),
        "user": os.environ["PGUSER"],
        "password": os.environ["PGPASSWORD"],
        "dbname": os.environ["PGDATABASE"],
        "sslmode": os.environ.get("PGSSLMODE", "verify-full"),
        "connect_timeout": 10,
    }

    if os.environ.get("PGSSLROOTCERT"):
        options["sslrootcert"] = os.environ["PGSSLROOTCERT"]

    with psycopg2.connect(**options) as connection:
        for path in FILES:
            print(f"Applying {path.name}", flush=True)

            with connection.cursor() as cursor:
                cursor.execute(path.read_text())

            connection.commit()

    print("Database migrations completed successfully.", flush=True)

    if os.environ.get("PROVISION_APPLICATION_CREDENTIALS") == "true":
        print("Provisioning application credentials...", flush=True)

        with psycopg2.connect(**options) as connection:
            client = boto3.client("secretsmanager")
            provision_credentials(connection, client)

        print("Application credentials configured.", flush=True)


if __name__ == "__main__":
    main()
