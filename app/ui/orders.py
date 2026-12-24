"""Корзина, список заказов, состав, добавление и редактирование заказа."""
from PyQt6.QtCore import QDate
from PyQt6.QtWidgets import QComboBox, QDateEdit, QHBoxLayout, QSpinBox, QVBoxLayout, QWidget

from .. import service
from .common import (button, confirm, date_text, info, label, money, run_safely, set_row, table,
                     warning)


class LinesEditor(QWidget):
    """Таблица позиций корзины или нового заказа."""

    def __init__(self, cart: service.Cart, on_change):
        super().__init__()
        self.cart, self.on_change = cart, on_change
        layout = QVBoxLayout(self)
        layout.setContentsMargins(0, 0, 0, 0)
        self.table = table(["Модель", "Производство", "Вариант", "Доступно", "Количество",
                            "Цена", "Сумма", ""])
        self.total = label(name="total")
        layout.addWidget(self.table)
        layout.addWidget(self.total)

    def refresh(self):
        self.table.setRowCount(0)
        self.table.setRowCount(len(self.cart.lines))
        for row, line in enumerate(self.cart.lines.values()):
            set_row(self.table, row, [line.model, line.manufacturer, line.variant,
                                      f"{line.available} шт.", None, money(line.price),
                                      money(line.amount)])
            spin = QSpinBox()
            spin.setRange(1, max(line.available, line.quantity))
            spin.setValue(line.quantity)
            spin.setSuffix(" шт.")
            spin.valueChanged.connect(lambda value, r=row, i=line.item_id: self.change(r, i, value))
            self.table.setCellWidget(row, 4, spin)
            self.table.setCellWidget(row, 7, button("Удалить", lambda i=line.item_id: self.delete(i)))
        self.show_total()

    def change(self, row, item_id, value):
        self.cart.set_quantity(item_id, value)
        self.table.item(row, 6).setText(money(self.cart.lines[item_id].amount))
        self.show_total()

    def show_total(self):
        self.total.setText(f"Итого: {money(self.cart.total)}" if self.cart.lines
                           else "Позиции не добавлены.")
        self.on_change()

    def delete(self, item_id):
        line = self.cart.lines[item_id]
        if confirm(self, f"Удалить «{line.model}» ({line.variant}) из списка позиций?"):
            self.cart.remove(item_id)
            self.refresh()

    def save(self, client_id) -> bool:
        """Подтверждение заказа с повторной проверкой остатков и цен."""
        window = self.window()
        result = []

        def action():
            try:
                result.append(service.create_order(window.user, client_id,
                                                   list(self.cart.lines.values())))
            except service.PriceChanged as exc:
                for item_id, price in exc.new_prices.items():
                    self.cart.lines[item_id].price = price
                raise

        if not run_safely(self, action):
            run_safely(self, lambda: service.refresh_cart(self.cart))
            self.refresh()
            return False
        self.cart.clear()
        self.refresh()
        info(self, f"Заказ № {result[0]} оформлен. Остатки обновлены.")
        return True


class CartPage(QWidget):
    title = "Корзина"

    def __init__(self, window):
        super().__init__()
        self.window_ = window
        layout = QVBoxLayout(self)
        self.editor = LinesEditor(window.cart, self.changed)
        layout.addWidget(self.editor)
        row = QHBoxLayout()
        row.addWidget(button("← Назад в каталог", lambda: window.show_page(window.catalog)))
        row.addStretch()
        self.clear_button = button("Очистить корзину", self.clear)
        self.order_button = button("Оформить заказ", self.order, accent=True)
        row.addWidget(self.clear_button)
        row.addWidget(self.order_button)
        layout.addLayout(row)

    def changed(self):
        filled = bool(self.window_.cart.lines)
        if hasattr(self, "order_button"):
            self.order_button.setEnabled(filled)
            self.clear_button.setEnabled(filled)
        self.window_.update_header()

    def refresh(self):
        run_safely(self, lambda: service.refresh_cart(self.window_.cart))
        self.editor.refresh()

    def clear(self):
        if confirm(self, "Удалить все позиции из корзины?"):
            self.window_.cart.clear()
            self.editor.refresh()

    def order(self):
        total = money(self.window_.cart.total)
        if confirm(self, f"Оформить заказ на сумму {total}?"):
            if self.editor.save(self.window_.user.id):
                self.window_.show_page(self.window_.catalog)


