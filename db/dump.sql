--
-- PostgreSQL database dump
--


-- Dumped from database version 16.16 (Ubuntu 16.16-0ubuntu0.24.04.1)
-- Dumped by pg_dump version 16.16 (Ubuntu 16.16-0ubuntu0.24.04.1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: apply_order_item_stock(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.apply_order_item_stock() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: check_order_not_empty(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.check_order_not_empty() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: sync_base_price(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.sync_base_price() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    target INTEGER;
BEGIN
    IF TG_OP = 'DELETE' THEN target := OLD.model_id; ELSE target := NEW.model_id; END IF;
    UPDATE models
       SET base_price = COALESCE((SELECT MIN(price) FROM stock_items WHERE model_id = target), base_price)
     WHERE id = target;
    RETURN NULL;
END $$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: categories; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.categories (
    id integer NOT NULL,
    name character varying(100) NOT NULL
);


--
-- Name: categories_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.categories_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: categories_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.categories_id_seq OWNED BY public.categories.id;


--
-- Name: manufacturers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.manufacturers (
    id integer NOT NULL,
    name character varying(100) NOT NULL
);


--
-- Name: manufacturers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.manufacturers_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: manufacturers_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.manufacturers_id_seq OWNED BY public.manufacturers.id;


--
-- Name: models; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.models (
    id integer NOT NULL,
    name character varying(150) NOT NULL,
    manufacturer_id integer NOT NULL,
    subcategory_id integer NOT NULL,
    image character varying(255),
    description text NOT NULL,
    composition text NOT NULL,
    base_price numeric(10,2) NOT NULL,
    unit character varying(10) DEFAULT 'шт.'::character varying NOT NULL,
    CONSTRAINT models_base_price_check CHECK ((base_price >= (0)::numeric))
);


--
-- Name: models_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.models_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: models_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.models_id_seq OWNED BY public.models.id;


--
-- Name: order_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_items (
    order_id integer NOT NULL,
    item_id integer NOT NULL,
    quantity integer NOT NULL,
    unit_price numeric(10,2) NOT NULL,
    CONSTRAINT order_items_quantity_check CHECK ((quantity > 0)),
    CONSTRAINT order_items_unit_price_check CHECK ((unit_price >= (0)::numeric))
);


--
-- Name: orders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.orders (
    id integer NOT NULL,
    order_date date DEFAULT CURRENT_DATE NOT NULL,
    client_id integer NOT NULL
);


--
-- Name: orders_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.orders_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: orders_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.orders_id_seq OWNED BY public.orders.id;


--
-- Name: roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roles (
    id integer NOT NULL,
    name character varying(50) NOT NULL
);


--
-- Name: roles_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.roles_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: roles_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.roles_id_seq OWNED BY public.roles.id;


--
-- Name: stock_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_items (
    id integer NOT NULL,
    model_id integer NOT NULL,
    variant_id integer NOT NULL,
    available_quantity integer NOT NULL,
    price numeric(10,2) NOT NULL,
    CONSTRAINT stock_items_available_quantity_check CHECK ((available_quantity >= 0)),
    CONSTRAINT stock_items_price_check CHECK ((price >= (0)::numeric))
);


--
-- Name: stock_items_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.stock_items_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: stock_items_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.stock_items_id_seq OWNED BY public.stock_items.id;


--
-- Name: subcategories; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.subcategories (
    id integer NOT NULL,
    category_id integer NOT NULL,
    name character varying(100) NOT NULL
);


--
-- Name: subcategories_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.subcategories_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: subcategories_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.subcategories_id_seq OWNED BY public.subcategories.id;


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id integer NOT NULL,
    login character varying(50) NOT NULL,
    last_name character varying(100) NOT NULL,
    first_name character varying(100) NOT NULL,
    middle_name character varying(100),
    role_id integer NOT NULL
);


--
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.users_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: users_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.users_id_seq OWNED BY public.users.id;


--
-- Name: v_orders; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_orders AS
SELECT
    NULL::integer AS id,
    NULL::date AS order_date,
    NULL::integer AS client_id,
    NULL::text AS client_name,
    NULL::numeric AS total;


--
-- Name: variants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.variants (
    id integer NOT NULL,
    name character varying(50) NOT NULL
);


--
-- Name: variants_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.variants_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: variants_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.variants_id_seq OWNED BY public.variants.id;


--
-- Name: categories id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories ALTER COLUMN id SET DEFAULT nextval('public.categories_id_seq'::regclass);


--
-- Name: manufacturers id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manufacturers ALTER COLUMN id SET DEFAULT nextval('public.manufacturers_id_seq'::regclass);


--
-- Name: models id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.models ALTER COLUMN id SET DEFAULT nextval('public.models_id_seq'::regclass);


--
-- Name: orders id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.orders ALTER COLUMN id SET DEFAULT nextval('public.orders_id_seq'::regclass);


--
-- Name: roles id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles ALTER COLUMN id SET DEFAULT nextval('public.roles_id_seq'::regclass);


--
-- Name: stock_items id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_items ALTER COLUMN id SET DEFAULT nextval('public.stock_items_id_seq'::regclass);


--
-- Name: subcategories id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subcategories ALTER COLUMN id SET DEFAULT nextval('public.subcategories_id_seq'::regclass);


--
-- Name: users id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users ALTER COLUMN id SET DEFAULT nextval('public.users_id_seq'::regclass);


--
-- Name: variants id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.variants ALTER COLUMN id SET DEFAULT nextval('public.variants_id_seq'::regclass);


--
-- Data for Name: categories; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.categories VALUES (1, 'Игровые мыши');
INSERT INTO public.categories VALUES (2, 'Клавиатуры');
INSERT INTO public.categories VALUES (3, 'Гарнитуры');
INSERT INTO public.categories VALUES (4, 'Коврики для мыши');


--
-- Data for Name: manufacturers; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.manufacturers VALUES (1, 'Пиксель');
INSERT INTO public.manufacturers VALUES (2, 'КиберФорма');
INSERT INTO public.manufacturers VALUES (3, 'Арена');
INSERT INTO public.manufacturers VALUES (4, 'ГеймЛайн');


--
-- Data for Name: models; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.models VALUES (1, 'Мышь Arena', 1, 1, 'IMG_21_001.png', 'Мышь Arena. Категория: Игровые мыши. Тип: Проводные. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; оптический сенсор; USB-кабель', 1490.00, 'шт.');
INSERT INTO public.models VALUES (2, 'Мышь Pixel', 2, 1, 'IMG_21_002.png', 'Мышь Pixel. Категория: Игровые мыши. Тип: Проводные. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; оптический сенсор; USB-кабель', 1790.00, 'шт.');
INSERT INTO public.models VALUES (3, 'Мышь Target', 3, 1, 'IMG_21_003.png', 'Мышь Target. Категория: Игровые мыши. Тип: Проводные. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; оптический сенсор; USB-кабель', 2090.00, 'шт.');
INSERT INTO public.models VALUES (4, 'Мышь Strike', 4, 1, 'IMG_21_004.png', 'Мышь Strike. Категория: Игровые мыши. Тип: Проводные. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; оптический сенсор; USB-кабель', 2390.00, 'шт.');
INSERT INTO public.models VALUES (5, 'Мышь Focus', 1, 1, 'IMG_21_005.png', 'Мышь Focus. Категория: Игровые мыши. Тип: Проводные. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; оптический сенсор; USB-кабель', 2690.00, 'шт.');
INSERT INTO public.models VALUES (6, 'Мышь Aim', 2, 1, 'IMG_21_006.png', 'Мышь Aim. Категория: Игровые мыши. Тип: Проводные. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; оптический сенсор; USB-кабель', 2990.00, 'шт.');
INSERT INTO public.models VALUES (7, 'Мышь Pro', 3, 1, 'IMG_21_007.png', 'Мышь Pro. Категория: Игровые мыши. Тип: Проводные. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; оптический сенсор; USB-кабель', 3290.00, 'шт.');
INSERT INTO public.models VALUES (8, 'Мышь Light', 4, 1, 'IMG_21_008.png', 'Мышь Light. Категория: Игровые мыши. Тип: Проводные. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; оптический сенсор; USB-кабель', 3590.00, 'шт.');
INSERT INTO public.models VALUES (9, 'Клавиатура Arena', 1, 2, 'IMG_21_009.png', 'Клавиатура Arena. Категория: Клавиатуры. Тип: Механические. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; механические переключатели; электронная плата', 3990.00, 'шт.');
INSERT INTO public.models VALUES (10, 'Клавиатура Pixel', 2, 2, 'IMG_21_010.png', 'Клавиатура Pixel. Категория: Клавиатуры. Тип: Механические. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; механические переключатели; электронная плата', 4540.00, 'шт.');
INSERT INTO public.models VALUES (11, 'Клавиатура Strike', 3, 2, 'IMG_21_011.png', 'Клавиатура Strike. Категория: Клавиатуры. Тип: Механические. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; механические переключатели; электронная плата', 5090.00, 'шт.');
INSERT INTO public.models VALUES (12, 'Клавиатура Pro', 4, 2, 'IMG_21_012.png', 'Клавиатура Pro. Категория: Клавиатуры. Тип: Механические. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; механические переключатели; электронная плата', 5640.00, 'шт.');
INSERT INTO public.models VALUES (13, 'Клавиатура Key', 1, 2, 'IMG_21_013.png', 'Клавиатура Key. Категория: Клавиатуры. Тип: Механические. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; механические переключатели; электронная плата', 6190.00, 'шт.');
INSERT INTO public.models VALUES (14, 'Клавиатура Line', 2, 2, 'IMG_21_014.png', 'Клавиатура Line. Категория: Клавиатуры. Тип: Механические. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; механические переключатели; электронная плата', 6740.00, 'шт.');
INSERT INTO public.models VALUES (15, 'Клавиатура Focus', 3, 2, 'IMG_21_015.png', 'Клавиатура Focus. Категория: Клавиатуры. Тип: Механические. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; механические переключатели; электронная плата', 7290.00, 'шт.');
INSERT INTO public.models VALUES (16, 'Клавиатура Light', 4, 2, 'IMG_21_016.png', 'Клавиатура Light. Категория: Клавиатуры. Тип: Механические. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластиковый корпус; механические переключатели; электронная плата', 7840.00, 'шт.');
INSERT INTO public.models VALUES (17, 'Гарнитура Arena', 1, 3, 'IMG_21_017.png', 'Гарнитура Arena. Категория: Гарнитуры. Тип: Игровые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластик; динамики; микрофон; текстильные амбушюры', 2490.00, 'шт.');
INSERT INTO public.models VALUES (18, 'Гарнитура Team', 2, 3, 'IMG_21_018.png', 'Гарнитура Team. Категория: Гарнитуры. Тип: Игровые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластик; динамики; микрофон; текстильные амбушюры', 2890.00, 'шт.');
INSERT INTO public.models VALUES (19, 'Гарнитура Voice', 3, 3, 'IMG_21_019.png', 'Гарнитура Voice. Категория: Гарнитуры. Тип: Игровые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластик; динамики; микрофон; текстильные амбушюры', 3290.00, 'шт.');
INSERT INTO public.models VALUES (20, 'Гарнитура Strike', 4, 3, 'IMG_21_020.png', 'Гарнитура Strike. Категория: Гарнитуры. Тип: Игровые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластик; динамики; микрофон; текстильные амбушюры', 3690.00, 'шт.');
INSERT INTO public.models VALUES (21, 'Гарнитура Sound', 1, 3, 'IMG_21_021.png', 'Гарнитура Sound. Категория: Гарнитуры. Тип: Игровые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластик; динамики; микрофон; текстильные амбушюры', 4090.00, 'шт.');
INSERT INTO public.models VALUES (22, 'Гарнитура Pro', 2, 3, 'IMG_21_022.png', 'Гарнитура Pro. Категория: Гарнитуры. Тип: Игровые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластик; динамики; микрофон; текстильные амбушюры', 4490.00, 'шт.');
INSERT INTO public.models VALUES (23, 'Гарнитура Focus', 3, 3, 'IMG_21_023.png', 'Гарнитура Focus. Категория: Гарнитуры. Тип: Игровые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластик; динамики; микрофон; текстильные амбушюры', 4890.00, 'шт.');
INSERT INTO public.models VALUES (24, 'Гарнитура Light', 4, 3, 'IMG_21_024.png', 'Гарнитура Light. Категория: Гарнитуры. Тип: Игровые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Пластик; динамики; микрофон; текстильные амбушюры', 5290.00, 'шт.');
INSERT INTO public.models VALUES (25, 'Коврик Arena', 1, 4, 'IMG_21_025.png', 'Коврик Arena. Категория: Коврики для мыши. Тип: Тканевые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Тканевая поверхность; резиновая основа', 590.00, 'шт.');
INSERT INTO public.models VALUES (26, 'Коврик Pixel', 2, 4, 'IMG_21_026.png', 'Коврик Pixel. Категория: Коврики для мыши. Тип: Тканевые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Тканевая поверхность; резиновая основа', 710.00, 'шт.');
INSERT INTO public.models VALUES (27, 'Коврик Target', 3, 4, 'IMG_21_027.png', 'Коврик Target. Категория: Коврики для мыши. Тип: Тканевые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Тканевая поверхность; резиновая основа', 830.00, 'шт.');
INSERT INTO public.models VALUES (28, 'Коврик Line', 4, 4, 'IMG_21_028.png', 'Коврик Line. Категория: Коврики для мыши. Тип: Тканевые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Тканевая поверхность; резиновая основа', 950.00, 'шт.');
INSERT INTO public.models VALUES (29, 'Коврик Aim', 1, 4, 'IMG_21_029.png', 'Коврик Aim. Категория: Коврики для мыши. Тип: Тканевые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Тканевая поверхность; резиновая основа', 1070.00, 'шт.');
INSERT INTO public.models VALUES (30, 'Коврик Pro', 2, 4, 'IMG_21_030.png', 'Коврик Pro. Категория: Коврики для мыши. Тип: Тканевые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Тканевая поверхность; резиновая основа', 1190.00, 'шт.');
INSERT INTO public.models VALUES (31, 'Коврик Focus', 3, 4, NULL, 'Коврик Focus. Категория: Коврики для мыши. Тип: Тканевые. Единица заказа: шт.. Доступные варианты: Чёрный, Белый, Красный.', 'Тканевая поверхность; резиновая основа', 1310.00, 'шт.');


--
-- Data for Name: order_items; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.order_items VALUES (1, 1, 2, 1490.00);
INSERT INTO public.order_items VALUES (1, 5, 1, 1790.00);
INSERT INTO public.order_items VALUES (2, 7, 1, 2090.00);
INSERT INTO public.order_items VALUES (2, 11, 2, 2390.00);
INSERT INTO public.order_items VALUES (3, 13, 2, 2590.00);
INSERT INTO public.order_items VALUES (3, 17, 1, 2890.00);
INSERT INTO public.order_items VALUES (4, 19, 1, 3290.00);
INSERT INTO public.order_items VALUES (4, 23, 2, 3590.00);
INSERT INTO public.order_items VALUES (5, 25, 2, 3990.00);
INSERT INTO public.order_items VALUES (5, 29, 1, 4540.00);
INSERT INTO public.order_items VALUES (6, 31, 1, 5090.00);
INSERT INTO public.order_items VALUES (6, 35, 2, 5640.00);
INSERT INTO public.order_items VALUES (7, 37, 2, 6190.00);
INSERT INTO public.order_items VALUES (7, 41, 1, 6740.00);
INSERT INTO public.order_items VALUES (8, 43, 1, 7290.00);
INSERT INTO public.order_items VALUES (8, 47, 2, 7840.00);
INSERT INTO public.order_items VALUES (9, 49, 2, 2490.00);
INSERT INTO public.order_items VALUES (9, 53, 1, 2890.00);
INSERT INTO public.order_items VALUES (10, 55, 1, 3290.00);
INSERT INTO public.order_items VALUES (10, 59, 2, 3690.00);
INSERT INTO public.order_items VALUES (11, 61, 2, 4090.00);
INSERT INTO public.order_items VALUES (11, 65, 1, 4490.00);
INSERT INTO public.order_items VALUES (12, 67, 1, 4890.00);
INSERT INTO public.order_items VALUES (12, 71, 2, 5290.00);
INSERT INTO public.order_items VALUES (13, 73, 2, 590.00);
INSERT INTO public.order_items VALUES (13, 77, 1, 710.00);
INSERT INTO public.order_items VALUES (14, 79, 1, 830.00);
INSERT INTO public.order_items VALUES (14, 2, 2, 1490.00);
INSERT INTO public.order_items VALUES (15, 4, 2, 1790.00);
INSERT INTO public.order_items VALUES (15, 8, 1, 2090.00);


--
-- Data for Name: orders; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.orders VALUES (1, '2026-04-04', 4);
INSERT INTO public.orders VALUES (2, '2026-04-06', 5);
INSERT INTO public.orders VALUES (3, '2026-04-08', 6);
INSERT INTO public.orders VALUES (4, '2026-04-10', 7);
INSERT INTO public.orders VALUES (5, '2026-04-12', 8);
INSERT INTO public.orders VALUES (6, '2026-04-14', 9);
INSERT INTO public.orders VALUES (7, '2026-04-16', 10);
INSERT INTO public.orders VALUES (8, '2026-04-18', 11);
INSERT INTO public.orders VALUES (9, '2026-04-20', 12);
INSERT INTO public.orders VALUES (10, '2026-04-22', 13);
INSERT INTO public.orders VALUES (11, '2026-04-24', 14);
INSERT INTO public.orders VALUES (12, '2026-04-26', 15);
INSERT INTO public.orders VALUES (13, '2026-04-28', 16);
INSERT INTO public.orders VALUES (14, '2026-04-30', 17);
INSERT INTO public.orders VALUES (15, '2026-05-02', 18);


--
-- Data for Name: roles; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.roles VALUES (1, 'Администратор');
INSERT INTO public.roles VALUES (2, 'Менеджер');
INSERT INTO public.roles VALUES (3, 'Авторизованный пользователь');


--
-- Data for Name: stock_items; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.stock_items VALUES (1, 1, 1, 5, 1490.00);
INSERT INTO public.stock_items VALUES (2, 1, 2, 10, 1490.00);
INSERT INTO public.stock_items VALUES (3, 1, 3, 15, 1490.00);
INSERT INTO public.stock_items VALUES (4, 2, 1, 8, 1790.00);
INSERT INTO public.stock_items VALUES (5, 2, 2, 13, 1790.00);
INSERT INTO public.stock_items VALUES (6, 2, 3, 18, 1790.00);
INSERT INTO public.stock_items VALUES (7, 3, 1, 11, 2090.00);
INSERT INTO public.stock_items VALUES (8, 3, 2, 16, 2090.00);
INSERT INTO public.stock_items VALUES (9, 3, 3, 21, 2090.00);
INSERT INTO public.stock_items VALUES (10, 4, 1, 14, 2390.00);
INSERT INTO public.stock_items VALUES (11, 4, 2, 19, 2390.00);
INSERT INTO public.stock_items VALUES (12, 4, 3, 24, 2390.00);
INSERT INTO public.stock_items VALUES (13, 5, 1, 17, 2690.00);
INSERT INTO public.stock_items VALUES (14, 5, 2, 22, 2690.00);
INSERT INTO public.stock_items VALUES (15, 5, 3, 27, 2690.00);
INSERT INTO public.stock_items VALUES (16, 6, 1, 20, 2990.00);
INSERT INTO public.stock_items VALUES (17, 6, 2, 25, 2990.00);
INSERT INTO public.stock_items VALUES (18, 6, 3, 6, 2990.00);
INSERT INTO public.stock_items VALUES (19, 7, 1, 23, 3290.00);
INSERT INTO public.stock_items VALUES (20, 7, 2, 28, 3290.00);
INSERT INTO public.stock_items VALUES (21, 7, 3, 9, 3290.00);
INSERT INTO public.stock_items VALUES (22, 8, 1, 26, 3590.00);
INSERT INTO public.stock_items VALUES (23, 8, 2, 7, 3590.00);
INSERT INTO public.stock_items VALUES (24, 8, 3, 12, 3590.00);
INSERT INTO public.stock_items VALUES (25, 9, 1, 5, 3990.00);
INSERT INTO public.stock_items VALUES (26, 9, 2, 10, 3990.00);
INSERT INTO public.stock_items VALUES (27, 9, 3, 15, 3990.00);
INSERT INTO public.stock_items VALUES (28, 10, 1, 8, 4540.00);
INSERT INTO public.stock_items VALUES (29, 10, 2, 13, 4540.00);
INSERT INTO public.stock_items VALUES (30, 10, 3, 18, 4540.00);
INSERT INTO public.stock_items VALUES (31, 11, 1, 11, 5090.00);
INSERT INTO public.stock_items VALUES (32, 11, 2, 16, 5090.00);
INSERT INTO public.stock_items VALUES (33, 11, 3, 21, 5090.00);
INSERT INTO public.stock_items VALUES (34, 12, 1, 14, 5640.00);
INSERT INTO public.stock_items VALUES (35, 12, 2, 19, 5640.00);
INSERT INTO public.stock_items VALUES (36, 12, 3, 24, 5640.00);
INSERT INTO public.stock_items VALUES (37, 13, 1, 17, 6190.00);
INSERT INTO public.stock_items VALUES (38, 13, 2, 22, 6190.00);
INSERT INTO public.stock_items VALUES (39, 13, 3, 27, 6190.00);
INSERT INTO public.stock_items VALUES (40, 14, 1, 20, 6740.00);
INSERT INTO public.stock_items VALUES (41, 14, 2, 25, 6740.00);
INSERT INTO public.stock_items VALUES (42, 14, 3, 6, 6740.00);
INSERT INTO public.stock_items VALUES (43, 15, 1, 23, 7290.00);
INSERT INTO public.stock_items VALUES (44, 15, 2, 28, 7290.00);
INSERT INTO public.stock_items VALUES (45, 15, 3, 9, 7290.00);
INSERT INTO public.stock_items VALUES (46, 16, 1, 26, 7840.00);
INSERT INTO public.stock_items VALUES (47, 16, 2, 7, 7840.00);
INSERT INTO public.stock_items VALUES (48, 16, 3, 12, 7840.00);
INSERT INTO public.stock_items VALUES (49, 17, 1, 5, 2490.00);
INSERT INTO public.stock_items VALUES (50, 17, 2, 10, 2490.00);
INSERT INTO public.stock_items VALUES (51, 17, 3, 15, 2490.00);
INSERT INTO public.stock_items VALUES (52, 18, 1, 8, 2890.00);
INSERT INTO public.stock_items VALUES (53, 18, 2, 13, 2890.00);
INSERT INTO public.stock_items VALUES (54, 18, 3, 18, 2890.00);
INSERT INTO public.stock_items VALUES (55, 19, 1, 11, 3290.00);
INSERT INTO public.stock_items VALUES (56, 19, 2, 16, 3290.00);
INSERT INTO public.stock_items VALUES (57, 19, 3, 21, 3290.00);
INSERT INTO public.stock_items VALUES (58, 20, 1, 14, 3690.00);
INSERT INTO public.stock_items VALUES (59, 20, 2, 19, 3690.00);
INSERT INTO public.stock_items VALUES (60, 20, 3, 24, 3690.00);
INSERT INTO public.stock_items VALUES (61, 21, 1, 17, 4090.00);
INSERT INTO public.stock_items VALUES (62, 21, 2, 22, 4090.00);
INSERT INTO public.stock_items VALUES (63, 21, 3, 27, 4090.00);
INSERT INTO public.stock_items VALUES (64, 22, 1, 20, 4490.00);
INSERT INTO public.stock_items VALUES (65, 22, 2, 25, 4490.00);
INSERT INTO public.stock_items VALUES (66, 22, 3, 6, 4490.00);
INSERT INTO public.stock_items VALUES (67, 23, 1, 23, 4890.00);
INSERT INTO public.stock_items VALUES (68, 23, 2, 28, 4890.00);
INSERT INTO public.stock_items VALUES (69, 23, 3, 9, 4890.00);
INSERT INTO public.stock_items VALUES (70, 24, 1, 26, 5290.00);
INSERT INTO public.stock_items VALUES (71, 24, 2, 7, 5290.00);
INSERT INTO public.stock_items VALUES (72, 24, 3, 12, 5290.00);
INSERT INTO public.stock_items VALUES (73, 25, 1, 5, 590.00);
INSERT INTO public.stock_items VALUES (74, 25, 2, 10, 590.00);
INSERT INTO public.stock_items VALUES (75, 25, 3, 15, 590.00);
INSERT INTO public.stock_items VALUES (76, 26, 1, 8, 710.00);
INSERT INTO public.stock_items VALUES (77, 26, 2, 13, 710.00);
INSERT INTO public.stock_items VALUES (78, 26, 3, 18, 710.00);
INSERT INTO public.stock_items VALUES (79, 27, 1, 11, 830.00);
INSERT INTO public.stock_items VALUES (80, 27, 2, 16, 830.00);
INSERT INTO public.stock_items VALUES (81, 27, 3, 21, 830.00);
INSERT INTO public.stock_items VALUES (82, 28, 1, 2, 950.00);
INSERT INTO public.stock_items VALUES (83, 28, 2, 1, 950.00);
INSERT INTO public.stock_items VALUES (84, 28, 3, 1, 950.00);
INSERT INTO public.stock_items VALUES (85, 29, 1, 1, 1070.00);
INSERT INTO public.stock_items VALUES (86, 29, 2, 1, 1070.00);
INSERT INTO public.stock_items VALUES (87, 29, 3, 1, 1070.00);
INSERT INTO public.stock_items VALUES (88, 30, 1, 1, 1190.00);
INSERT INTO public.stock_items VALUES (89, 30, 2, 0, 1190.00);
INSERT INTO public.stock_items VALUES (90, 30, 3, 1, 1190.00);
INSERT INTO public.stock_items VALUES (91, 31, 1, 0, 1310.00);
INSERT INTO public.stock_items VALUES (92, 31, 2, 0, 1310.00);
INSERT INTO public.stock_items VALUES (93, 31, 3, 0, 1310.00);


--
-- Data for Name: subcategories; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.subcategories VALUES (1, 1, 'Проводные');
INSERT INTO public.subcategories VALUES (2, 2, 'Механические');
INSERT INTO public.subcategories VALUES (3, 3, 'Игровые');
INSERT INTO public.subcategories VALUES (4, 4, 'Тканевые');


--
-- Data for Name: users; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.users VALUES (1, 'admin', 'Иванов', 'Иван', 'Сергеевич', 1);
INSERT INTO public.users VALUES (2, 'manager1', 'Петров', 'Пётр', 'Алексеевич', 2);
INSERT INTO public.users VALUES (3, 'manager2', 'Смирнова', 'Ольга', 'Викторовна', 2);
INSERT INTO public.users VALUES (4, 'client01', 'Сидоров', 'Алексей', 'Иванович', 3);
INSERT INTO public.users VALUES (5, 'client02', 'Кузнецова', 'Анна', 'Ивановна', 3);
INSERT INTO public.users VALUES (6, 'client03', 'Орлов', 'Алексей', 'Иванович', 3);
INSERT INTO public.users VALUES (7, 'client04', 'Новикова', 'Анна', 'Ивановна', 3);
INSERT INTO public.users VALUES (8, 'client05', 'Морозов', 'Алексей', 'Иванович', 3);
INSERT INTO public.users VALUES (9, 'client06', 'Волкова', 'Анна', 'Ивановна', 3);
INSERT INTO public.users VALUES (10, 'client07', 'Соколов', 'Алексей', 'Иванович', 3);
INSERT INTO public.users VALUES (11, 'client08', 'Лебедева', 'Анна', 'Ивановна', 3);
INSERT INTO public.users VALUES (12, 'client09', 'Попов', 'Алексей', 'Иванович', 3);
INSERT INTO public.users VALUES (13, 'client10', 'Егорова', 'Анна', 'Ивановна', 3);
INSERT INTO public.users VALUES (14, 'client11', 'Зайцев', 'Алексей', 'Иванович', 3);
INSERT INTO public.users VALUES (15, 'client12', 'Павлова', 'Анна', 'Ивановна', 3);
INSERT INTO public.users VALUES (16, 'client13', 'Семёнов', 'Алексей', 'Иванович', 3);
INSERT INTO public.users VALUES (17, 'client14', 'Фёдорова', 'Анна', 'Ивановна', 3);
INSERT INTO public.users VALUES (18, 'client15', 'Козлов', 'Алексей', 'Иванович', 3);
INSERT INTO public.users VALUES (19, 'client16', 'Макарова', 'Анна', 'Ивановна', 3);
INSERT INTO public.users VALUES (20, 'client17', 'Белов', 'Алексей', 'Иванович', 3);


--
-- Data for Name: variants; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.variants VALUES (1, 'Чёрный');
INSERT INTO public.variants VALUES (2, 'Белый');
INSERT INTO public.variants VALUES (3, 'Красный');


--
-- Name: categories_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.categories_id_seq', 4, true);


--
-- Name: manufacturers_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.manufacturers_id_seq', 4, true);


--
-- Name: models_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.models_id_seq', 31, true);


--
-- Name: orders_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.orders_id_seq', 15, true);


--
-- Name: roles_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.roles_id_seq', 3, true);


--
-- Name: stock_items_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.stock_items_id_seq', 93, true);


--
-- Name: subcategories_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.subcategories_id_seq', 4, true);


--
-- Name: users_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.users_id_seq', 20, true);


--
-- Name: variants_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.variants_id_seq', 3, true);


--
-- Name: categories categories_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories
    ADD CONSTRAINT categories_name_key UNIQUE (name);


--
-- Name: categories categories_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories
    ADD CONSTRAINT categories_pkey PRIMARY KEY (id);


--
-- Name: manufacturers manufacturers_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manufacturers
    ADD CONSTRAINT manufacturers_name_key UNIQUE (name);


--
-- Name: manufacturers manufacturers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manufacturers
    ADD CONSTRAINT manufacturers_pkey PRIMARY KEY (id);


--
-- Name: models models_name_manufacturer_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.models
    ADD CONSTRAINT models_name_manufacturer_id_key UNIQUE (name, manufacturer_id);


--
-- Name: models models_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.models
    ADD CONSTRAINT models_pkey PRIMARY KEY (id);


--
-- Name: order_items order_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT order_items_pkey PRIMARY KEY (order_id, item_id);


--
-- Name: orders orders_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_pkey PRIMARY KEY (id);


--
-- Name: roles roles_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT roles_name_key UNIQUE (name);


--
-- Name: roles roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT roles_pkey PRIMARY KEY (id);


--
-- Name: stock_items stock_items_model_id_variant_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_items
    ADD CONSTRAINT stock_items_model_id_variant_id_key UNIQUE (model_id, variant_id);


--
-- Name: stock_items stock_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_items
    ADD CONSTRAINT stock_items_pkey PRIMARY KEY (id);


--
-- Name: subcategories subcategories_category_id_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subcategories
    ADD CONSTRAINT subcategories_category_id_name_key UNIQUE (category_id, name);


--
-- Name: subcategories subcategories_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subcategories
    ADD CONSTRAINT subcategories_pkey PRIMARY KEY (id);


--
-- Name: users users_login_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_login_key UNIQUE (login);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: variants variants_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.variants
    ADD CONSTRAINT variants_name_key UNIQUE (name);


--
-- Name: variants variants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.variants
    ADD CONSTRAINT variants_pkey PRIMARY KEY (id);


--
-- Name: idx_order_items_item; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_order_items_item ON public.order_items USING btree (item_id);


--
-- Name: idx_orders_client; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_orders_client ON public.orders USING btree (client_id);


--
-- Name: v_orders _RETURN; Type: RULE; Schema: public; Owner: -
--

CREATE OR REPLACE VIEW public.v_orders AS
 SELECT o.id,
    o.order_date,
    o.client_id,
    concat_ws(' '::text, u.last_name, u.first_name, u.middle_name) AS client_name,
    sum(((oi.quantity)::numeric * oi.unit_price)) AS total
   FROM ((public.orders o
     JOIN public.users u ON ((u.id = o.client_id)))
     JOIN public.order_items oi ON ((oi.order_id = o.id)))
  GROUP BY o.id, u.id;


--
-- Name: order_items trg_order_items_not_empty; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER trg_order_items_not_empty AFTER DELETE OR UPDATE OF order_id ON public.order_items DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.check_order_not_empty();


--
-- Name: order_items trg_order_items_stock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_order_items_stock AFTER INSERT OR DELETE OR UPDATE ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.apply_order_item_stock();


--
-- Name: orders trg_orders_not_empty; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER trg_orders_not_empty AFTER INSERT ON public.orders DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.check_order_not_empty();


--
-- Name: stock_items trg_stock_base_price; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_stock_base_price AFTER INSERT OR DELETE OR UPDATE OF price ON public.stock_items FOR EACH ROW EXECUTE FUNCTION public.sync_base_price();


--
-- Name: models models_manufacturer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.models
    ADD CONSTRAINT models_manufacturer_id_fkey FOREIGN KEY (manufacturer_id) REFERENCES public.manufacturers(id);


--
-- Name: models models_subcategory_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.models
    ADD CONSTRAINT models_subcategory_id_fkey FOREIGN KEY (subcategory_id) REFERENCES public.subcategories(id);


--
-- Name: order_items order_items_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT order_items_item_id_fkey FOREIGN KEY (item_id) REFERENCES public.stock_items(id);


--
-- Name: order_items order_items_order_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT order_items_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;


--
-- Name: orders orders_client_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_client_id_fkey FOREIGN KEY (client_id) REFERENCES public.users(id);


--
-- Name: stock_items stock_items_model_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_items
    ADD CONSTRAINT stock_items_model_id_fkey FOREIGN KEY (model_id) REFERENCES public.models(id);


--
-- Name: stock_items stock_items_variant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_items
    ADD CONSTRAINT stock_items_variant_id_fkey FOREIGN KEY (variant_id) REFERENCES public.variants(id);


--
-- Name: subcategories subcategories_category_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subcategories
    ADD CONSTRAINT subcategories_category_id_fkey FOREIGN KEY (category_id) REFERENCES public.categories(id);


--
-- Name: users users_role_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_role_id_fkey FOREIGN KEY (role_id) REFERENCES public.roles(id);


--
-- PostgreSQL database dump complete
--


