"""OAuth endpoint smoke tests."""
import pytest
from fastapi.testclient import TestClient

from server import app

client = TestClient(app)


def test_oauth_google_requires_token():
    response = client.post("/api/auth/oauth/google", json={})
    assert response.status_code == 422


def test_oauth_google_rejects_invalid_token():
    response = client.post("/api/auth/oauth/google", json={"id_token": "not-a-real-token"})
    # 503 when GOOGLE_CLIENT_ID unset, 401 when configured but token invalid
    assert response.status_code in (401, 503)


def test_oauth_status_endpoint():
    response = client.get("/api/auth/oauth/status")
    assert response.status_code == 200
    data = response.json()
    assert "google" in data
    if data.get("google"):
        assert data.get("google_client_id")
