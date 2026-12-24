"""Главное окно: шапка с логотипом, вход и переключение форм."""
from PyQt6.QtCore import Qt
from PyQt6.QtGui import QPixmap
from PyQt6.QtWidgets import (QFrame, QHBoxLayout, QLineEdit, QMainWindow, QStackedWidget,
                             QVBoxLayout, QWidget)

from .. import service
from ..config import LOGO
from .catalog import CatalogPage
from .common import button, confirm, label, run_safely
from .orders import CartPage, DetailsPage, EditOrderPage, NewOrderPage, OrdersPage


class LoginPage(QWidget):
    title = "Вход в систему"

    def __init__(self, window):
        super().__init__()
        self.window_ = window
        box = QWidget()
        box.setFixedWidth(360)
        column = QVBoxLayout(box)
        column.addWidget(label("Введите логин:"))
        self.login = QLineEdit()
        self.login.setPlaceholderText("Логин")
        self.login.returnPressed.connect(self.enter)
        column.addWidget(self.login)
        column.addWidget(button("Войти", self.enter, accent=True))
        column.addWidget(button("Просмотреть каталог как гость", lambda: window.start_session(None)))
        layout = QVBoxLayout(self)
        layout.addStretch()
        layout.addWidget(box, alignment=Qt.AlignmentFlag.AlignHCenter)
        layout.addStretch(2)

    def refresh(self):
        self.login.clear()
        self.login.setFocus()

    def enter(self):
        found = []
        if run_safely(self, lambda: found.append(service.login(self.login.text()))):
            self.window_.start_session(found[0])


class MainWindow(QMainWindow):
    def __init__(self):
        super().__init__()
        self.user = None
        self.cart = service.Cart()
        self.resize(1150, 780)
        self.setMinimumSize(950, 600)

        header = QFrame()
        header.setObjectName("header")
        top = QHBoxLayout(header)
        logo = label()
        # масштабируется только по высоте — пропорции и цвета не меняются
        logo.setPixmap(QPixmap(str(LOGO)).scaledToHeight(60, Qt.TransformationMode.SmoothTransformation))
        top.addWidget(logo)
        self.title = label(name="title")
        top.addSpacing(16)
        top.addWidget(self.title)
        top.addStretch()
        right = QVBoxLayout()
        self.user_label = label()
        self.user_label.setAlignment(Qt.AlignmentFlag.AlignRight)
        right.addWidget(self.user_label)
        nav = QHBoxLayout()
        nav.addStretch()
        self.catalog_button = button("Каталог", lambda: self.show_page(self.catalog))
        self.cart_button = button("Корзина", lambda: self.show_page(self.cart_page))
        self.orders_button = button("Заказы", lambda: self.show_page(self.orders))
        self.logout_button = button("Выйти", self.logout)
        for widget in (self.catalog_button, self.cart_button, self.orders_button, self.logout_button):
            nav.addWidget(widget)
        right.addLayout(nav)
        top.addLayout(right)

        self.stack = QStackedWidget()
        self.login_page = LoginPage(self)
        self.catalog = CatalogPage(self)
        self.cart_page = CartPage(self)
        self.orders = OrdersPage(self)
        self.details = DetailsPage(self)
        self.edit = EditOrderPage(self)
        self.new_order = NewOrderPage(self)
        for page in (self.login_page, self.catalog, self.cart_page, self.orders, self.details,
                     self.edit, self.new_order):
            self.stack.addWidget(page)

        central = QWidget()
        layout = QVBoxLayout(central)
        layout.setContentsMargins(0, 0, 0, 0)
        layout.addWidget(header)
        layout.addWidget(self.stack)
        self.setCentralWidget(central)
        self.show_page(self.login_page)

    def show_page(self, page):
        # незавершённый новый заказ не теряется без подтверждения
        if (self.stack.currentWidget() is self.new_order and page is not self.new_order
                and self.new_order.draft.lines):
            if not confirm(self, "Уйти без сохранения заказа? Добавленные позиции будут потеряны."):
                return
            self.new_order.reset()
        self.stack.setCurrentWidget(page)
        self.title.setText(page.title)
        self.setWindowTitle(f"Мир киберспорта — {page.title}")
        self.update_header()
        page.refresh()

    def update_header(self):
        if not hasattr(self, "stack"):
            return
        on_login = self.stack.currentWidget() is self.login_page
        user = self.user
        self.user_label.setText("" if on_login else
                                f"{user.full_name} ({user.role})" if user else "Гость")
        self.catalog_button.setVisible(not on_login)
        self.cart_button.setVisible(not on_login and user is not None)
        self.orders_button.setVisible(not on_login and user is not None and user.can_manage_orders)
        self.logout_button.setVisible(not on_login)
        self.logout_button.setText("Выйти" if user else "Ко входу")
        count = sum(line.quantity for line in self.cart.lines.values())
        self.cart_button.setText(f"Корзина ({count})" if count else "Корзина")

    def start_session(self, user):
        self.user = user
        self.cart.clear()
        self.catalog.reset()
        self.show_page(self.catalog)

    def logout(self):
        if self.cart.lines and not confirm(self, "Выйти из учётной записи? Корзина будет очищена."):
            return
        self.show_page(self.login_page)
        if self.stack.currentWidget() is self.login_page:
            self.user = None
            self.cart.clear()
            self.catalog.reset()
