"""Проверка бизнес-правил на отдельной тестовой базе (она пересоздаётся!).

    python -m unittest discover tests
"""
import configparser
import datetime
import os
import subprocess
import sys
import tempfile
import unittest
from decimal import Decimal
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

config = configparser.ConfigParser(interpolation=None)
config.read(os.environ.get("MK_CONFIG", ROOT / "config.ini"), encoding="utf-8-sig")
config["database"]["dbname"] += "_test"
with tempfile.NamedTemporaryFile("w", suffix=".ini", delete=False, encoding="utf-8") as file:
    config.write(file)
os.environ["MK_CONFIG"] = file.name

from app import service  # noqa: E402
from app.db import transaction  # noqa: E402


class ServiceTest(unittest.TestCase):
    def setUp(self):
        subprocess.run([sys.executable, str(ROOT / "db" / "init_db.py"), "--recreate"],
                       check=True, capture_output=True)
        self.admin = service.login("admin")
        self.manager = service.login("manager1")
        self.client = service.login("client01")

    def stock(self):
        return {i.id: i.available for m in service.catalog() for i in m.items}

    def cart(self, *quantities):
        cart = service.Cart()
        model = service.catalog()[0]
        for item, quantity in zip(model.items, quantities):
            cart.add(model, item, quantity)
        return cart

    def lines(self, cart):
        return list(cart.lines.values())

    def test_import(self):
        models = service.catalog()
        self.assertEqual((len(models), sum(len(m.items) for m in models)), (31, 93))
        self.assertEqual(len(service.orders(self.admin)), 15)
        self.assertTrue(all(m.base_price == min(i.price for i in m.items) for m in models))

    def test_create_and_delete_restore_stock(self):
        before = self.stock()
        cart = self.cart(2, 3)
        number = service.create_order(self.client, self.client.id, self.lines(cart))
        self.assertEqual(number, 16)
        for line in self.lines(cart):
            self.assertEqual(self.stock()[line.item_id], before[line.item_id] - line.quantity)
        self.assertEqual(service.order(self.manager, number)["total"], cart.total)
        service.delete_order(self.manager, number)
        self.assertEqual(self.stock(), before)

    def test_merge_and_limit(self):
        model = service.catalog()[0]
        item = model.items[0]
        cart = service.Cart()
        cart.add(model, item, 1)
        cart.add(model, item, 2)
        self.assertEqual(cart.lines[item.id].quantity, 3)
        for wrong in (item.available, 0, -1):
            with self.assertRaises(service.AppError):
                cart.add(model, item, wrong)

    def test_order_is_atomic(self):
        before = self.stock()
        lines = self.lines(self.cart(1, 1))
        lines[1].quantity = 1000
        with self.assertRaises(service.AppError):
            service.create_order(self.client, self.client.id, lines)
        self.assertEqual(self.stock(), before)
        self.assertEqual(len(service.orders(self.admin)), 15)

    def test_price_change_and_history(self):
        cart = self.cart(1)
        line = self.lines(cart)[0]
        old_total = service.order(self.admin, 1)["total"]
        with transaction() as cur:
            cur.execute("UPDATE stock_items SET price = price + 100")
        with self.assertRaises(service.PriceChanged) as caught:
            service.create_order(self.client, self.client.id, [line])
        self.assertEqual(caught.exception.new_prices[line.item_id], line.price + Decimal(100))
        self.assertEqual(service.order(self.admin, 1)["total"], old_total)

    def test_roles(self):
        other = service.login("client02")
        lines = self.lines(self.cart(1))
        for call in (lambda: service.orders(self.client),
                     lambda: service.orders(None),
                     lambda: service.create_order(None, other.id, lines),
                     lambda: service.create_order(self.client, other.id, lines),
                     lambda: service.delete_order(self.client, 1),
                     lambda: service.change_order_date(self.manager, 1, datetime.date.today()),
                     lambda: service.delete_order_line(self.manager, 1, 1)):
            with self.assertRaises(service.AppError):
                call()

    def test_admin_edit_and_last_line(self):
        day = datetime.date(2026, 5, 1)
        service.change_order_date(self.admin, 1, day)
        self.assertEqual(service.order(self.admin, 1)["order_date"], day)
        before = self.stock()
        first, last = service.order(self.admin, 1)["lines"]
        service.delete_order_line(self.admin, 1, first["item_id"])
        self.assertEqual(self.stock()[first["item_id"]], before[first["item_id"]] + first["quantity"])
        with self.assertRaises(service.AppError):
            service.delete_order_line(self.admin, 1, last["item_id"])
        service.delete_order_line(self.admin, 1, last["item_id"], delete_order_if_last=True)
        self.assertEqual(len(service.orders(self.admin)), 14)

    def test_search_filter_sort(self):
        models = service.catalog()
        found = service.filter_models(models, "мышь a", "Игровые мыши", True)
        self.assertEqual([m.name for m in found], ["Мышь Aim", "Мышь Arena"])


if __name__ == "__main__":
    unittest.main()
