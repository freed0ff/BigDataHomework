\timing on
SET timezone = 'Europe/Moscow';

-- 1. Выполненные рейсы из Москвы за август 2017
EXPLAIN (ANALYZE, BUFFERS)
SELECT f.flight_no, f.departure_airport, f.actual_departure
FROM flights f
JOIN airports a ON a.airport_code = f.departure_airport
WHERE f.status = 'Arrived'
  AND a.city = 'Moscow'
  AND f.actual_departure >= TIMESTAMPTZ '2017-08-01 00:00:00+03'
  AND f.actual_departure <  TIMESTAMPTZ '2017-09-01 00:00:00+03'
ORDER BY f.actual_departure ASC;

-- 2. Опоздание прибытия > 2 часов
EXPLAIN (ANALYZE, BUFFERS)
SELECT
  flight_no,
  scheduled_arrival,
  actual_arrival,
  ROUND(EXTRACT(EPOCH FROM (actual_arrival - scheduled_arrival)) / 60.0, 2) AS delay_minutes
FROM flights
WHERE actual_arrival IS NOT NULL
  AND (actual_arrival - scheduled_arrival) > INTERVAL '2 hours'
ORDER BY delay_minutes DESC;

-- 3. Рейсы PG0400–PG0499 (status = 'Arrived')
EXPLAIN (ANALYZE, BUFFERS)
SELECT flight_no, COUNT(*) AS arrived_count
FROM flights
WHERE status = 'Arrived'
  AND flight_no ~ '^PG04[0-9]{2}$'
GROUP BY flight_no
ORDER BY flight_no;

-- 4. Аэропорты вылета (> 500 рейсов) и среднее опоздание прибытия
EXPLAIN (ANALYZE, BUFFERS)
SELECT
  departure_airport,
  COUNT(*) AS flights_count,
  ROUND(
    AVG(EXTRACT(EPOCH FROM (actual_arrival - scheduled_arrival)) / 60.0)
    FILTER (WHERE actual_arrival IS NOT NULL),
    2
  ) AS avg_arrival_delay_minutes
FROM flights
GROUP BY departure_airport
HAVING COUNT(*) > 500
ORDER BY avg_arrival_delay_minutes DESC NULLS LAST;

-- 5. Топ-10 самых дорогих билетов
EXPLAIN (ANALYZE, BUFFERS)
SELECT
  t.passenger_name,
  tf.amount,
  f.flight_no,
  dep.city AS departure_city,
  arr.city AS arrival_city
FROM ticket_flights tf
JOIN tickets t ON t.ticket_no = tf.ticket_no
JOIN flights f ON f.flight_id = tf.flight_id
JOIN airports dep ON dep.airport_code = f.departure_airport
JOIN airports arr ON arr.airport_code = f.arrival_airport
ORDER BY tf.amount DESC
LIMIT 10;

-- 6. Все аэропорты и число вылетающих рейсов (включая 0)
EXPLAIN (ANALYZE, BUFFERS)
SELECT
  a.airport_code,
  a.airport_name,
  COUNT(f.flight_id) AS departures_count
FROM airports a
LEFT JOIN flights f ON f.departure_airport = a.airport_code
GROUP BY a.airport_code, a.airport_name
ORDER BY departures_count DESC, a.airport_code;

-- 7. Топ-5 пассажиров по суммарным тратам
EXPLAIN (ANALYZE, BUFFERS)
SELECT
  t.passenger_id,
  t.passenger_name,
  COUNT(tf.flight_id) AS flights_count,
  SUM(tf.amount) AS total_spent
FROM tickets t
JOIN ticket_flights tf ON tf.ticket_no = t.ticket_no
GROUP BY t.passenger_id, t.passenger_name
ORDER BY total_spent DESC
LIMIT 5;

-- 8. ROLLUP + HAVING
EXPLAIN (ANALYZE, BUFFERS)
SELECT
  DATE_TRUNC('month', b.book_date) AS month_start,
  SUM(b.total_amount) AS revenue
FROM bookings b
WHERE b.book_date >= TIMESTAMPTZ '2017-01-01 00:00:00+00'
  AND b.book_date <  TIMESTAMPTZ '2018-01-01 00:00:00+00'
GROUP BY ROLLUP (DATE_TRUNC('month', b.book_date))
HAVING SUM(b.total_amount) > 10000000000
   OR GROUPING(DATE_TRUNC('month', b.book_date)) = 1
ORDER BY month_start NULLS LAST;

-- 9a. LEFT JOIN с условием в ON
EXPLAIN (ANALYZE, BUFFERS)
SELECT
  a.airport_code,
  a.airport_name,
  COUNT(f.flight_id) AS arrived_flights_count
FROM airports a
LEFT JOIN flights f
  ON f.arrival_airport = a.airport_code
 AND f.status = 'Arrived'
GROUP BY a.airport_code, a.airport_name
ORDER BY arrived_flights_count DESC, a.airport_code;

-- 9b. Контрольный запуск с условием в WHERE (ошибка)
SELECT
  a.airport_code,
  a.airport_name,
  COUNT(f.flight_id) AS arrived_flights_count
FROM airports a
LEFT JOIN flights f
  ON f.arrival_airport = a.airport_code
WHERE f.status = 'Arrived'
GROUP BY a.airport_code, a.airport_name
ORDER BY arrived_flights_count DESC, a.airport_code;

-- 10a. Неоптимизированный (EXTRACT)
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM flights
WHERE status = 'Arrived'
  AND actual_departure >= TIMESTAMPTZ '2017-08-01 00:00:00+00'
  AND actual_departure <  TIMESTAMPTZ '2017-09-01 00:00:00+00'
  AND EXTRACT(DOW FROM actual_departure) IN (0, 6);

-- 10b. Оптимизированный (диапазоны дат)
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM flights
WHERE status = 'Arrived'
  AND (
       (actual_departure >= '2017-08-05 00:00:00+00' AND actual_departure < '2017-08-07 00:00:00+00')
    OR (actual_departure >= '2017-08-12 00:00:00+00' AND actual_departure < '2017-08-14 00:00:00+00')
    OR (actual_departure >= '2017-08-19 00:00:00+00' AND actual_departure < '2017-08-21 00:00:00+00')
    OR (actual_departure >= '2017-08-26 00:00:00+00' AND actual_departure < '2017-08-28 00:00:00+00')
  );

-- 11a. NOT IN
EXPLAIN (ANALYZE, BUFFERS)
SELECT f.flight_id, f.flight_no
FROM flights f
WHERE f.flight_id NOT IN (
  SELECT tf.flight_id
  FROM ticket_flights tf
  WHERE tf.fare_conditions = 'Business'
);

-- 11b. NOT EXISTS
EXPLAIN (ANALYZE, BUFFERS)
SELECT f.flight_id, f.flight_no
FROM flights f
WHERE NOT EXISTS (
  SELECT 1
  FROM ticket_flights tf
  WHERE tf.flight_id = f.flight_id
    AND tf.fare_conditions = 'Business'
);

-- 12a. До индекса
EXPLAIN (ANALYZE, BUFFERS)
SELECT status, COUNT(*)
FROM flights
GROUP BY status;

-- 12b. Индекс + VACUUM + после индекса
CREATE INDEX IF NOT EXISTS idx_flights_status ON flights(status);
VACUUM flights;

EXPLAIN (ANALYZE, BUFFERS)
SELECT status, COUNT(*)
FROM flights
GROUP BY status;