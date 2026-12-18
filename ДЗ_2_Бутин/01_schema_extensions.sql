-- 01_schema_extensions.sql
-- Дополнение схемы БД (домен: Project Management)

-- 1. Таблица учёта фактического времени по задачам
CREATE TABLE IF NOT EXISTS time_logs (
    id           BIGSERIAL PRIMARY KEY,
    task_id      BIGINT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    employee_id  BIGINT NOT NULL REFERENCES employees(id) ON DELETE RESTRICT,
    hours_spent  NUMERIC(6, 2) NOT NULL CHECK (hours_spent > 0 AND hours_spent <= 24),
    work_date    DATE NOT NULL DEFAULT CURRENT_DATE,
    comment_text TEXT,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. Таблица комментариев к задачам
CREATE TABLE IF NOT EXISTS task_comments (
    id           BIGSERIAL PRIMARY KEY,
    task_id      BIGINT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    author_id    BIGINT NOT NULL REFERENCES employees(id) ON DELETE RESTRICT,
    body         TEXT NOT NULL CHECK (length(trim(body)) > 0),
    is_resolved  BOOLEAN NOT NULL DEFAULT FALSE,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at   TIMESTAMPTZ
);

-- Ограничения уникальности для существующих таблиц (если ещё не заданы в ДЗ №1)
ALTER TABLE employees
    ADD CONSTRAINT uq_employees_email UNIQUE (email);

ALTER TABLE tags
    ADD CONSTRAINT uq_tags_name UNIQUE (name);

-- Индексы под частые запросы (фильтры по проекту, исполнителю, датам и тегам)
CREATE INDEX IF NOT EXISTS idx_tasks_project_status
    ON tasks (project_id, status);

CREATE INDEX IF NOT EXISTS idx_tasks_assignee_status
    ON tasks (assignee_id, status);

CREATE INDEX IF NOT EXISTS idx_time_logs_task_date
    ON time_logs (task_id, work_date DESC);

CREATE INDEX IF NOT EXISTS idx_time_logs_employee_date
    ON time_logs (employee_id, work_date DESC);

CREATE INDEX IF NOT EXISTS idx_task_comments_task_created
    ON task_comments (task_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_task_tags_tag_id
    ON task_tags (tag_id);
