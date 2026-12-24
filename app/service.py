"""Бизнес-логика и проверка прав доступа (не зависит от интерфейса)."""
import datetime
from dataclasses import dataclass, field
from decimal import Decimal

from .db import transaction

ADMIN = "Администратор"
MANAGER = "Менеджер"
CLIENT = "Авторизованный пользователь"


class AppError(Exception):
    """Ошибка, текст которой показывается пользователю."""


class PriceChanged(AppError):
    def __init__(self, new_prices: dict):
        super().__init__("Цены некоторых позиций изменились. Они обновлены: "
                         "проверьте итог и подтвердите заказ ещё раз.")
        self.new_prices = new_prices


@dataclass(frozen=True)
class User:
    id: int
    login: str
    full_name: str
    role: str

    @property
    def can_manage_orders(self) -> bool:
        return self.role in (ADMIN, MANAGER)

    @property
    def is_admin(self) -> bool:
        return self.role == ADMIN


@dataclass
class Item:
    """Товарная позиция: вариант исполнения модели."""
    id: int
    variant: str
    available: int
    price: Decimal


@dataclass
class Model:
    id: int
    name: str
    manufacturer: str
    category: str
    subcategory: str
    image: str
    description: str
    composition: str
    base_price: Decimal
    unit: str
    items: list = field(default_factory=list)

    @property
    def total_available(self) -> int:
        return sum(item.available for item in self.items)


@dataclass
class CartLine:
    item_id: int
    model: str
    manufacturer: str
    variant: str
    price: Decimal
    available: int
    quantity: int

    @property
    def amount(self) -> Decimal:
        return self.price * self.quantity


class Cart:
    """Корзина (или состав создаваемого заказа). Хранится в памяти приложения."""

    def __init__(self):
        self.lines: dict[int, CartLine] = {}

    def add(self, model: Model, item: Item, quantity: int):
        if quantity <= 0:
            raise AppError("Количество должно быть целым положительным числом.")
        line = self.lines.get(item.id)
        in_cart = line.quantity if line else 0
        if in_cart + quantity > item.available:
            raise AppError(f"Нельзя заказать больше остатка. Доступно: {item.available} шт., "
                           f"уже добавлено: {in_cart} шт. Уменьшите количество.")
        if line:
            line.quantity += quantity
            line.available = item.available
        else:
            self.lines[item.id] = CartLine(item.id, model.name, model.manufacturer, item.variant,
                                           item.price, item.available, quantity)

    def set_quantity(self, item_id: int, quantity: int):
        self.lines[item_id].quantity = quantity

    def remove(self, item_id: int):
        self.lines.pop(item_id, None)

    def clear(self):
        self.lines.clear()

    @property
    def total(self) -> Decimal:
        return sum((line.amount for line in self.lines.values()), Decimal(0))


def _require(allowed: bool):
    if not allowed:
        raise AppError("Недостаточно прав для выполнения этой операции.")


# ---------- пользователи и каталог ----------

_USER_SQL = """
    SELECT u.id, u.login,
           concat_ws(' ', u.last_name, u.first_name, u.middle_name) AS full_name,
           r.name AS role
      FROM users u JOIN roles r ON r.id = u.role_id
"""


def login(user_login: str) -> User:
    with transaction() as cur:
        cur.execute(_USER_SQL + " WHERE u.login = %s", (user_login.strip(),))
        row = cur.fetchone()
    if not row:
        raise AppError("Пользователь с таким логином не найден. Проверьте логин "
                       "или войдите как гость.")
    return User(**row)


def clients(actor: User) -> list:
    _require(actor is not None and actor.can_manage_orders)
    with transaction() as cur:
        cur.execute(_USER_SQL + " WHERE r.name = %s ORDER BY u.last_name, u.first_name, u.login", (CLIENT,))
        return [User(**row) for row in cur.fetchall()]


def catalog() -> list:
    with transaction() as cur:
        cur.execute("""
            SELECT m.id, m.name, mf.name AS manufacturer, c.name AS category,
                   s.name AS subcategory, COALESCE(m.image, '') AS image,
                   m.description, m.composition, m.base_price, m.unit
              FROM models m
              JOIN manufacturers mf ON mf.id = m.manufacturer_id
              JOIN subcategories s ON s.id = m.subcategory_id
              JOIN categories c ON c.id = s.category_id
             ORDER BY m.id""")
        models = {row["id"]: Model(**row) for row in cur.fetchall()}
        cur.execute("""
            SELECT i.id, i.model_id, v.name AS variant, i.available_quantity AS available, i.price
              FROM stock_items i JOIN variants v ON v.id = i.variant_id
             ORDER BY i.model_id, v.id""")
        for row in cur.fetchall():
            model_id = row.pop("model_id")
            models[model_id].items.append(Item(**row))
    return list(models.values())


def categories() -> list:
    with transaction() as cur:
        cur.execute("SELECT name FROM categories ORDER BY id")
        return [row["name"] for row in cur.fetchall()]


def filter_models(models: list, search: str = "", category: str = None, descending: bool = None) -> list:
    """Поиск по наименованию и фильтр категории совместно; сортировка по базовой цене."""
    needle = search.strip().casefold()
    result = [m for m in models
              if needle in m.name.casefold() and (category is None or m.category == category)]
    if descending is not None:
        result.sort(key=lambda m: m.base_price, reverse=descending)
    return result


