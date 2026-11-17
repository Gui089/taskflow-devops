def test_health_reports_ok(client):
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json()["status"] == "ok"


def test_create_then_fetch_task(client):
    created = client.post("/tasks", json={"title": "Configurar CI"}).json()
    assert created["status"] == "todo"

    fetched = client.get(f"/tasks/{created['id']}")
    assert fetched.status_code == 200
    assert fetched.json()["title"] == "Configurar CI"


def test_ids_are_not_reused_after_delete(client):
    first = client.post("/tasks", json={"title": "a"}).json()
    client.delete(f"/tasks/{first['id']}")
    second = client.post("/tasks", json={"title": "b"}).json()
    assert second["id"] != first["id"]


def test_rejects_blank_title(client):
    response = client.post("/tasks", json={"title": ""})
    assert response.status_code == 422


def test_filter_by_status(client):
    a = client.post("/tasks", json={"title": "a"}).json()
    client.post("/tasks", json={"title": "b"})
    client.patch(f"/tasks/{a['id']}", json={"status": "doing"})

    doing = client.get("/tasks", params={"status": "doing"}).json()
    assert [t["id"] for t in doing] == [a["id"]]


def test_done_task_cannot_go_back_to_todo(client):
    task = client.post("/tasks", json={"title": "x"}).json()
    client.patch(f"/tasks/{task['id']}", json={"status": "done"})

    response = client.patch(f"/tasks/{task['id']}", json={"status": "todo"})
    assert response.status_code == 409
    assert client.get(f"/tasks/{task['id']}").json()["status"] == "done"


def test_partial_update_keeps_other_fields(client):
    task = client.post("/tasks", json={"title": "x", "description": "d"}).json()
    updated = client.patch(f"/tasks/{task['id']}", json={"title": "y"}).json()
    assert updated["title"] == "y"
    assert updated["description"] == "d"
    assert updated["status"] == "todo"


def test_missing_task_returns_404(client):
    assert client.get("/tasks/999").status_code == 404
    assert client.patch("/tasks/999", json={"title": "y"}).status_code == 404
    assert client.delete("/tasks/999").status_code == 404
