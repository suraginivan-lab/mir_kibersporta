-- База данных «Мир киберспорта» (PostgreSQL 12+), 3НФ.

CREATE TABLE roles (
    id   SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE users (
    id          SERIAL PRIMARY KEY,
    login       VARCHAR(50)  NOT NULL UNIQUE,
    last_name   VARCHAR(100) NOT NULL,
    first_name  VARCHAR(100) NOT NULL,
    middle_name VARCHAR(100),
    role_id     INTEGER NOT NULL REFERENCES roles(id)
);

CREATE TABLE categories (
    id   SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE subcategories (
    id          SERIAL PRIMARY KEY,
    category_id INTEGER NOT NULL REFERENCES categories(id),
    name        VARCHAR(100) NOT NULL,
    UNIQUE (category_id, name)
);

CREATE TABLE manufacturers (
    id   SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE variants (
    id   SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE          -- цвет исполнения
);

CREATE TABLE models (
    id              SERIAL PRIMARY KEY,
    name            VARCHAR(150) NOT NULL,
    manufacturer_id INTEGER NOT NULL REFERENCES manufacturers(id),
    subcategory_id  INTEGER NOT NULL REFERENCES subcategories(id),
    image           VARCHAR(255),             -- имя PNG-файла; NULL = нет изображения
    description     TEXT NOT NULL,
    composition     TEXT NOT NULL,
    base_price      NUMERIC(10,2) NOT NULL CHECK (base_price >= 0),
    unit            VARCHAR(10) NOT NULL DEFAULT 'шт.',
    UNIQUE (name, manufacturer_id)
);

CREATE TABLE stock_items (
    id                 SERIAL PRIMARY KEY,
    model_id           INTEGER NOT NULL REFERENCES models(id),
    variant_id         INTEGER NOT NULL REFERENCES variants(id),
    available_quantity INTEGER NOT NULL CHECK (available_quantity >= 0),
    price              NUMERIC(10,2) NOT NULL CHECK (price >= 0),
    UNIQUE (model_id, variant_id)
);

CREATE TABLE orders (
    id         SERIAL PRIMARY KEY,            -- номер заказа
    order_date DATE NOT NULL DEFAULT CURRENT_DATE,
    client_id  INTEGER NOT NULL REFERENCES users(id)
);

CREATE TABLE order_items (
    order_id   INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    item_id    INTEGER NOT NULL REFERENCES stock_items(id),
    quantity   INTEGER NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC(10,2) NOT NULL CHECK (unit_price >= 0),  -- цена на момент оформления
    PRIMARY KEY (order_id, item_id)           -- одна позиция = одна строка заказа
);

CREATE INDEX idx_orders_client ON orders(client_id);
CREATE INDEX idx_order_items_item ON order_items(item_id);

-- Резервирование и возврат остатков при любом изменении строк заказа.
CREATE FUNCTION apply_order_item_stock() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        UPDATE stock_items SET available_quantity = available_quantity + OLD.quantity
         WHERE id = OLD.item_id;
    END IF;
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        -- CHECK (available_quantity >= 0) не даст заказать больше остатка
        UPDATE stock_items SET available_quantity = available_quantity - NEW.quantity
         WHERE id = NEW.item_id;
    END IF;
    RETURN NULL;
END $$;

CREATE TRIGGER trg_order_items_stock
AFTER INSERT OR UPDATE OR DELETE ON order_items
FOR EACH ROW EXECUTE PROCEDURE apply_order_item_stock();

-- Заказ не может остаться без строк (проверка в конце транзакции).
CREATE FUNCTION check_order_not_empty() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    target INTEGER;
BEGIN
    IF TG_TABLE_NAME = 'orders' THEN
        target := NEW.id;
    ELSE
        target := OLD.order_id;
    END IF;
    IF EXISTS (SELECT 1 FROM orders WHERE id = target)
       AND NOT EXISTS (SELECT 1 FROM order_items WHERE order_id = target) THEN
        RAISE EXCEPTION 'Заказ № % не содержит позиций', target USING ERRCODE = 'check_violation';
    END IF;
    RETURN NULL;
END $$;

CREATE CONSTRAINT TRIGGER trg_orders_not_empty
AFTER INSERT ON orders DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE PROCEDURE check_order_not_empty();

CREATE CONSTRAINT TRIGGER trg_order_items_not_empty
AFTER DELETE OR UPDATE OF order_id ON order_items DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE PROCEDURE check_order_not_empty();

-- Базовая цена модели = минимальная цена её вариантов.
CREATE FUNCTION sync_base_price() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    target INTEGER;
BEGIN
    IF TG_OP = 'DELETE' THEN target := OLD.model_id; ELSE target := NEW.model_id; END IF;
    UPDATE models
       SET base_price = COALESCE((SELECT MIN(price) FROM stock_items WHERE model_id = target), base_price)
     WHERE id = target;
    RETURN NULL;
END $$;

CREATE TRIGGER trg_stock_base_price
AFTER INSERT OR UPDATE OF price OR DELETE ON stock_items
FOR EACH ROW EXECUTE PROCEDURE sync_base_price();

CREATE VIEW v_orders AS
SELECT o.id, o.order_date, o.client_id,
       concat_ws(' ', u.last_name, u.first_name, u.middle_name) AS client_name,
       SUM(oi.quantity * oi.unit_price) AS total
  FROM orders o
  JOIN users u ON u.id = o.client_id
  JOIN order_items oi ON oi.order_id = o.id
 GROUP BY o.id, u.id;
