"""Создаёт базу данных, схему и импортирует исходные данные из папки data.

    python db/init_db.py              # первичная установка
    python db/init_db.py --recreate   # удалить базу и создать заново
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

import openpyxl
import psycopg2
from psycopg2 import sql

from app.config import db_params


def rows(name):
    book = openpyxl.load_workbook(ROOT / "data" / f"{name}_import.xlsx", read_only=True, data_only=True)
    for row in list(book.active.iter_rows(values_only=True))[1:]:
        if any(value is not None for value in row):
            yield [value.strip() if isinstance(value, str) else value for value in row]
    book.close()


def create_database(params, recreate):
    name = params["dbname"]
    conn = psycopg2.connect(**{**params, "dbname": "postgres"})
    conn.autocommit = True
    with conn.cursor() as cur:
        if recreate:
            cur.execute(sql.SQL("DROP DATABASE IF EXISTS {}").format(sql.Identifier(name)))
        cur.execute("SELECT 1 FROM pg_database WHERE datname = %s", (name,))
        if not cur.fetchone():
            cur.execute(sql.SQL("CREATE DATABASE {} ENCODING 'UTF8' TEMPLATE template0").format(sql.Identifier(name)))
    conn.close()


def get_id(cur, table, cache, **values):
    """Возвращает id записи справочника, при необходимости создавая её."""
    key = (table, *values.values())
    if key not in cache:
        cur.execute(sql.SQL("INSERT INTO {} ({}) VALUES ({}) RETURNING id").format(
            sql.Identifier(table),
            sql.SQL(", ").join(map(sql.Identifier, values)),
            sql.SQL(", ").join(sql.Placeholder() * len(values))), list(values.values()))
        cache[key] = cur.fetchone()[0]
    return cache[key]


def import_data(cur):
    cache, users, models, items = {}, {}, {}, {}

    for last, first, middle, login, role in rows("Users"):
        role_id = get_id(cur, "roles", cache, name=role)
        users[" ".join(filter(None, (last, first, middle)))] = get_id(
            cur, "users", cache, login=login, last_name=last, first_name=first,
            middle_name=middle, role_id=role_id)

    for (color,) in rows("Variants"):
        get_id(cur, "variants", cache, name=color)

    for category, subcategory, image, name, maker, description, composition, price in rows("Products"):
        category_id = get_id(cur, "categories", cache, name=category)
        models[name, maker] = get_id(
            cur, "models", cache, name=name,
            manufacturer_id=get_id(cur, "manufacturers", cache, name=maker),
            subcategory_id=get_id(cur, "subcategories", cache, category_id=category_id, name=subcategory),
            image=image or None, description=description, composition=composition, base_price=price)

    for name, maker, color, quantity, price in rows("Stock_Items"):
        items[name, maker, color] = get_id(
            cur, "stock_items", cache, model_id=models[name, maker],
            variant_id=get_id(cur, "variants", cache, name=color),
            available_quantity=quantity, price=price)

    # Остатки в файле уже «доступные», поэтому исторические заказы их не уменьшают
    cur.execute("ALTER TABLE order_items DISABLE TRIGGER trg_order_items_stock")
    created = set()
    for number, date, fio, _category, name, maker, color, quantity, price in rows("Orders"):
        if number not in created:
            cur.execute("INSERT INTO orders (id, order_date, client_id) VALUES (%s, %s, %s)",
                        (number, date, users[fio]))
            created.add(number)
        cur.execute("INSERT INTO order_items VALUES (%s, %s, %s, %s)",
                    (number, items[name, maker, color], quantity, price))
    cur.execute("SET CONSTRAINTS ALL IMMEDIATE")
    cur.execute("ALTER TABLE order_items ENABLE TRIGGER trg_order_items_stock")
    cur.execute("SELECT setval(pg_get_serial_sequence('orders', 'id'), MAX(id)) FROM orders")


def main():
    params = db_params()
    try:
        create_database(params, "--recreate" in sys.argv)
        conn = psycopg2.connect(**params)
        conn.set_client_encoding("UTF8")
        with conn, conn.cursor() as cur:       # схема и данные — одной транзакцией
            cur.execute("SELECT to_regclass('public.models')")
            if cur.fetchone()[0]:
                sys.exit("База уже заполнена. Для пересоздания запустите с ключом --recreate.")
            cur.execute((ROOT / "db" / "schema.sql").read_text(encoding="utf-8"))
            import_data(cur)
            for table in ("users", "models", "stock_items", "orders", "order_items"):
                cur.execute(sql.SQL("SELECT count(*) FROM {}").format(sql.Identifier(table)))
                print(f"{table}: {cur.fetchone()[0]}")
        conn.close()
    except psycopg2.Error as error:
        sys.exit(f"Ошибка PostgreSQL: {error}\nПроверьте, что сервер запущен и config.ini заполнен верно.")
    print("База данных готова.")


if __name__ == "__main__":
    main()
