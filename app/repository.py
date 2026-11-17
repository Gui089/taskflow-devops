from datetime import UTC, datetime
from threading import Lock

from app.models import Task, TaskCreate, TaskStatus, TaskUpdate

# Transições permitidas: uma tarefa concluída não volta para "todo".
ALLOWED_TRANSITIONS = {
    TaskStatus.TODO: {TaskStatus.DOING, TaskStatus.DONE},
    TaskStatus.DOING: {TaskStatus.TODO, TaskStatus.DONE},
    TaskStatus.DONE: {TaskStatus.DOING},
}


class TaskNotFoundError(Exception):
    pass


class InvalidTransitionError(Exception):
    pass


class TaskRepository:
    def __init__(self) -> None:
        self._tasks: dict[int, Task] = {}
        self._next_id = 1
        self._lock = Lock()

    def list(self, status: TaskStatus | None = None) -> list[Task]:
        tasks = list(self._tasks.values())
        if status is not None:
            tasks = [t for t in tasks if t.status == status]
        return tasks

    def get(self, task_id: int) -> Task:
        try:
            return self._tasks[task_id]
        except KeyError as exc:
            raise TaskNotFoundError(task_id) from exc

    def create(self, data: TaskCreate) -> Task:
        with self._lock:
            task = Task(
                id=self._next_id,
                title=data.title,
                description=data.description,
                status=TaskStatus.TODO,
                created_at=datetime.now(UTC),
            )
            self._tasks[task.id] = task
            self._next_id += 1
            return task

    def update(self, task_id: int, data: TaskUpdate) -> Task:
        task = self.get(task_id)
        changes = data.model_dump(exclude_unset=True, exclude_none=True)
        new_status = changes.get("status")
        if new_status is not None and new_status != task.status:
            if new_status not in ALLOWED_TRANSITIONS[task.status]:
                raise InvalidTransitionError(f"{task.status.value} -> {new_status.value}")
        updated = task.model_copy(update=changes)
        self._tasks[task_id] = updated
        return updated

    def delete(self, task_id: int) -> None:
        self.get(task_id)
        del self._tasks[task_id]
