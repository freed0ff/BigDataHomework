import os
import threading
import time
from typing import Callable

from sqlalchemy import create_engine, text
from sqlalchemy.exc import OperationalError

DEFAULT_DATABASE_URL = (
    "postgresql+psycopg://postgres:postgres@localhost:5432/demo"
)


def get_engine(database_url: str | None = None):
    url = database_url or os.getenv("DATABASE_URL", DEFAULT_DATABASE_URL)
    return create_engine(url, future=True)


def setup_schema(engine) -> None:
    """Создаёт таблицу seminar_tickets и сбрасывает билет id=1 в свободное состояние."""
    with engine.begin() as conn:
        conn.execute(
            text(
                """
                CREATE TABLE IF NOT EXISTS seminar_tickets (
                    id INT PRIMARY KEY,
                    status TEXT NOT NULL,
                    version INT NOT NULL DEFAULT 0
                )
                """
            )
        )
        conn.execute(
            text(
                """
                INSERT INTO seminar_tickets (id, status, version)
                VALUES (1, 'free', 0)
                ON CONFLICT (id) DO UPDATE
                SET status = EXCLUDED.status,
                    version = EXCLUDED.version
                """
            )
        )


def book_ticket_pessimistic(
    ticket_id: int,
    user_name: str,
    engine=None,
    isolation_level: str | None = None,
) -> str:
    """Пессимистичное бронирование с SELECT ... FOR UPDATE и lock_timeout = '2s'."""
    eng = engine or get_engine()
    connect_args = {}
    if isolation_level:
        eng = eng.execution_options(isolation_level=isolation_level)

    try:
        with eng.begin() as conn:
            conn.execute(text("SET LOCAL lock_timeout = '2s'"))
            row = conn.execute(
                text(
                    """
                    SELECT status, version
                    FROM seminar_tickets
                    WHERE id = :id
                    FOR UPDATE
                    """
                ),
                {"id": ticket_id},
            ).fetchone()

            if row is None:
                return f"[{user_name}] билет {ticket_id} не найден"

            if row.status != "free":
                return f"[{user_name}] уже занят (текущий статус: {row.status})"

            # Имитация короткой обработки перед записью
            time.sleep(0.05)

            conn.execute(
                text(
                    """
                    UPDATE seminar_tickets
                    SET status = :status,
                        version = version + 1
                    WHERE id = :id
                    """
                ),
                {"id": ticket_id, "status": f"booked_by_{user_name}"},
            )
            return f"[{user_name}] успешно забронировал билет {ticket_id} (pessimistic)"

    except OperationalError as exc:
        msg = str(exc).lower()
        if "lock timeout" in msg or "canceling statement due to lock timeout" in msg:
            return f"[{user_name}] таймаут ожидания блокировки (lock_timeout)"
        if "deadlock detected" in msg:
            return f"[{user_name}] обнаружен deadlock, транзакция отменена"
        if "serialization failure" in msg or "could not serialize access" in msg:
            return f"[{user_name}] конфликт сериализации (serialization failure)"
        return f"[{user_name}] ошибка БД: {exc}"


def book_ticket_optimistic(
    ticket_id: int,
    user_name: str,
    engine=None,
    max_retries: int = 3,
    isolation_level: str | None = None,
) -> str:
    """Оптимистичное бронирование по полю version (до 3 попыток)."""
    eng = engine or get_engine()
    if isolation_level:
        eng = eng.execution_options(isolation_level=isolation_level)

    for attempt in range(1, max_retries + 1):
        try:
            with eng.begin() as conn:
                row = conn.execute(
                    text(
                        """
                        SELECT status, version
                        FROM seminar_tickets
                        WHERE id = :id
                        """
                    ),
                    {"id": ticket_id},
                ).fetchone()

                if row is None:
                    return f"[{user_name}] билет {ticket_id} не найден"

                if row.status != "free":
                    return f"[{user_name}] уже занят (текущий статус: {row.status})"

                # Имитация конкурентного окна между чтением и обновлением
                time.sleep(0.05)

                result = conn.execute(
                    text(
                        """
                        UPDATE seminar_tickets
                        SET status = :status,
                            version = version + 1
                        WHERE id = :id
                          AND version = :old_version
                        """
                    ),
                    {
                        "id": ticket_id,
                        "status": f"booked_by_{user_name}",
                        "old_version": row.version,
                    },
                )

                if result.rowcount == 1:
                    return (
                        f"[{user_name}] успешно забронировал билет {ticket_id} "
                        f"(optimistic, попытка {attempt})"
                    )

            print(
                f"[{user_name}] конфликт версии на попытке {attempt}/{max_retries}, повтор..."
            )
            time.sleep(0.02 * attempt)

        except OperationalError as exc:
            msg = str(exc).lower()
            if "serialization failure" in msg or "could not serialize access" in msg:
                print(
                    f"[{user_name}] serialization failure на попытке {attempt}/{max_retries}, повтор..."
                )
                time.sleep(0.02 * attempt)
                continue
            return f"[{user_name}] ошибка БД: {exc}"

    return f"[{user_name}] не удалось забронировать после {max_retries} попыток (конфликт)"


def run_concurrency_test(
    strategy: str = "pessimistic",
    ticket_id: int = 1,
    num_threads: int = 5,
    isolation_level: str | None = None,
) -> None:
    """Запускает num_threads потоков для одновременного бронирования."""
    engine = get_engine()
    setup_schema(engine)

    if strategy == "pessimistic":
        worker: Callable[[int, str], str] = lambda tid, user: book_ticket_pessimistic(
            tid, user, engine=engine, isolation_level=isolation_level
        )
    elif strategy == "optimistic":
        worker = lambda tid, user: book_ticket_optimistic(
            tid, user, engine=engine, isolation_level=isolation_level
        )
    else:
        raise ValueError(f"Неизвестная стратегия: {strategy}")

    results: list[str] = []
    lock = threading.Lock()
    barrier = threading.Barrier(num_threads)

    def thread_task(idx: int) -> None:
        user_name = f"user_{idx}"
        barrier.wait()
        outcome = worker(ticket_id, user_name)
        with lock:
            results.append(outcome)

    threads = [
        threading.Thread(target=thread_task, args=(i + 1,))
        for i in range(num_threads)
    ]

    start = time.perf_counter()
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    elapsed = time.perf_counter() - start

    print(f"\n=== Стратегия: {strategy} | Уровень: {isolation_level or 'default'} ===")
    for line in results:
        print(line)

    with engine.connect() as conn:
        state = conn.execute(
            text("SELECT id, status, version FROM seminar_tickets WHERE id = :id"),
            {"id": ticket_id},
        ).fetchone()
    print(f"Итоговое состояние в БД: {dict(state._mapping)} | Время: {elapsed:.3f}s")


if __name__ == "__main__":
    mode = os.getenv("BOOKING_STRATEGY", "both")
    iso = os.getenv("PG_ISOLATION_LEVEL") or None

    if mode in ("pessimistic", "both"):
        run_concurrency_test("pessimistic", isolation_level=iso)
    if mode in ("optimistic", "both"):
        run_concurrency_test("optimistic", isolation_level=iso)