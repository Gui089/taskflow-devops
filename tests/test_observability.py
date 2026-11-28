import json
import logging

from fastapi.testclient import TestClient

from app import main
from app.observability import JsonFormatter, logger


def _counter(client, method, route, status):
    prefix = f'taskflow_http_requests_total{{method="{method}",route="{route}",status="{status}"}}'
    for line in client.get("/metrics").text.splitlines():
        if line.startswith(prefix):
            return float(line.split()[-1])
    return 0.0


def test_metrics_group_requests_by_route_template_not_raw_path(client):
    before = _counter(client, "GET", "/tasks/{task_id}", "404")
    client.get("/tasks/101")
    client.get("/tasks/202")

    assert _counter(client, "GET", "/tasks/{task_id}", "404") == before + 2
    assert "/tasks/101" not in client.get("/metrics").text


def test_request_id_is_propagated_or_generated(client):
    echoed = client.get("/health", headers={"X-Request-ID": "abc-123"})
    assert echoed.headers["X-Request-ID"] == "abc-123"

    generated = client.get("/health")
    assert len(generated.headers["X-Request-ID"]) == 32


def test_access_log_is_structured_json(client):
    lines = []
    handler = logging.Handler()
    handler.setFormatter(JsonFormatter())
    handler.emit = lambda record: lines.append(json.loads(handler.format(record)))
    logger.addHandler(handler)
    try:
        client.post("/tasks", json={"title": "logar"}, headers={"X-Request-ID": "req-1"})
    finally:
        logger.removeHandler(handler)

    entry = next(e for e in lines if e.get("request_id") == "req-1")
    assert entry["level"] == "INFO"
    assert entry["route"] == "/tasks"
    assert entry["status"] == 201
    assert entry["duration_ms"] >= 0


def test_unhandled_error_is_counted_as_500(client, monkeypatch):
    def boom(*_args, **_kwargs):
        raise RuntimeError("falha inesperada")

    monkeypatch.setattr(main.repo, "list", boom)
    before = _counter(client, "GET", "/tasks", "500")

    raising = TestClient(main.app, raise_server_exceptions=False)
    assert raising.get("/tasks").status_code == 500
    assert _counter(client, "GET", "/tasks", "500") == before + 1
