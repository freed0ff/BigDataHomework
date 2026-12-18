-- 1. Рейсы за конкретный день с сортировкой по времени вылета
SELECT flight_id, flight_no, departure_airport, arrival_airport, scheduled_departure, status
FROM flights
WHERE scheduled_departure >= '2017-08-15 00:00:00+03'
  AND scheduled_departure <  '2017-08-16 00:00:00+03'
ORDER BY scheduled_departure ASC;

-- 2. Отменённые рейсы с конца августа 2017 (от новых к старым)
SELECT flight_no, departure_airport, arrival_airport, scheduled_departure
FROM flights
WHERE status = 'Cancelled'
  AND scheduled_departure >= '2017-08-25'
ORDER BY scheduled_departure DESC;

-- 3. Топ-20 рейсов с наибольшей задержкой вылета
SELECT flight_id, flight_no, scheduled_departure, actual_departure,
       (actual_departure - scheduled_departure) AS delay
FROM flights
WHERE actual_departure IS NOT NULL
  AND actual_departure > scheduled_departure
ORDER BY delay DESC
LIMIT 20;

-- 4. Количество рейсов по статусам
SELECT status, COUNT(*) AS flights_count
FROM flights
GROUP BY status
ORDER BY flights_count DESC;

-- 5. Выручка и число билетов по классам обслуживания
SELECT fare_conditions, COUNT(*) AS tickets_sold, SUM(amount) AS total_revenue
FROM ticket_flights
GROUP BY fare_conditions
ORDER BY total_revenue DESC;

-- 6. Города с более чем одним аэропортом
SELECT city, COUNT(*) AS airports_count
FROM airports
GROUP BY city
HAVING COUNT(*) > 1
ORDER BY airports_count DESC;

-- 7. INNER JOIN: рейсы и город вылета
SELECT f.flight_no, f.scheduled_departure, a.city AS departure_city
FROM flights f
INNER JOIN airports a ON f.departure_airport = a.airport_code
LIMIT 20;

-- 8. LEFT JOIN: все рейсы и выручка (включая рейсы без продаж)
SELECT f.flight_id, f.flight_no, COALESCE(SUM(tf.amount), 0) AS revenue
FROM flights f
LEFT JOIN ticket_flights tf ON f.flight_id = tf.flight_id
GROUP BY f.flight_id, f.flight_no
LIMIT 20;

-- 9. RIGHT JOIN: все аэропорты и количество вылетов
SELECT a.airport_code, a.airport_name, COUNT(f.flight_id) AS departures_count
FROM flights f
RIGHT JOIN airports a ON f.departure_airport = a.airport_code
GROUP BY a.airport_code, a.airport_name
ORDER BY departures_count DESC;

-- 10. FULL OUTER JOIN: сверка билетов и посадочных талонов
SELECT t.ticket_no, b.boarding_no, b.seat_no
FROM tickets t
FULL OUTER JOIN boarding_passes b ON t.ticket_no = b.ticket_no
LIMIT 20;