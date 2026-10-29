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
