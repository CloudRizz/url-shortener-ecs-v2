"""Provision PostgreSQL service credentials in AWS Secrets Manager.

Secret values are never printed, written to files or managed by Terraform.
"""

import os
import secrets
from urllib.parse import quote, unquote, urlsplit, urlencode

from psycopg2 import sql


SERVICE_ACCOUNTS = {
    "API_DATABASE_SECRET_ARN": "url_api_login",
    "WORKER_DATABASE_SECRET_ARN": "url_worker_login",
    "DASHBOARD_DATABASE_SECRET_ARN": "url_dashboard_login",
}


def read_secret(client, arn):
    try:
        return client.get_secret_value(SecretId=arn).get("SecretString")
    except client.exceptions.ResourceNotFoundException:
        # Terraform created the secret without a value.
        return None


def existing_password(value, username):
    parsed = urlsplit(value)

    if (
        parsed.scheme not in ("postgres", "postgresql")
        or parsed.username != username
        or not parsed.password
    ):
        raise ValueError(
            f"Existing database secret for {username} is malformed"
        )

    return unquote(parsed.password)


def database_url(username, password):
    host = os.environ["PGHOST"]
    port = int(os.environ.get("PGPORT", "5432"))
    database = quote(os.environ["PGDATABASE"], safe="")
    sslmode = os.environ.get("PGSSLMODE", "verify-full")

    options = {"sslmode": sslmode}

    root_cert = os.environ.get("PGSSLROOTCERT")
    if root_cert:
        options["sslrootcert"] = root_cert

    return (
        f"postgresql://{quote(username, safe='')}:"
        f"{quote(password, safe='')}@{host}:{port}/"
        f"{database}?{urlencode(options)}"
    )


def provision_credentials(connection, client):
    required = list(SERVICE_ACCOUNTS) + [
        "DASHBOARD_API_KEY_SECRET_ARN",
        "PGHOST",
        "PGDATABASE",
    ]

    missing = [key for key in required if not os.environ.get(key)]

    if missing:
        raise RuntimeError(
            "Missing credential provisioning configuration: "
            + ", ".join(missing)
        )

    for secret_env, username in SERVICE_ACCOUNTS.items():
        arn = os.environ[secret_env]
        current_value = read_secret(client, arn)

        password = (
            existing_password(current_value, username)
            if current_value
            else secrets.token_urlsafe(36)
        )

        # Parameterise the password and safely quote the role name.
        with connection.cursor() as cursor:
            cursor.execute(
                sql.SQL("ALTER ROLE {} PASSWORD %s").format(
                    sql.Identifier(username)
                ),
                (password,),
            )

        connection.commit()

        new_value = database_url(username, password)

        if current_value != new_value:
            client.put_secret_value(
                SecretId=arn,
                SecretString=new_value,
            )

        print(f"Configured credentials for {username}", flush=True)

    key_arn = os.environ["DASHBOARD_API_KEY_SECRET_ARN"]

    if not read_secret(client, key_arn):
        client.put_secret_value(
            SecretId=key_arn,
            SecretString=secrets.token_urlsafe(48),
        )

    print("Dashboard API key configured.", flush=True)
