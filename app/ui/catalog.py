"""Каталог: карточки моделей, поиск, фильтр, сортировка."""
from PyQt6.QtCore import Qt
from PyQt6.QtGui import QPixmap
from PyQt6.QtWidgets import (QComboBox, QFrame, QHBoxLayout, QLineEdit, QScrollArea, QSpinBox,
                             QVBoxLayout, QWidget)

from .. import service
from ..config import IMAGES, PLACEHOLDER
from .common import button, info, label, money, run_safely

IMAGE_SIZE = 180


def model_pixmap(file_name: str) -> QPixmap:
    """Изображение модели или picture.png, вписанное без искажения."""
    pixmap = QPixmap(str(IMAGES / file_name)) if file_name else QPixmap()
    if pixmap.isNull():
        pixmap = QPixmap(str(PLACEHOLDER))
    return pixmap.scaled(IMAGE_SIZE, IMAGE_SIZE, Qt.AspectRatioMode.KeepAspectRatio,
                         Qt.TransformationMode.SmoothTransformation)


class ModelCard(QFrame):
    def __init__(self, page, model: service.Model):
        super().__init__()
        self.page, self.model = page, model
        self.setObjectName("card")
        self.setProperty("low", model.total_available <= 3)
        layout = QHBoxLayout(self)

        image = label()
        image.setFixedSize(IMAGE_SIZE, IMAGE_SIZE)
        image.setAlignment(Qt.AlignmentFlag.AlignCenter)
        image.setPixmap(model_pixmap(model.image))
        layout.addWidget(image, alignment=Qt.AlignmentFlag.AlignTop)

        text = QVBoxLayout()
        for widget in (label(model.name, "modelName", wrap=True),
                       label(f"Категория: {model.category} / {model.subcategory}", wrap=True),
                       label(f"Производство: {model.manufacturer}", wrap=True),
                       label(f"Описание: {model.description}", wrap=True),
                       label(f"Состав: {model.composition}", wrap=True),
                       label("Остатки: " + "; ".join(f"{i.variant} — {i.available} {model.unit}"
                                                     for i in model.items), wrap=True)):
            text.addWidget(widget)
        text.addStretch()
        layout.addLayout(text, 1)

        side = QWidget()
        side.setFixedWidth(230)
        column = QVBoxLayout(side)
        column.addWidget(label(f"от {money(model.base_price)}", "price"))
        column.addWidget(label("Вариант исполнения:"))
        self.variant = QComboBox()
        for item in model.items:
            self.variant.addItem(item.variant, item)
        column.addWidget(self.variant)
        self.price = label(wrap=True)
        self.stock = label(wrap=True)
        column.addWidget(self.price)
        column.addWidget(self.stock)
        self.quantity = QSpinBox()
        self.quantity.setSuffix(f" {model.unit}")
        self.add_button = button("В корзину", self.add_to_cart, accent=True)
        column.addWidget(self.quantity)
        column.addWidget(self.add_button)
        column.addStretch()
        layout.addWidget(side)

        # Заказ недоступен гостю
        self.quantity.setVisible(page.window_.user is not None)
        self.add_button.setVisible(page.window_.user is not None)

        preferred = page.selected_variants.get(model.id)
        index = next((n for n, i in enumerate(model.items) if i.id == preferred),
                     next((n for n, i in enumerate(model.items) if i.available), 0))
        self.variant.setCurrentIndex(index)
        self.variant.currentIndexChanged.connect(self.show_variant)
        self.show_variant()

    def show_variant(self):
        item = self.variant.currentData()
        available = item.available if item else 0
        if item:
            self.page.selected_variants[self.model.id] = item.id
        self.price.setText(f"Цена варианта: {money(item.price)}" if item else "")
        self.stock.setText(f"Доступно: {available} {self.model.unit}" if available
                           else "Недоступно для заказа")
        self.quantity.setRange(1 if available else 0, available)
        self.quantity.setEnabled(available > 0)
        self.add_button.setEnabled(available > 0)

    def add_to_cart(self):
        item = self.variant.currentData()
        self.quantity.interpretText()
        quantity = self.quantity.value()
        if run_safely(self, lambda: self.page.window_.cart.add(self.model, item, quantity)):
            self.page.window_.update_header()
            info(self, f"«{self.model.name}» ({item.variant}), {quantity} {self.model.unit} "
                       "— добавлено в корзину.")


class CatalogPage(QWidget):
    title = "Каталог"

    def __init__(self, window):
        super().__init__()
        self.window_ = window
        self.models = []
        self.selected_variants = {}
        layout = QVBoxLayout(self)

        self.tools = QWidget()
        tools = QHBoxLayout(self.tools)
        tools.setContentsMargins(0, 0, 0, 0)
        self.search = QLineEdit()
        self.search.setPlaceholderText("Поиск по наименованию")
        self.search.setClearButtonEnabled(True)
        self.category = QComboBox()
        self.category.setSizeAdjustPolicy(QComboBox.SizeAdjustPolicy.AdjustToContents)
        self.sort = QComboBox()
        for text, value in (("Без сортировки", None), ("Цена: по возрастанию", False),
                            ("Цена: по убыванию", True)):
            self.sort.addItem(text, value)
        tools.addWidget(self.search, 1)
        tools.addWidget(label("Категория:"))
        tools.addWidget(self.category)
        tools.addWidget(label("Сортировка:"))
        tools.addWidget(self.sort)
        layout.addWidget(self.tools)
        self.found = label()
        layout.addWidget(self.found)

        self.scroll = QScrollArea()
        self.scroll.setWidgetResizable(True)
        layout.addWidget(self.scroll)

        self.search.textChanged.connect(lambda _: self.show_cards())
        self.category.currentIndexChanged.connect(lambda _: self.show_cards())
        self.sort.currentIndexChanged.connect(lambda _: self.show_cards())

    def reset(self):
        """Сбрасывает поиск, фильтр и сортировку при смене пользователя."""
        self.search.clear()
        self.category.clear()
        self.sort.setCurrentIndex(0)
        self.selected_variants.clear()

    def refresh(self):
        self.tools.setVisible(self.window_.user is not None)
        self.models = []

        def load():
            self.models = service.catalog()
            current = self.category.currentData()
            self.category.blockSignals(True)
            self.category.clear()
            self.category.addItem("Все категории", None)
            for name in service.categories():
                self.category.addItem(name, name)
            self.category.setCurrentIndex(max(self.category.findData(current), 0))
            self.category.blockSignals(False)

        run_safely(self, load)
        self.show_cards()

    def show_cards(self):
        shown = service.filter_models(self.models, self.search.text(),
                                      self.category.currentData(), self.sort.currentData())
        container = QWidget()
        container.setObjectName("catalogList")
        column = QVBoxLayout(container)
        for model in shown:
            column.addWidget(ModelCard(self, model))
        column.addStretch()
        self.scroll.setWidget(container)      # прежние карточки удаляются
        self.found.setText(f"Показано моделей: {len(shown)} из {len(self.models)}" if shown
                           else "Ничего не найдено. Измените условия поиска или категорию.")
