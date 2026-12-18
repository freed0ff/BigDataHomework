# Домашнее задание №2 (Project Management)

## Часть 1. Дополнение схемы и M:N

В схему добавлены две новые таблицы:
- `time_logs` — учёт фактически затраченного времени по задачам и сотрудникам;
- `task_comments` — комментарии к задачам.

Полный SQL-код создания таблиц, ограничений и индексов находится в файле `01_schema_extensions.sql`.

### Реализация M:N и эффект `DROP ... CASCADE`
- **Реализация M:N:** связующая таблица `task_tags (task_id, tag_id)` с составным первичным ключом `(task_id, tag_id)` и внешними ключами на `tasks` и `tags`. Это нормализованный вариант (3NF), который исключает дублирование связей и позволяет эффективно искать задачи по тегу.
- **Что произойдёт при `DROP TABLE tasks CASCADE;`:** PostgreSQL удалит таблицу `tasks` и автоматически удалит все зависимые объекты — внешние ключи в `task_tags`, `time_logs`, `task_comments`, а также связанные индексы, представления и триггеры. Сами таблицы `employees` и `tags` сохранятся, но связи с задачами будут удалены.

---

## Часть 2. Демонстрация нарушений ограничений

Скрипт с 5 блоками `DO $$ ... EXCEPTION ... END $$` (по одному на каждый тип ограничения) находится в файле `02_constraint_violations.sql`.

---

## Часть 3. Документирование нарушений

| № | Ограничение | Выполняемый запрос (SQL) | Сообщение СУБД | Понятное сообщение для пользователя | Как исправить |
|---|---|---|---|---|---|
| 1 | `CHECK` | `INSERT INTO time_logs (task_id, employee_id, hours_spent, work_date, comment_text) VALUES (8, 1, -4.0, '2024-02-01', ...)` | `new row for relation "time_logs" violates check constraint ...` | Нельзя списать отрицательное или нулевое время на задачу | Указать `hours_spent` в диапазоне `(0; 24]` |
| 2 | `FOREIGN KEY` | `INSERT INTO time_logs (task_id, employee_id, hours_spent, work_date, comment_text) VALUES (999999, 1, 2.5, ...)` | `insert or update on table "time_logs" violates foreign key constraint ...` | Нельзя залогировать время для несуществующей задачи | Выбрать существующий `id` задачи из `tasks` |
| 3 | `UNIQUE` | `INSERT INTO tags (name) VALUES ('бэкенд')` | `duplicate key value violates unique constraint "uq_tags_name"` | Тег с таким названием уже существует, дубликаты запрещены | Использовать существующий тег или задать новое имя |
| 4 | `NOT NULL` | `INSERT INTO task_comments (task_id, author_id, body) VALUES (8, 1, NULL)` | `null value in column "body" of relation "task_comments" violates not-null constraint` | Нельзя сохранить комментарий без текста | Передать непустой текст в `body` |
| 5 | `PRIMARY KEY` | `INSERT INTO task_tags (task_id, tag_id) VALUES (8, 1)` | `duplicate key value violates unique constraint "task_tags_pkey"` | Этот тег уже привязан к задаче, повторное назначение запрещено | Не дублировать пару `(task_id, tag_id)` или удалить старую связь |

### Краткие выводы
- Ограничения и составные индексы защищают целостность данных при загрузке CSV и ускоряют выборки по проектам, исполнителям, датам и тегам.
- Перед сдачей рекомендуется выполнить `EXPLAIN (ANALYZE, BUFFERS)` на типовых запросах из ДЗ №1, чтобы убедиться в отсутствии лишних `Seq Scan`.
