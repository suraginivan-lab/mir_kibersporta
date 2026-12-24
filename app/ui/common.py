"""Оформление по руководству по стилю, форматирование и диалоги."""
import logging

import psycopg2
from PyQt6.QtCore import QLibraryInfo, QLocale, Qt, QTranslator
from PyQt6.QtGui import QColor, QFont, QPalette
from PyQt6.QtWidgets import (QAbstractItemView, QHeaderView, QLabel, QMessageBox, QPushButton,
                             QTableWidget, QTableWidgetItem, QWidget)

from ..service import AppError

WHITE, BLACK, SECONDARY, ACCENT, LOW_STOCK = "#FFFFFF", "#000000", "#D2F6E7", "#70B2AF", "#ff8080"

STYLESHEET = f"""
QWidget {{ color: {BLACK}; }}
QMainWindow, QStackedWidget, QScrollArea, #catalogList, QMessageBox {{ background: {WHITE}; }}
#header {{ background: {SECONDARY}; }}
#title {{ font-size: 20pt; font-weight: bold; }}
QPushButton {{ background: {WHITE}; border: 1px solid {ACCENT}; border-radius: 4px; padding: 5px 14px; }}
QPushButton:hover {{ background: {SECONDARY}; }}
QPushButton[accent="true"] {{ background: {ACCENT}; font-weight: bold; }}
QPushButton:disabled {{ background: #EEEEEE; border-color: #BBBBBB; color: #666666; }}
QLineEdit, QComboBox, QSpinBox, QDateEdit {{ background: {WHITE}; padding: 3px; min-height: 20px; }}
QTableWidget {{ background: {WHITE}; selection-background-color: {SECONDARY}; selection-color: {BLACK}; }}
QHeaderView::section {{ background: {SECONDARY}; border: 0; border-right: 1px solid {WHITE};
                        padding: 5px; font-weight: bold; }}
#card {{ background: {WHITE}; border: 1px solid {ACCENT}; border-radius: 6px; }}
#card[low="true"] {{ background: {LOW_STOCK}; }}
#modelName {{ font-size: 15pt; font-weight: bold; }}
#price {{ font-size: 14pt; font-weight: bold; }}
#total {{ font-size: 15pt; font-weight: bold; }}
"""


def apply_theme(app):
    app.setStyle("Fusion")
    # русские календарь и контекстные меню
    QLocale.setDefault(QLocale(QLocale.Language.Russian, QLocale.Country.Russia))
    translator = QTranslator(app)
    if translator.load("qtbase_ru", QLibraryInfo.path(QLibraryInfo.LibraryPath.TranslationsPath)):
        app.installTranslator(translator)
    palette = QPalette()      # светлая палитра независимо от темы ОС
    for role, color in ((QPalette.ColorRole.Window, WHITE), (QPalette.ColorRole.Base, WHITE),
                        (QPalette.ColorRole.Button, WHITE), (QPalette.ColorRole.Text, BLACK),
                        (QPalette.ColorRole.WindowText, BLACK), (QPalette.ColorRole.ButtonText, BLACK),
                        (QPalette.ColorRole.Highlight, SECONDARY),
                        (QPalette.ColorRole.HighlightedText, BLACK)):
        palette.setColor(role, QColor(color))
    app.setPalette(palette)
    QFont.insertSubstitution("Calibri", "Carlito")  # метрический аналог для Linux
    app.setFont(QFont("Calibri", 11))
    app.setStyleSheet(STYLESHEET)


def money(value) -> str:
    return f"{value:,.2f}".replace(",", "\u00a0").replace(".", ",") + "\u00a0₽"


def date_text(value) -> str:
    return value.strftime("%d.%m.%Y")


def button(text, slot=None, accent=False) -> QPushButton:
    widget = QPushButton(text)
    widget.setProperty("accent", accent)
    widget.setCursor(Qt.CursorShape.PointingHandCursor)
    if slot:
        widget.clicked.connect(lambda _checked=False: slot())
    return widget


def label(text="", name=None, wrap=False) -> QLabel:
    widget = QLabel(text)
    widget.setTextFormat(Qt.TextFormat.PlainText)
    widget.setWordWrap(wrap)
    if name:
        widget.setObjectName(name)
    return widget


# ---------- диалоги ----------

def _message(parent: QWidget, icon, title, text, buttons=(("ОК", QMessageBox.ButtonRole.AcceptRole),)):
    box = QMessageBox(parent)
    box.setIcon(icon)
    box.setWindowTitle(title)
    box.setTextFormat(Qt.TextFormat.PlainText)
    box.setText(text)
    created = [box.addButton(caption, role) for caption, role in buttons]
    box.setDefaultButton(created[-1])   # в вопросах по умолчанию «Нет»
    box.exec()
    return box.clickedButton() is created[0]


def info(parent, text):
    _message(parent, QMessageBox.Icon.Information, "Информация", text)


def warning(parent, text):
    _message(parent, QMessageBox.Icon.Warning, "Предупреждение", text)


def error(parent, text):
    _message(parent, QMessageBox.Icon.Critical, "Ошибка", text)


def confirm(parent, text) -> bool:
    return _message(parent, QMessageBox.Icon.Question, "Подтверждение", text,
                    (("Да", QMessageBox.ButtonRole.YesRole), ("Нет", QMessageBox.ButtonRole.NoRole)))


def run_safely(parent, action) -> bool:
    """Выполняет операцию; ошибки объясняет пользователю, не закрывая приложение."""
    try:
        action()
        return True
    except AppError as exc:
        warning(parent, str(exc))
    except psycopg2.OperationalError:
        logging.exception("Нет соединения с базой")
        error(parent, "Нет соединения с базой данных. Проверьте, что сервер PostgreSQL запущен "
                      "и файл config.ini заполнен верно, затем повторите действие.")
    except psycopg2.Error:
        logging.exception("Ошибка базы данных")
        error(parent, "Операция не выполнена из-за ошибки базы данных, изменения отменены. "
                      "Повторите действие; если ошибка останется, обратитесь к администратору.")
    return False


# ---------- таблицы ----------

def table(headers, stretch_column=0) -> QTableWidget:
    widget = QTableWidget(0, len(headers))
    widget.setHorizontalHeaderLabels(headers)
    widget.verticalHeader().setVisible(False)
    widget.verticalHeader().setDefaultSectionSize(36)
    widget.setEditTriggers(QAbstractItemView.EditTrigger.NoEditTriggers)
    widget.setSelectionBehavior(QAbstractItemView.SelectionBehavior.SelectRows)
    widget.setSelectionMode(QAbstractItemView.SelectionMode.SingleSelection)
    header = widget.horizontalHeader()
    header.setSectionResizeMode(QHeaderView.ResizeMode.ResizeToContents)
    header.setSectionResizeMode(stretch_column, QHeaderView.ResizeMode.Stretch)
    return widget


def set_row(widget: QTableWidget, row: int, values):
    for column, value in enumerate(values):
        if value is not None:
            widget.setItem(row, column, QTableWidgetItem(str(value)))
