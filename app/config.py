"""Пути к ресурсам и параметры подключения к PostgreSQL."""
import configparser
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RESOURCES = ROOT / "resources"
IMAGES = RESOURCES / "Images"
PLACEHOLDER = RESOURCES / "picture.png"
LOGO = RESOURCES / "Мир киберспорта.png"
ICON = RESOURCES / "Мир киберспорта.ico"


def db_params() -> dict:
    """Читает config.ini (другой файл можно задать переменной MK_CONFIG)."""
    path = Path(os.environ.get("MK_CONFIG", ROOT / "config.ini"))
    parser = configparser.ConfigParser(interpolation=None)
    if not parser.read(path, encoding="utf-8-sig") or "database" not in parser:
        sys.exit(f"Не найден файл настроек подключения: {path}")
    return dict(parser["database"])
