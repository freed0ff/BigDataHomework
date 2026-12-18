-- 02_constraint_violations.sql
-- Демонстрация 5 нарушений ограничений целостности с перехватом ошибок

-- 1. Нарушение CHECK
DO $$
BEGIN
    INSERT INTO time_logs (task_id, employee_id, hours_spent, work_date, comment_text)
    VALUES (8, 1, -4.0, '2024-02-01', 'Отрицательные часы');
EXCEPTION
    WHEN check_violation THEN
        RAISE NOTICE 'Бизнес-ошибка: нельзя списать отрицательное или нулевое время на задачу. Текст ошибки: %', SQLERRM;
END;
$$;

-- 2. Нарушение FOREIGN KEY
DO $$
BEGIN
    INSERT INTO time_logs (task_id, employee_id, hours_spent, work_date, comment_text)
    VALUES (999999, 1, 2.5, '2024-02-01', 'Несуществующая задача');
EXCEPTION
    WHEN foreign_key_violation THEN
        RAISE NOTICE 'Бизнес-ошибка: нельзя залогировать время для несуществующей задачи. Текст ошибки: %', SQLERRM;
END;
$$;

-- 3. Нарушение UNIQUE
DO $$
BEGIN
    INSERT INTO tags (name) VALUES ('бэкенд');
EXCEPTION
    WHEN unique_violation THEN
        RAISE NOTICE 'Бизнес-ошибка: тег с таким названием уже существует, дубликаты запрещены. Текст ошибки: %', SQLERRM;
END;
$$;

-- 4. Нарушение NOT NULL
DO $$
BEGIN
    INSERT INTO task_comments (task_id, author_id, body)
    VALUES (8, 1, NULL);
EXCEPTION
    WHEN not_null_violation THEN
        RAISE NOTICE 'Бизнес-ошибка: нельзя сохранить комментарий без текста. Текст ошибки: %', SQLERRM;
END;
$$;

-- 5. Нарушение PRIMARY KEY
DO $$
BEGIN
    INSERT INTO task_tags (task_id, tag_id) VALUES (8, 1);
EXCEPTION
    WHEN unique_violation THEN
        RAISE NOTICE 'Бизнес-ошибка: этот тег уже привязан к задаче, повторное назначение запрещено. Текст ошибки: %', SQLERRM;
END;
$$;
