"""
Integration tests for the TaskManager backend API.
Runs against SQLite (aiosqlite) — no Postgres needed in CI.

Usage:
    DATABASE_URL=sqlite+aiosqlite:///./test.db pytest tests/integration -v
"""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

# Patch DATABASE_URL before importing the app
import os
os.environ.setdefault("DATABASE_URL", "sqlite+aiosqlite:///./test.db")

import sys
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "../../apps/backend"))

from main import app
from database import engine, Base


@pytest_asyncio.fixture(autouse=True)
async def setup_db():
    """Create tables before each test, drop after."""
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


@pytest_asyncio.fixture
async def client():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as ac:
        yield ac


# ── Health probes ──────────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_healthz(client):
    r = await client.get("/healthz")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


@pytest.mark.asyncio
async def test_readyz(client):
    r = await client.get("/readyz")
    assert r.status_code == 200
    assert r.json() == {"status": "ready"}


# ── CRUD ───────────────────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_list_tasks_empty(client):
    r = await client.get("/tasks/")
    assert r.status_code == 200
    assert r.json() == []


@pytest.mark.asyncio
async def test_create_task(client):
    payload = {"title": "Buy groceries", "description": "Milk and eggs", "completed": False}
    r = await client.post("/tasks/", json=payload)
    assert r.status_code == 201
    data = r.json()
    assert data["id"] == 1
    assert data["title"] == "Buy groceries"
    assert data["completed"] is False


@pytest.mark.asyncio
async def test_create_task_minimal(client):
    r = await client.post("/tasks/", json={"title": "Minimal task"})
    assert r.status_code == 201
    assert r.json()["description"] is None


@pytest.mark.asyncio
async def test_create_task_title_too_long(client):
    r = await client.post("/tasks/", json={"title": "x" * 256})
    assert r.status_code == 422


@pytest.mark.asyncio
async def test_get_task(client):
    await client.post("/tasks/", json={"title": "Fetch me"})
    r = await client.get("/tasks/1")
    assert r.status_code == 200
    assert r.json()["title"] == "Fetch me"


@pytest.mark.asyncio
async def test_get_task_not_found(client):
    r = await client.get("/tasks/999")
    assert r.status_code == 404


@pytest.mark.asyncio
async def test_update_task(client):
    await client.post("/tasks/", json={"title": "Update me"})
    r = await client.put("/tasks/1", json={"completed": True, "title": "Updated!"})
    assert r.status_code == 200
    assert r.json()["completed"] is True
    assert r.json()["title"] == "Updated!"


@pytest.mark.asyncio
async def test_update_task_partial(client):
    """PATCH-style partial update via PUT with only one field."""
    await client.post("/tasks/", json={"title": "Partial"})
    r = await client.put("/tasks/1", json={"completed": True})
    assert r.status_code == 200
    assert r.json()["title"] == "Partial"  # unchanged
    assert r.json()["completed"] is True


@pytest.mark.asyncio
async def test_delete_task(client):
    await client.post("/tasks/", json={"title": "Delete me"})
    r = await client.delete("/tasks/1")
    assert r.status_code == 204

    r = await client.get("/tasks/1")
    assert r.status_code == 404


@pytest.mark.asyncio
async def test_delete_task_not_found(client):
    r = await client.delete("/tasks/999")
    assert r.status_code == 404


@pytest.mark.asyncio
async def test_list_tasks_returns_all(client):
    for i in range(3):
        await client.post("/tasks/", json={"title": f"Task {i}"})
    r = await client.get("/tasks/")
    assert r.status_code == 200
    assert len(r.json()) == 3


@pytest.mark.asyncio
async def test_metrics_endpoint(client):
    r = await client.get("/metrics")
    assert r.status_code == 200
    assert b"http_requests_total" in r.content