class OrdersPage(QWidget):
    title = "Список заказов"

    def __init__(self, window):
        super().__init__()
        self.window_ = window
        layout = QVBoxLayout(self)
        self.table = table(["Номер", "Дата", "Клиент"], stretch_column=2)
        self.table.doubleClicked.connect(lambda _: self.details())
        layout.addWidget(self.table)
        row = QHBoxLayout()
        row.addWidget(button("← Назад в каталог", lambda: window.show_page(window.catalog)))
        row.addStretch()
        row.addWidget(button("Состав", self.details))
        self.edit_button = button("Редактировать", self.edit)
        row.addWidget(self.edit_button)
        row.addWidget(button("Удалить заказ", self.delete))
        row.addWidget(button("Новый заказ", self.new, accent=True))
        layout.addLayout(row)
        self.ids = []

    def refresh(self):
        self.edit_button.setVisible(self.window_.user.is_admin)
        self.table.setRowCount(0)
        self.ids = []

        def load():
            rows = service.orders(self.window_.user)
            self.table.setRowCount(len(rows))
            for number, order in enumerate(rows):
                set_row(self.table, number, [order["id"], date_text(order["order_date"]),
                                             order["client_name"]])
                self.ids.append(order["id"])

        run_safely(self, load)

    def selected(self):
        rows = self.table.selectionModel().selectedRows()
        if not rows:
            warning(self, "Заказ не выбран. Щёлкните строку в списке и повторите действие.")
            return None
        return self.ids[rows[0].row()]

    def details(self):
        if (order_id := self.selected()) is not None:
            self.window_.details.order_id = order_id
            self.window_.show_page(self.window_.details)

    def edit(self):
        if (order_id := self.selected()) is not None:
            self.window_.edit.order_id = order_id
            self.window_.show_page(self.window_.edit)

    def new(self):
        self.window_.new_order.reset()
        self.window_.show_page(self.window_.new_order)

    def delete(self):
        order_id = self.selected()
        if order_id is None:
            return
        if confirm(self, f"Удалить заказ № {order_id}? Товары вернутся в доступный остаток."):
            if run_safely(self, lambda: service.delete_order(self.window_.user, order_id)):
                info(self, f"Заказ № {order_id} удалён, остатки восстановлены.")
            self.refresh()


ORDER_HEADERS = ["Модель", "Производство", "Вариант", "Количество", "Цена", "Сумма"]


def order_values(line):
    return [line["model"], line["manufacturer"], line["variant"], f"{line['quantity']} шт.",
            money(line["unit_price"]), money(line["amount"])]


class DetailsPage(QWidget):
    title = "Состав заказа"

    def __init__(self, window):
        super().__init__()
        self.window_, self.order_id = window, None
        layout = QVBoxLayout(self)
        self.head = label(name="total")
        self.table = table(ORDER_HEADERS)
        self.total = label(name="total")
        layout.addWidget(self.head)
        layout.addWidget(self.table)
        layout.addWidget(self.total)
        row = QHBoxLayout()
        row.addWidget(button("← Назад к списку", lambda: window.show_page(window.orders)))
        row.addStretch()
        layout.addLayout(row)

    def refresh(self):
        self.table.setRowCount(0)
        self.head.clear()
        self.total.clear()

        def load():
            order = service.order(self.window_.user, self.order_id)
            self.head.setText(f"Заказ № {order['id']} от {date_text(order['order_date'])} — "
                              f"{order['client_name']}")
            self.table.setRowCount(len(order["lines"]))
            for row, line in enumerate(order["lines"]):
                set_row(self.table, row, order_values(line))
            self.total.setText(f"Итого: {money(order['total'])}")

        run_safely(self, load)


