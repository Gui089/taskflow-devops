import pytest
from fastapi.testclient import TestClient

from app import main
from app.repository import TaskRepository


@pytest.fixture
def client():
    main.repo = TaskRepository()
    return TestClient(main.app)
