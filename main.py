"""Запуск приложения «Мир киберспорта»."""
import logging
import sys

from PyQt6.QtGui import QIcon
from PyQt6.QtWidgets import QApplication

from app.config import ICON
from app.ui.common import apply_theme, error
from app.ui.main_window import MainWindow


def main():
    logging.basicConfig(format="%(asctime)s %(levelname)s %(message)s")
    app = QApplication(sys.argv)
    apply_theme(app)
    app.setWindowIcon(QIcon(str(ICON)))
    if sys.platform == "win32":     # чтобы значок отображался на панели задач
        import ctypes
        ctypes.windll.shell32.SetCurrentProcessExplicitAppUserModelID("MirKibersporta.App")

    window = MainWindow()

    def on_crash(kind, value, trace):
        logging.error("Непредвиденная ошибка", exc_info=(kind, value, trace))
        error(window, "Произошла непредвиденная ошибка. Повторите действие "
                      "или перезапустите приложение.")

    sys.excepthook = on_crash
    window.show()
    sys.exit(app.exec())


if __name__ == "__main__":
    main()