class EditOrderPage(QWidget):
    title = "Редактирование заказа"

    def __init__(self, window):
        super().__init__()
        self.window_, self.order_id = window, None
        layout = QVBoxLayout(self)
        self.head = label(name="total")
        layout.addWidget(self.head)
        date_row = QHBoxLayout()
        date_row.addWidget(label("Дата заказа:"))
        self.date = QDateEdit()
        self.date.setDisplayFormat("dd.MM.yyyy")
        self.date.setCalendarPopup(True)
        date_row.addWidget(self.date)
        date_row.addWidget(button("Сохранить дату", self.save_date, accent=True))
        date_row.addStretch()
        layout.addLayout(date_row)
        self.table = table(ORDER_HEADERS + [""])
        self.total = label(name="total")
        layout.addWidget(self.table)
        layout.addWidget(self.total)
        row = QHBoxLayout()
        row.addWidget(button("← Назад к списку", lambda: window.show_page(window.orders)))
        row.addStretch()
        layout.addLayout(row)

    def refresh(self):
        self.table.setRowCount(0)

        def load():
            order = service.order(self.window_.user, self.order_id)
            self.head.setText(f"Заказ № {order['id']} — {order['client_name']}")
            day = order["order_date"]
            self.date.setDate(QDate(day.year, day.month, day.day))
            self.table.setRowCount(len(order["lines"]))
            for row, line in enumerate(order["lines"]):
                set_row(self.table, row, order_values(line))
                self.table.setCellWidget(row, 6, button(
                    "Удалить строку",
                    lambda item=line["item_id"], last=len(order["lines"]) == 1:
                        self.delete_line(item, last)))
            self.total.setText(f"Итого: {money(order['total'])}")

        if not run_safely(self, load):
            self.window_.show_page(self.window_.orders)

    def save_date(self):
        new_date = self.date.date().toPyDate()
        if run_safely(self, lambda: service.change_order_date(self.window_.user, self.order_id, new_date)):
            info(self, f"Дата заказа изменена на {date_text(new_date)}.")
            self.refresh()

    def delete_line(self, item_id, last):
        question = (f"Это последняя строка. Удалить заказ № {self.order_id} целиком? "
                    "Товар вернётся в доступный остаток." if last else
                    "Удалить строку заказа? Товар вернётся в доступный остаток.")
        if not confirm(self, question):
            return
        done = run_safely(self, lambda: service.delete_order_line(
            self.window_.user, self.order_id, item_id, delete_order_if_last=last))
        if done and last:
            info(self, f"Заказ № {self.order_id} удалён, остатки восстановлены.")
            self.window_.show_page(self.window_.orders)
        else:
            self.refresh()


class NewOrderPage(QWidget):
    title = "Добавление заказа"

    def __init__(self, window):
        super().__init__()
        self.window_ = window
        self.draft = service.Cart()
        layout = QVBoxLayout(self)

        client_row = QHBoxLayout()
        client_row.addWidget(label("Клиент:"))
        self.client = QComboBox()
        client_row.addWidget(self.client, 1)
        layout.addLayout(client_row)

        add_row = QHBoxLayout()
        self.model = QComboBox()
        self.variant = QComboBox()
        self.quantity = QSpinBox()
        self.quantity.setSuffix(" шт.")
        self.add_button = button("Добавить позицию", self.add)
        add_row.addWidget(label("Модель:"))
        add_row.addWidget(self.model, 2)
        add_row.addWidget(label("Вариант:"))
        add_row.addWidget(self.variant, 2)
        add_row.addWidget(self.quantity)
        add_row.addWidget(self.add_button)
        layout.addLayout(add_row)

        self.editor = LinesEditor(self.draft, lambda: None)
        layout.addWidget(self.editor)
        row = QHBoxLayout()
        row.addWidget(button("← Отмена", self.cancel))
        row.addStretch()
        row.addWidget(button("Сохранить заказ", self.save, accent=True))
        layout.addLayout(row)

        self.model.currentIndexChanged.connect(lambda _: self.model_changed())
        self.variant.currentIndexChanged.connect(lambda _: self.variant_changed())

    def reset(self):
        self.draft.clear()

    def refresh(self):
        self.client.clear()
        self.model.clear()
        self.client.addItem("— выберите клиента —", None)

        def load():
            for user in service.clients(self.window_.user):
                self.client.addItem(f"{user.full_name} ({user.login})", user.id)
            for model in service.catalog():
                if model.total_available:
                    self.model.addItem(f"{model.name} — {model.manufacturer}", model)

        run_safely(self, load)
        self.editor.refresh()

    def model_changed(self):
        self.variant.clear()
        if model := self.model.currentData():
            for item in model.items:
                if item.available:  # заказать можно только варианты с остатком
                    self.variant.addItem(f"{item.variant} — {money(item.price)}, "
                                         f"доступно {item.available} шт.", item)

    def variant_changed(self):
        item = self.variant.currentData()
        self.quantity.setRange(1 if item else 0, item.available if item else 0)
        self.add_button.setEnabled(item is not None)

    def add(self):
        model, item = self.model.currentData(), self.variant.currentData()
        self.quantity.interpretText()
        if item and run_safely(self, lambda: self.draft.add(model, item, self.quantity.value())):
            self.editor.refresh()

    def save(self):
        client_id = self.client.currentData()
        if client_id is None:
            warning(self, "Клиент не выбран. Выберите клиента из списка.")
        elif not self.draft.lines:
            warning(self, "Заказ пуст. Добавьте хотя бы одну позицию.")
        elif self.editor.save(client_id):
            self.window_.show_page(self.window_.orders)

    def cancel(self):
        if not self.draft.lines or confirm(self, "Отменить создание заказа? Добавленные позиции "
                                                 "не будут сохранены."):
            self.draft.clear()
            self.window_.show_page(self.window_.orders)
