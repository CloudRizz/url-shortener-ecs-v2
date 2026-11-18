from fastapi.testclient import TestClient

# Import the FastAPI application module for testing
from app.src import main


# Verify the health endpoint responds successfully
def test_health_returns_ok(monkeypatch):

    # Mock backend detection to keep this test independent of AWS
    monkeypatch.setattr(main, "get_backend_type", lambda: "postgres")

    # Send an HTTP request without starting a real server
    client = TestClient(main.app)
    response = client.get("/healthz")

    # Verify the endpoint returns HTTP 200
    assert response.status_code == 200

    # Verify the expected response values
    assert response.json()["status"] == "ok"
    assert response.json()["db"] == "postgres"
    assert isinstance(response.json()["ts"], int)

    # Verify the API rejects requests without a destination URL
def test_shorten_requires_url():

    # Create a test client without starting a real server
    client = TestClient(main.app)

    # Submit a request without the required URL
    response = client.post("/shorten", json={})

    # Verify the API rejects the request with HTTP 400
    assert response.status_code == 400

    # Verify the API returns the expected error message
    assert response.json()["detail"] == "url required"

    # Verify a valid URL can be shortened successfully
def test_shorten_valid_url(monkeypatch):

    # Mock database and Redis operations to avoid external dependencies
    monkeypatch.setattr(main, "put_mapping", lambda short, url: None)
    monkeypatch.setattr(main, "invalidate_cached_url", lambda short: None)

    # Ensure the response uses the short-code format
    monkeypatch.delenv("BASE_URL", raising=False)

    # Send a valid URL to our API
    client = TestClient(main.app)
    response = client.post("/shorten", json={"url": "https://example.com"})

    # Verify the request succeeds
    assert response.status_code == 200

    # Verify the response contains the original URL and an eight-character code
    assert response.json()["url"] == "https://example.com"
    assert len(response.json()["short"]) == 8
    assert response.json()["short_url"] == response.json()["short"]

def test_prefixed_short_url_redirect(monkeypatch):
    """Prefixed short URLs should redirect to the original destination."""
    from fastapi.testclient import TestClient
    from app.src import main

    short_code = "abc12345"
    destination = "https://example.com"

    # Simulate a Redis cache hit without accessing infrastructure.
    monkeypatch.setattr(
        main, "get_cached_url", lambda code: destination
    )

    # Prevent external calls to the database and SQS.
    monkeypatch.setattr(
        main, "increment_clicks", lambda code: None
    )
    monkeypatch.setattr(
        main, "publish_click_event", lambda **kwargs: None
    )

    client = TestClient(main.app)

    # Avoid following the external redirect during testing.
    response = client.get(f"/s/{short_code}", follow_redirects=False)

    assert response.status_code == 307
    assert response.headers["location"] == destination
