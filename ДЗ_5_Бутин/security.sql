CREATE ROLE bank_manager;
CREATE ROLE agro_analyst;

REVOKE ALL ON DATABASE demo FROM PUBLIC;
REVOKE ALL ON SCHEMA bookings FROM PUBLIC;

GRANT CONNECT ON DATABASE demo TO bank_manager, agro_analyst;
GRANT USAGE ON SCHEMA bookings TO bank_manager, agro_analyst;

GRANT SELECT ON bookings.tickets TO bank_manager;

GRANT SELECT (ticket_no, book_ref, passenger_id)
  ON bookings.tickets TO agro_analyst;