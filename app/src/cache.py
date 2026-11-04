import logging
import os

import redis

logger = logging.getLogger(__name__)

CACHE_TTL = int(os.getenv("CACHE_TTL_SECONDS", "300"))

_client = redis.Redis.from_url(
    os.getenv("REDIS_URL", "redis://redis:6379"),
    password=os.getenv("REDIS_AUTH_TOKEN"),
    decode_responses=True,
    socket_connect_timeout=1,
    socket_timeout=1,
)


def get_cached_url(short_id: str) -> str | None:
    """Return a cached URL, or None on a miss or Redis failure."""
    try:
        return _client.get(f"url:{short_id}")
    except redis.RedisError as exc:
        logger.warning("Redis cache read failed: %s", exc)
        return None


def cache_url(short_id: str, url: str) -> None:
    """Cache a URL with an expiry time."""
    try:
        _client.setex(f"url:{short_id}", CACHE_TTL, url)
    except redis.RedisError as exc:
        logger.warning("Redis cache write failed: %s", exc)

def invalidate_cached_url(short_id: str) -> None:
    """Remove a cached URL when its database mapping changes."""
    try:
        _client.delete(f"url:{short_id}")
    except redis.RedisError as exc:
        logger.warning("Redis cache invalidation failed: %s", exc)
