
import hashlib
import os
import time

from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import RedirectResponse

# Import database operations for storing, retrieving and tracking URLs
from .db import put_mapping, get_mapping, get_backend_type, increment_clicks, get_hourly_stats

# Import SQS event publishing for asynchronous click analytics
from .events import publish_click_event

# Import Redis cache operations for URL lookups and invalidation
from .cache import get_cached_url, cache_url, invalidate_cached_url

# Initialize the FastAPI application
app = FastAPI()


# ------------------------------------------------------------
# Health Check
# ------------------------------------------------------------

# Health endpoint used to verify API availability and database configuration
@app.get("/healthz")
def health():
    return {"status": "ok", "ts": int(time.time()), "db": get_backend_type()}


# ------------------------------------------------------------
# Short URL Creation
# ------------------------------------------------------------

# Create a shortened URL and persist its mapping in the database
@app.post("/shorten")
async def shorten(req: Request):
    # Extract the destination URL from the incoming JSON request
    body = await req.json()
    url = body.get("url")

    # Reject requests that do not contain a destination URL
    if not url:
        raise HTTPException(400, "url required")

    # Generate a deterministic eight-character short code using SHA-256
    short = hashlib.sha256(url.encode()).hexdigest()[:8]

    # Save the short-code mapping to PostgreSQL or DynamoDB
    put_mapping(short, url)

    # Invalidate any existing Redis entry to prevent stale redirects
    invalidate_cached_url(short)

    # Use BASE_URL when configured to construct an absolute short URL
    base_url = os.environ.get("BASE_URL", "")

    # Return the short code, original URL and public short URL
    return {
        "short": short,
        "url": url,
        "short_url": f"{base_url.rstrip('/')}/s/{short}" if base_url else short,
    }


# ------------------------------------------------------------
# Link Statistics
# ------------------------------------------------------------

# Retrieve URL details and the current database click counter
@app.get("/stats/{short_id}")
def stats(short_id: str):
    # Query the configured database for the requested short code
    item = get_mapping(short_id)

    # Return HTTP 404 when the short code does not exist
    if not item:
        raise HTTPException(404, "not found")

    # Return the original URL and its recorded click count
    return {
        "short": short_id,
        "url": item["url"],
        "clicks": item.get("clicks", 0),
        "created_at": (
            item["created_at"].isoformat()
            if item.get("created_at") else None
        ),
        "hourly": get_hourly_stats(short_id),
    }


# ------------------------------------------------------------
# Clean Short URL Redirection
# ------------------------------------------------------------

# Resolve short URLs using the /s/ prefix.
# CloudFront forwards /s/{short_id} requests to FastAPI.
@app.get("/s/{short_id}")
def resolve(short_id: str, request: Request):
    # Check Redis first to avoid unnecessary database lookups
    url = get_cached_url(short_id)

    # Fall back to the database when Redis misses or is unavailable
    if url is None:
        # Retrieve the authoritative URL mapping from the database
        item = get_mapping(short_id)

        # Return HTTP 404 if the short code does not exist
        if not item:
            raise HTTPException(404, "not found")

        # Extract the destination URL from the database record
        url = item["url"]

        # Cache the destination URL with the configured expiry time
        cache_url(short_id, url)

    # Increment the click counter for each successful redirect
    increment_clicks(short_id)

    # Publish click metadata to SQS for asynchronous analytics processing
    publish_click_event(
        short_code=short_id,
        ip=request.client.host if request.client else "unknown",
        user_agent=request.headers.get("user-agent", ""),
        referer=request.headers.get("referer", ""),
    )

    # Return HTTP 307 to redirect the visitor to the destination URL
    return RedirectResponse(url)
