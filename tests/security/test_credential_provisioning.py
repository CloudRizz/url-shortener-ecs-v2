"""Local tests for Secrets Manager credential provisioning.

No AWS credentials, network access or database are required.
"""

from contextlib import nullcontext
from urllib.parse import unquote, urlsplit

import pytest

from database.initialization.provision_credentials import (
    SERVICE_ACCOUNTS,
    database_url,
    existing_password,
    provision_credentials,
)


class MissingSecret(Exception):
    pass


class FakeSecretsManager:
    class exceptions:
        ResourceNotFoundException = MissingSecret

    def __init__(self):
        self.values = {}
        self.writes = 0

    def get_secret_value(self, SecretId):
        if SecretId not in self.values:
            raise MissingSecret()
        return {"SecretString": self.values[SecretId]}

    def put_secret_value(self, SecretId, SecretString):
        self.values[SecretId] = SecretString
        self.writes += 1


class FakeConnection:
    def __init__(self):
        self.statements = []
        self.commits = 0

    def cursor(self):
        return nullcontext(self)

    def execute(self, statement, parameters):
        self.statements.append((statement, parameters))

    def commit(self):
        self.commits += 1


@pytest.fixture
def config(monkeypatch):
    monkeypatch.setenv("PGHOST", "db.example.internal")
    monkeypatch.setenv("PGDATABASE", "shortener")
    monkeypatch.setenv("PGSSLMODE", "verify-full")
    monkeypatch.setenv("DASHBOARD_API_KEY_SECRET_ARN", "test-key")

    for env_name in SERVICE_ACCOUNTS:
        monkeypatch.setenv(env_name, env_name.lower())


def test_database_url_encodes_password(config):
    password = "special:@/?#password"
    value = database_url("url_api_login", password)

    assert unquote(urlsplit(value).password) == password
    assert existing_password(value, "url_api_login") == password
    assert "sslmode=verify-full" in value


def test_initial_provisioning(config, capsys):
    client = FakeSecretsManager()
    connection = FakeConnection()

    provision_credentials(connection, client)

    assert len(client.values) == 4
    assert client.writes == 4
    assert connection.commits == 3

    for env_name, username in SERVICE_ACCOUNTS.items():
        value = client.values[env_name.lower()]
        assert existing_password(value, username)

    assert len(client.values["test-key"]) >= 48

    output = capsys.readouterr().out

    for value in client.values.values():
        assert value not in output


def test_repeated_provisioning_reuses_credentials(config):
    client = FakeSecretsManager()
    connection = FakeConnection()

    provision_credentials(connection, client)
    original = client.values.copy()

    provision_credentials(connection, client)

    assert client.values == original
    assert client.writes == 4
    assert connection.commits == 6


def test_malformed_existing_secret_is_rejected(config):
    client = FakeSecretsManager()
    connection = FakeConnection()

    client.values["api_database_secret_arn"] = "invalid-secret"

    with pytest.raises(ValueError, match="malformed"):
        provision_credentials(connection, client)

    assert connection.commits == 0
    assert client.writes == 0
