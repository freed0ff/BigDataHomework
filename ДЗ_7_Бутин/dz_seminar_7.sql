-- Домашнее задание №7: Управление памятью, I/O и перекосы индексов
-- База данных: demo (схема bookings в демо-дампе PostgreSQL)

\timing on
SET search_path TO bookings, public;

-- =========================================================
-- 1. Pre-flight Checklist
-- =========================================================
SELECT relname, last_analyze, last_autoanalyze, n_mod_since_analyze
FROM pg_stat_user_tables
WHERE relname = 'flights';

-- При необходимости обновить статистику:
-- ANALYZE bookings.flights;

-- =========================================================
-- 2. Анализ кэша и прогрев (pg_prewarm)
-- =========================================================

-- 2.1. JOIN до прогрева (холодный / текущий кэш)
EXPLAIN (ANALYZE, BUFFERS)
SELECT f.flight_id, f.flight_no, tf.ticket_no, tf.amount
FROM bookings.flights f
JOIN bookings.ticket_flights tf ON f.flight_id = tf.flight_id
WHERE f.scheduled_departure >= TIMESTAMPTZ '2017-08-01 00:00:00+00'
  AND f.scheduled_departure <  TIMESTAMPTZ '2017-09-01 00:00:00+00';

-- 2.2. Расширение и прогрев таблиц
CREATE EXTENSION IF NOT EXISTS pg_prewarm;
SELECT pg_prewarm('bookings.flights');
SELECT pg_prewarm('bookings.ticket_flights');

-- 2.3. Повторный JOIN после прогрева
EXPLAIN (ANALYZE, BUFFERS)
SELECT f.flight_id, f.flight_no, tf.ticket_no, tf.amount
FROM bookings.flights f
JOIN bookings.ticket_flights tf ON f.flight_id = tf.flight_id
WHERE f.scheduled_departure >= TIMESTAMPTZ '2017-08-01 00:00:00+00'
  AND f.scheduled_departure <  TIMESTAMPTZ '2017-09-01 00:00:00+00';

-- =========================================================
-- 3. Исследование work_mem
-- =========================================================

-- 3.1. Сортировка с текущим work_mem
EXPLAIN (ANALYZE, BUFFERS)
SELECT flight_id, amount
FROM bookings.ticket_flights
ORDER BY amount DESC;

-- 3.2. Увеличиваем work_mem до 256MB и повторяем замер
SET work_mem = '256MB';

EXPLAIN (ANALYZE, BUFFERS)
SELECT flight_id, amount
FROM bookings.ticket_flights
ORDER BY amount DESC;

RESET work_mem;

-- =========================================================
-- 4. Сравнение индексов (синтетический кейс)
-- =========================================================
CREATE TABLE IF NOT EXISTS test_skew (
    id SERIAL PRIMARY KEY,
    payload TEXT
);

INSERT INTO test_skew (payload)
SELECT 'payload_' || i
FROM generate_series(1, 100000) AS i;

CREATE INDEX IF NOT EXISTS idx_test_skew_btree ON test_skew(id);
CREATE INDEX IF NOT EXISTS idx_test_skew_brin  ON test_skew USING BRIN(id);

ANALYZE test_skew;

SELECT relname, pg_size_pretty(pg_relation_size(oid)) AS index_size
FROM pg_class
WHERE relname LIKE 'idx_test_skew_%'
ORDER BY relname;

-- =========================================================
-- 5. Диагностика pg_stat_statements
-- =========================================================
-- Важно: перед CREATE EXTENSION должно быть настроено
-- ALTER SYSTEM SET shared_preload_libraries = 'pg_stat_statements';
-- и выполнен перезапуск контейнера pg16_check.

CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
SELECT pg_stat_statements_reset();

-- Тяжёлый аналитический запрос для замера
SELECT f.flight_id, f.flight_no, tf.ticket_no, tf.amount
FROM bookings.flights f
JOIN bookings.ticket_flights tf ON f.flight_id = tf.flight_id
WHERE f.scheduled_departure >= TIMESTAMPTZ '2017-08-01 00:00:00+00'
  AND f.scheduled_departure <  TIMESTAMPTZ '2017-09-01 00:00:00+00';

SELECT query,
       calls,
       total_exec_time::numeric(10,2) AS total_ms,
       mean_exec_time::numeric(10,2)  AS avg_ms,
       shared_blks_read,
       temp_blks_written
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 10;
