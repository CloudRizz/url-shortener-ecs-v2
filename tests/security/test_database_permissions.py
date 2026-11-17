
import os

import psycopg2
import pytest


DATABASE_URL = os.environ.get("TEST_DATABASE_URL")

DATABASE_CONFIGURED = bool(
    DATABASE_URL
    or (
        os.environ.get("PGHOST")
        and os.environ.get("PGUSER")
        and os.environ.get("PGDATABASE")
    )
)

pytestmark = pytest.mark.skipif(
    not DATABASE_CONFIGURED,
    reason="PostgreSQL test connection is not configured",
)



@pytest.fixture
def db():
    """Open a transaction and roll back changes after each test."""
    if DATABASE_URL:
        connection = psycopg2.connect(DATABASE_URL)
    else:
        connection = psycopg2.connect(
            host=os.environ["PGHOST"],
            port=os.environ.get("PGPORT", "5432"),
            user=os.environ["PGUSER"],
            password=os.environ.get("PGPASSWORD", ""),
            dbname=os.environ["PGDATABASE"],
            connect_timeout=5,
        )

    connection.autocommit = False

    try:
        yield connection
    finally:
        connection.rollback()
        connection.close()



def execute_as_role(db, role, query, params=None):
    """Execute SQL using a restricted PostgreSQL role."""
    allowed_roles = {"url_api", "url_worker", "url_dashboard"}

    if role not in allowed_roles:
        raise ValueError("Unexpected database role")

    with db.cursor() as cursor:
        cursor.execute(f"SET LOCAL ROLE {role}")
        cursor.execute(query, params)
        return cursor.fetchall() if cursor.description else None


def test_api_can_insert_url(db):
    execute_as_role(
        db,
        "url_api",
        "INSERT INTO public.urls (id, url) VALUES (%s, %s)",
        ("pytest-api", "https://example.com"),
    )


def test_api_can_update_clicks(db):
    execute_as_role(
        db,
        "url_api",
        """
        INSERT INTO public.urls (id, url)
        VALUES ('pytest-update', 'https://example.com');

        UPDATE public.urls
        SET clicks = clicks + 1
        WHERE id = 'pytest-update';
        """,
    )


def test_api_cannot_delete_url(db):
    with pytest.raises(psycopg2.errors.InsufficientPrivilege):
        execute_as_role(
            db,
            "url_api",
            "DELETE FROM public.urls WHERE id = 'pytest-api'",
        )


def test_api_cannot_create_table(db):
    with pytest.raises(psycopg2.errors.InsufficientPrivilege):
        execute_as_role(
            db,
            "url_api",
            "CREATE TABLE public.pytest_api_table (id INTEGER)",
        )


def test_worker_can_insert_click_event(db):
    execute_as_role(
        db,
        "url_worker",
        """
        INSERT INTO public.click_events
            (short_code, clicked_at, message_id)
        VALUES (%s, NOW(), %s)
        """,
        ("abc123", "pytest-worker-event"),
    )


def test_worker_can_upsert_analytics(db):
    execute_as_role(
        db,
        "url_worker",
        """
        INSERT INTO public.click_stats_hourly
            (short_code, hour, clicks, unique_ips)
        VALUES ('abc123', date_trunc('hour', NOW()), 1, 1)
        ON CONFLICT (short_code, hour)
        DO UPDATE SET clicks = click_stats_hourly.clicks + 1
        """,
    )


def test_worker_cannot_delete_analytics(db):
    with pytest.raises(psycopg2.errors.InsufficientPrivilege):
        execute_as_role(
            db,
            "url_worker",
            "DELETE FROM public.click_stats_hourly",
        )


def test_worker_cannot_create_table(db):
    with pytest.raises(psycopg2.errors.InsufficientPrivilege):
        execute_as_role(
            db,
            "url_worker",
            "CREATE TABLE public.pytest_worker_table (id INTEGER)",
        )


def test_dashboard_can_read_analytics(db):
    result = execute_as_role(
        db,
        "url_dashboard",
        "SELECT COUNT(*) FROM public.click_stats_hourly",
    )
    assert result[0][0] >= 0


@pytest.mark.parametrize(
    "query",
    [
        "INSERT INTO public.urls (id, url) VALUES ('pytest', 'https://example.com')",
        "UPDATE public.urls SET clicks = 999",
        "DELETE FROM public.urls",
    ],
)
def test_dashboard_cannot_modify_urls(db, query):
    with pytest.raises(psycopg2.errors.InsufficientPrivilege):
        execute_as_role(db, "url_dashboard", query)
