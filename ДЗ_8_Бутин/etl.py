import os
from typing import Any

import numpy as np
import pandas as pd
from sqlalchemy import Column, Integer, MetaData, String, Table, create_engine, insert
from sqlalchemy.exc import OperationalError, SQLAlchemyError


DEFAULT_DB_URL = "postgresql+psycopg://postgres:postgres@localhost:5432/demo"
AIRPORTS = ["DME", "SVO", "LED"]
NUM_RECORDS = 10_000
OUTPUT_CSV = "flights_dme_long_summary.csv"


def generate_synthetic_flights(n: int = NUM_RECORDS, seed: int = 42) -> pd.DataFrame:
    """Генерирует синтетический DataFrame с данными о рейсах."""
    rng = np.random.default_rng(seed)
    return pd.DataFrame(
        {
            "flight_id": np.arange(1, n + 1, dtype=int),
            "airport_code": rng.choice(AIRPORTS, size=n),
            "distance": rng.integers(100, 5001, size=n),
        }
    )


def build_metadata() -> tuple[MetaData, Table]:
    """Описывает схему таблицы flights_synth через SQLAlchemy Core."""
    metadata = MetaData()
    flights_synth = Table(
        "flights_synth",
        metadata,
        Column("flight_id", Integer, primary_key=True),
        Column("airport_code", String(8), nullable=False),
        Column("distance", Integer, nullable=False),
    )
    return metadata, flights_synth


def run_etl(db_url: str = DEFAULT_DB_URL, output_csv: str = OUTPUT_CSV) -> pd.DataFrame:
    """Выполняет полный мини-ETL цикл: генерация -> загрузка -> выгрузка -> агрегация."""
    df_synth = generate_synthetic_flights()
    metadata, flights_synth = build_metadata()

    engine = create_engine(db_url, future=True)

    # 1. Создание таблицы и загрузка через SQLAlchemy Core (executemany со списком словарей)
    records: list[dict[str, Any]] = df_synth.to_dict(orient="records")
    try:
        with engine.connect() as conn:
            metadata.create_all(conn)
            conn.execute(flights_synth.delete())
            conn.execute(insert(flights_synth), records)
            conn.commit()
    except OperationalError as exc:
        raise RuntimeError(f"Ошибка подключения к PostgreSQL при загрузке: {exc}") from exc
    except SQLAlchemyError as exc:
        raise RuntimeError(f"Ошибка SQLAlchemy при загрузке данных: {exc}") from exc

    # 2. Выгрузка через pandas.read_sql()
    try:
        with engine.connect() as conn:
            df_loaded = pd.read_sql("SELECT * FROM flights_synth", conn)
    except OperationalError as exc:
        raise RuntimeError(f"Ошибка подключения к PostgreSQL при чтении: {exc}") from exc
    except SQLAlchemyError as exc:
        raise RuntimeError(f"Ошибка SQLAlchemy при чтении данных: {exc}") from exc

    # 3. Маппинг категории дистанции через np.select и фильтрация
    conditions = [
        df_loaded["distance"] < 1000,
        (df_loaded["distance"] >= 1000) & (df_loaded["distance"] <= 3000),
        df_loaded["distance"] > 3000,
    ]
    choices = ["short", "medium", "long"]
    df_loaded["flight_type"] = np.select(conditions, choices, default="unknown")

    df_filtered = df_loaded[
        (df_loaded["flight_type"] == "long") & (df_loaded["airport_code"] == "DME")
    ]

    # 4. Агрегация в pandas и сохранение в CSV
    summary = (
        df_filtered.groupby("airport_code", as_index=False)
        .agg(
            avg_distance=("distance", "mean"),
            flights_count=("flight_id", "count"),
        )
    )
    summary.to_csv(output_csv, index=False)
    return summary


if __name__ == "__main__":
    db_url = os.getenv("DATABASE_URL", DEFAULT_DB_URL)
    result = run_etl(db_url=db_url, output_csv=OUTPUT_CSV)
    print(result.to_string(index=False))