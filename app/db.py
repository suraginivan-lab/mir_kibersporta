"""Подключение к базе: каждая операция выполняется в отдельной транзакции."""
from contextlib import contextmanager

import psycopg2
from psycopg2.extras import RealDictCursor

from .config import db_params


@contextmanager
def transaction():
    """Курсор внутри транзакции: commit при успехе, rollback при любой ошибке."""
    conn = psycopg2.connect(connect_timeout=5, **db_params())
    try:
        conn.set_client_encoding("UTF8")
        with conn:
            with conn.cursor(cursor_factory=RealDictCursor) as cur:
                yield cur
    finally:
        conn.close()
