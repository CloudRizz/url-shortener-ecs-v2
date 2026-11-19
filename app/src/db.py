"""
Database abstraction layer.

Supports two backends:
  - DynamoDB (default): set TABLE_NAME env var
  - PostgreSQL (RDS):   set DATABASE_URL env var (e.g. postgresql://user:pass@host:5432/dbname)

The backend is selected automatically based on which env var is set.
If both are set, DATABASE_URL takes precedence.
"""

import os

_backend = None


def _get_backend():
    global _backend
    if _backend is not None:
        return _backend

    if os.environ.get("DATABASE_URL"):
        _backend = _init_postgres()
    elif os.environ.get("TABLE_NAME"):
        _backend = _init_dynamodb()
    else:
        raise RuntimeError("Set TABLE_NAME (DynamoDB) or DATABASE_URL (PostgreSQL)")

    return _backend


# -- DynamoDB backend --

def _init_dynamodb():
    import boto3
    table = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])

    def put(short_id: str, url: str):
        table.put_item(Item={"id": short_id, "url": url, "clicks": 0})

    def get(short_id: str):
        resp = table.get_item(Key={"id": short_id})
        return resp.get("Item")

    def incr(short_id: str):
        table.update_item(
            Key={"id": short_id},
            UpdateExpression="SET clicks = if_not_exists(clicks, :zero) + :one",
            ExpressionAttributeValues={":one": 1, ":zero": 0},
        )

    return {"put": put, "get": get, "incr": incr, "type": "dynamodb"}


# -- PostgreSQL backend --

def _init_postgres():
    import psycopg2
    from psycopg2.extras import RealDictCursor
    from datetime import timezone

    conn = psycopg2.connect(os.environ["DATABASE_URL"])
    conn.autocommit = True

    # Database schema is managed separately through SQL migrations.
    # The API only requires runtime permissions on the urls table.

    def put(short_id: str, url: str):
        with conn.cursor() as cur:
            cur.execute(
                "INSERT INTO urls (id, url) VALUES (%s, %s) ON CONFLICT (id) DO UPDATE SET url = %s",
                (short_id, url, url),
            )

    def get(short_id: str):
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            cur.execute("SELECT id, url, clicks, created_at FROM urls WHERE id = %s", (short_id,))
            return cur.fetchone()

    def incr(short_id: str):
        with conn.cursor() as cur:
            cur.execute("UPDATE urls SET clicks = clicks + 1 WHERE id = %s", (short_id,))

    def hourly(short_id: str):
        # Read the hourly aggregates maintained by the Go SQS worker.
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            cur.execute(
                """
                SELECT hour, clicks
                FROM click_stats_hourly
                WHERE short_code = %s
                  AND hour >= NOW() - INTERVAL '24 hours'
                ORDER BY hour ASC
                """,
                (short_id,),
            )
            return [
                {
                    "hour": (
                        row["hour"].replace(tzinfo=timezone.utc).isoformat()
                        if row["hour"].tzinfo is None
                        else row["hour"].isoformat()
                    ),
                    "clicks": row["clicks"],
                }
                for row in cur.fetchall()
            ]

    return {
        "put": put,
        "get": get,
        "incr": incr,
        "hourly": hourly,
        "type": "postgres",
    }


def put_mapping(short_id: str, url: str):
    _get_backend()["put"](short_id, url)


def get_mapping(short_id: str):
    return _get_backend()["get"](short_id)


def increment_clicks(short_id: str):
    _get_backend()["incr"](short_id)


def get_backend_type() -> str:
    return _get_backend()["type"]



def get_hourly_stats(short_id: str):
    backend = _get_backend()
    if backend["type"] != "postgres":
        return []
    return backend["hourly"](short_id)
