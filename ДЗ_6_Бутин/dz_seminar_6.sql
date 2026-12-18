-- Домашнее задание №6: Индексы в PostgreSQL (статистика, EXPLAIN, Sargability, частичные индексы)
-- База данных: demo (схема bookings)

\timing on
SET search_path TO bookings, public;

-- =========================================================
-- 1. Исследование статистики (pg_stats) для boarding_passes
-- =========================================================
SELECT attname, n_distinct, null_frac, most_common_vals, most_common_freqs
FROM pg_stats
WHERE tablename = 'boarding_passes'
ORDER BY attname;

-- =========================================================
-- 2. Sargability (оптимизация предикатов)
-- =========================================================

-- 2.1. Неоптимизированный запрос (EXTRACT ломает sargability)
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM bookings.flights
WHERE status = 'Arrived'
  AND scheduled_departure >= TIMESTAMPTZ '2017-08-01 00:00:00+00'
  AND scheduled_departure <  TIMESTAMPTZ '2017-09-01 00:00:00+00'
  AND EXTRACT(DOW FROM scheduled_departure) IN (0, 6);

-- 2.2. Оптимизированный запрос до создания индекса (жёсткие диапазоны дат)
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM bookings.flights
WHERE status = 'Arrived'
  AND (
       (scheduled_departure >= TIMESTAMPTZ '2017-08-05 00:00:00+00' AND scheduled_departure < TIMESTAMPTZ '2017-08-07 00:00:00+00')
    OR (scheduled_departure >= TIMESTAMPTZ '2017-08-12 00:00:00+00' AND scheduled_departure < TIMESTAMPTZ '2017-08-14 00:00:00+00')
    OR (scheduled_departure >= TIMESTAMPTZ '2017-08-19 00:00:00+00' AND scheduled_departure < TIMESTAMPTZ '2017-08-21 00:00:00+00')
    OR (scheduled_departure >= TIMESTAMPTZ '2017-08-26 00:00:00+00' AND scheduled_departure < TIMESTAMPTZ '2017-08-28 00:00:00+00')
  );

-- 2.3. Создание частичного индекса для оптимизированного запроса и повторный замер
CREATE INDEX IF NOT EXISTS idx_flights_sched_dep_arrived
  ON bookings.flights (scheduled_departure)
  WHERE status = 'Arrived';

ANALYZE bookings.flights;

EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM bookings.flights
WHERE status = 'Arrived'
  AND (
       (scheduled_departure >= TIMESTAMPTZ '2017-08-05 00:00:00+00' AND scheduled_departure < TIMESTAMPTZ '2017-08-07 00:00:00+00')
    OR (scheduled_departure >= TIMESTAMPTZ '2017-08-12 00:00:00+00' AND scheduled_departure < TIMESTAMPTZ '2017-08-14 00:00:00+00')
    OR (scheduled_departure >= TIMESTAMPTZ '2017-08-19 00:00:00+00' AND scheduled_departure < TIMESTAMPTZ '2017-08-21 00:00:00+00')
    OR (scheduled_departure >= TIMESTAMPTZ '2017-08-26 00:00:00+00' AND scheduled_departure < TIMESTAMPTZ '2017-08-28 00:00:00+00')
  );

-- =========================================================
-- 3. Частичные индексы (Partial Indexes)
-- =========================================================

-- 3.1. Анализ fare_conditions
SELECT attname, n_distinct, null_frac, most_common_vals, most_common_freqs
FROM pg_stats
WHERE tablename = 'ticket_flights'
  AND attname = 'fare_conditions';

SELECT fare_conditions, COUNT(*) AS cnt
FROM bookings.ticket_flights
GROUP BY fare_conditions
ORDER BY cnt DESC;

-- 3.2. Запрос и план ДО создания частичного индекса
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM bookings.ticket_flights
WHERE fare_conditions = 'Business'
  AND amount > 50000;

-- 3.3. Создание частичного индекса и план ПОСЛЕ
CREATE INDEX IF NOT EXISTS idx_ticket_flights_business_amount
  ON bookings.ticket_flights (amount)
  WHERE fare_conditions = 'Business';

ANALYZE bookings.ticket_flights;

EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM bookings.ticket_flights
WHERE fare_conditions = 'Business'
  AND amount > 50000;