def refresh_cart(cart: Cart):
    """Обновляет в корзине доступные остатки (цены сверяются при подтверждении)."""
    if not cart.lines:
        return
    with transaction() as cur:
        cur.execute("SELECT id, available_quantity FROM stock_items WHERE id = ANY(%s)", (list(cart.lines),))
        for row in cur.fetchall():
            cart.lines[row["id"]].available = row["available_quantity"]


# ---------- заказы ----------

def create_order(actor: User, client_id: int, lines: list) -> int:
    """Атомарно создаёт заказ. lines — список CartLine. Возвращает номер заказа."""
    _require(actor is not None and (client_id == actor.id or actor.can_manage_orders))
    if not lines:
        raise AppError("Заказ пуст. Добавьте хотя бы одну позицию.")
    if any(not isinstance(line.quantity, int) or line.quantity <= 0 for line in lines):
        raise AppError("Количество должно быть целым положительным числом.")
    with transaction() as cur:
        # Блокируем позиции, чтобы остаток не изменился до конца транзакции
        cur.execute("""SELECT id, available_quantity, price FROM stock_items
                        WHERE id = ANY(%s) ORDER BY id FOR UPDATE""",
                    ([line.item_id for line in lines],))
        actual = {row["id"]: row for row in cur.fetchall()}
        for line in lines:
            row = actual.get(line.item_id)
            available = row["available_quantity"] if row else 0
            if line.quantity > available:
                raise AppError(f"Недостаточно товара «{line.model}» ({line.variant}): "
                               f"доступно {available} шт. Измените количество.")
        changed = {line.item_id: actual[line.item_id]["price"] for line in lines
                   if actual[line.item_id]["price"] != line.price}
        if changed:
            raise PriceChanged(changed)
        cur.execute("INSERT INTO orders (client_id) VALUES (%s) RETURNING id", (client_id,))
        order_id = cur.fetchone()["id"]
        for line in lines:
            cur.execute("""INSERT INTO order_items (order_id, item_id, quantity, unit_price)
                           VALUES (%s, %s, %s, %s)""",
                        (order_id, line.item_id, line.quantity, line.price))
    return order_id


def orders(actor: User) -> list:
    _require(actor is not None and actor.can_manage_orders)
    with transaction() as cur:
        cur.execute("SELECT * FROM v_orders ORDER BY id")
        return cur.fetchall()


def order(actor: User, order_id: int) -> dict:
    """Заголовок заказа, строки и итог."""
    _require(actor is not None and actor.can_manage_orders)
    with transaction() as cur:
        cur.execute("SELECT * FROM v_orders WHERE id = %s", (order_id,))
        head = cur.fetchone()
        if not head:
            raise AppError("Заказ не найден: возможно, его уже удалили. Обновите список.")
        cur.execute("""
            SELECT oi.item_id, m.name AS model, mf.name AS manufacturer, v.name AS variant,
                   oi.quantity, oi.unit_price, oi.quantity * oi.unit_price AS amount
              FROM order_items oi
              JOIN stock_items i ON i.id = oi.item_id
              JOIN models m ON m.id = i.model_id
              JOIN manufacturers mf ON mf.id = m.manufacturer_id
              JOIN variants v ON v.id = i.variant_id
             WHERE oi.order_id = %s
             ORDER BY m.name, v.id""", (order_id,))
        head["lines"] = cur.fetchall()
    return head


def _lock_order(cur, order_id: int):
    cur.execute("SELECT id FROM orders WHERE id = %s FOR UPDATE", (order_id,))
    if not cur.fetchone():
        raise AppError("Заказ не найден: возможно, его уже удалили. Обновите список.")


def delete_order(actor: User, order_id: int):
    """Удаляет заказ; остатки возвращает триггер."""
    _require(actor is not None and actor.can_manage_orders)
    with transaction() as cur:
        _lock_order(cur, order_id)
        cur.execute("DELETE FROM orders WHERE id = %s", (order_id,))


def change_order_date(actor: User, order_id: int, new_date: datetime.date):
    _require(actor is not None and actor.is_admin)
    with transaction() as cur:
        _lock_order(cur, order_id)
        cur.execute("UPDATE orders SET order_date = %s WHERE id = %s", (new_date, order_id))


def delete_order_line(actor: User, order_id: int, item_id: int, delete_order_if_last: bool = False):
    """Удаляет строку. Последнюю — только вместе с заказом и с явного согласия."""
    _require(actor is not None and actor.is_admin)
    with transaction() as cur:
        _lock_order(cur, order_id)
        cur.execute("SELECT item_id FROM order_items WHERE order_id = %s", (order_id,))
        ids = [row["item_id"] for row in cur.fetchall()]
        if item_id not in ids:
            raise AppError("Строка уже удалена. Обновите состав заказа.")
        if len(ids) > 1:
            cur.execute("DELETE FROM order_items WHERE order_id = %s AND item_id = %s", (order_id, item_id))
        elif delete_order_if_last:
            cur.execute("DELETE FROM orders WHERE id = %s", (order_id,))
        else:
            raise AppError("Это последняя строка: удалить её можно только вместе с заказом.")
