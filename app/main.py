import os

from fastapi import FastAPI, HTTPException, Response, status

from app.models import Task, TaskCreate, TaskStatus, TaskUpdate
from app.observability import configure_logging, instrument
from app.repository import InvalidTransitionError, TaskNotFoundError, TaskRepository

APP_VERSION = os.getenv("APP_VERSION", "dev")
APP_ENV = os.getenv("APP_ENV", "local")

configure_logging(os.getenv("LOG_LEVEL", "INFO"))
app = FastAPI(title="TaskFlow API", version=APP_VERSION)
instrument(app)
repo = TaskRepository()


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok", "version": APP_VERSION, "environment": APP_ENV}


@app.get("/tasks", response_model=list[Task])
def list_tasks(status: TaskStatus | None = None) -> list[Task]:
    return repo.list(status)


@app.post("/tasks", response_model=Task, status_code=status.HTTP_201_CREATED)
def create_task(data: TaskCreate) -> Task:
    return repo.create(data)


@app.get("/tasks/{task_id}", response_model=Task)
def get_task(task_id: int) -> Task:
    try:
        return repo.get(task_id)
    except TaskNotFoundError:
        raise HTTPException(status_code=404, detail="Tarefa não encontrada") from None


@app.patch("/tasks/{task_id}", response_model=Task)
def update_task(task_id: int, data: TaskUpdate) -> Task:
    try:
        return repo.update(task_id, data)
    except TaskNotFoundError:
        raise HTTPException(status_code=404, detail="Tarefa não encontrada") from None
    except InvalidTransitionError as exc:
        raise HTTPException(status_code=409, detail=f"Transição inválida: {exc}") from None


@app.delete("/tasks/{task_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_task(task_id: int) -> Response:
    try:
        repo.delete(task_id)
    except TaskNotFoundError:
        raise HTTPException(status_code=404, detail="Tarefa não encontrada") from None
    return Response(status_code=status.HTTP_204_NO_CONTENT)
