-- =====================================================================
--  Аналитическая модель: схема «ЗВЕЗДА» (схема dwh)
--  Факт: продажи (одна строка = одна позиция заказа)
--  Измерения: дата, покупатель, книга, способ оплаты, статус заказа
-- =====================================================================
DROP SCHEMA IF EXISTS dwh CASCADE;
CREATE SCHEMA dwh;
SET search_path TO dwh;

-- ---------------------------------------------------------------------
-- Измерение «Дата» (календарь)
-- ---------------------------------------------------------------------
CREATE TABLE dim_date (
    date_key     INT         PRIMARY KEY,          -- формат YYYYMMDD
    full_date    DATE        NOT NULL UNIQUE,
    day          SMALLINT    NOT NULL,
    month        SMALLINT    NOT NULL,
    month_name   VARCHAR(15) NOT NULL,
    quarter      SMALLINT    NOT NULL,
    year         SMALLINT    NOT NULL,
    day_of_week  SMALLINT    NOT NULL,             -- 1 = понедельник
    is_weekend   BOOLEAN     NOT NULL
);

-- ---------------------------------------------------------------------
-- Измерение «Покупатель» (денормализовано: город основного адреса)
-- ---------------------------------------------------------------------
CREATE TABLE dim_customer (
    customer_key   SERIAL       PRIMARY KEY,       -- суррогатный ключ
    customer_id    INT          NOT NULL UNIQUE,   -- ключ из OLTP
    full_name      VARCHAR(101) NOT NULL,
    email          VARCHAR(100) NOT NULL,
    city           VARCHAR(60),
    age_group      VARCHAR(10),
    registered_on  DATE         NOT NULL
);

-- ---------------------------------------------------------------------
-- Измерение «Книга» (денормализовано: категория, родительская
-- категория, издательство, авторы — всё в одной таблице)
-- ---------------------------------------------------------------------
CREATE TABLE dim_book (
    book_key       SERIAL       PRIMARY KEY,
    book_id        INT          NOT NULL UNIQUE,
    isbn           VARCHAR(17)  NOT NULL,
    title          VARCHAR(200) NOT NULL,
    authors        VARCHAR(300),
    category       VARCHAR(80)  NOT NULL,
    root_category  VARCHAR(80)  NOT NULL,
    publisher      VARCHAR(100) NOT NULL,
    publish_year   SMALLINT     NOT NULL,
    price_segment  VARCHAR(10)  NOT NULL            -- эконом / средний / премиум
);

-- ---------------------------------------------------------------------
-- Измерение «Способ оплаты»
-- ---------------------------------------------------------------------
CREATE TABLE dim_payment_method (
    payment_method_key SERIAL      PRIMARY KEY,
    method_code        VARCHAR(20) NOT NULL UNIQUE,
    method_name        VARCHAR(40) NOT NULL
);

-- ---------------------------------------------------------------------
-- Измерение «Статус заказа»
-- ---------------------------------------------------------------------
CREATE TABLE dim_order_status (
    status_key   SERIAL      PRIMARY KEY,
    status_code  VARCHAR(20) NOT NULL UNIQUE,
    status_name  VARCHAR(40) NOT NULL,
    is_completed BOOLEAN     NOT NULL              -- учитывать ли в выручке
);

-- ---------------------------------------------------------------------
-- ФАКТ «Продажи»
-- ---------------------------------------------------------------------
CREATE TABLE fact_sales (
    sales_key          BIGSERIAL     PRIMARY KEY,
    date_key           INT           NOT NULL REFERENCES dim_date(date_key),
    customer_key       INT           NOT NULL REFERENCES dim_customer(customer_key),
    book_key           INT           NOT NULL REFERENCES dim_book(book_key),
    payment_method_key INT           REFERENCES dim_payment_method(payment_method_key), -- NULL = не оплачен
    status_key         INT           NOT NULL REFERENCES dim_order_status(status_key),
    order_id           INT           NOT NULL,     -- вырожденное измерение
    -- меры
    quantity           INT           NOT NULL CHECK (quantity > 0),
    unit_price         NUMERIC(10,2) NOT NULL,
    gross_amount       NUMERIC(12,2) NOT NULL,     -- quantity * unit_price
    discount_amount    NUMERIC(12,2) NOT NULL,
    net_amount         NUMERIC(12,2) NOT NULL,     -- gross - discount
    UNIQUE (order_id, book_key)
);
CREATE INDEX idx_fact_sales_date     ON fact_sales(date_key);
CREATE INDEX idx_fact_sales_customer ON fact_sales(customer_key);
CREATE INDEX idx_fact_sales_book     ON fact_sales(book_key);

-- =====================================================================
--  ETL: загрузка звезды из нормализованной OLTP-схемы bookstore
-- =====================================================================
INSERT INTO dim_date
SELECT to_char(d, 'YYYYMMDD')::int, d::date,
       EXTRACT(day FROM d), EXTRACT(month FROM d),
       (ARRAY['Январь','Февраль','Март','Апрель','Май','Июнь','Июль','Август',
              'Сентябрь','Октябрь','Ноябрь','Декабрь'])[EXTRACT(month FROM d)::int],
       EXTRACT(quarter FROM d), EXTRACT(year FROM d),
       EXTRACT(isodow FROM d), EXTRACT(isodow FROM d) IN (6, 7)
FROM generate_series(DATE '2023-01-01', DATE '2026-12-31', INTERVAL '1 day') AS d;

INSERT INTO dim_customer (customer_id, full_name, email, city, age_group, registered_on)
SELECT c.customer_id, c.first_name || ' ' || c.last_name, c.email, a.city,
       CASE WHEN c.birth_date IS NULL THEN 'н/д'
            WHEN age(c.birth_date) < INTERVAL '25 years' THEN '<25'
            WHEN age(c.birth_date) < INTERVAL '40 years' THEN '25-39'
            WHEN age(c.birth_date) < INTERVAL '55 years' THEN '40-54'
            ELSE '55+' END,
       c.registered_at::date
FROM bookstore.customers c
LEFT JOIN bookstore.addresses a ON a.customer_id = c.customer_id AND a.is_default;

INSERT INTO dim_book (book_id, isbn, title, authors, category, root_category, publisher, publish_year, price_segment)
SELECT b.book_id, b.isbn, b.title,
       (SELECT string_agg(au.first_name || ' ' || au.last_name, ', ' ORDER BY ba.author_order)
          FROM bookstore.book_authors ba JOIN bookstore.authors au USING (author_id)
         WHERE ba.book_id = b.book_id),
       c.name, COALESCE(p.name, c.name), pub.name, b.publish_year,
       CASE WHEN b.price < 600 THEN 'эконом' WHEN b.price < 1500 THEN 'средний' ELSE 'премиум' END
FROM bookstore.books b
JOIN bookstore.categories c   ON c.category_id = b.category_id
LEFT JOIN bookstore.categories p ON p.category_id = c.parent_category_id
JOIN bookstore.publishers pub ON pub.publisher_id = b.publisher_id;

INSERT INTO dim_payment_method (method_code, method_name) VALUES
 ('card', 'Банковская карта'), ('sbp', 'СБП'), ('cash', 'Наличные курьеру'), ('wallet', 'Электронный кошелёк');

INSERT INTO dim_order_status (status_code, status_name, is_completed) VALUES
 ('new', 'Новый', FALSE), ('paid', 'Оплачен', TRUE), ('shipped', 'Отправлен', TRUE),
 ('delivered', 'Доставлен', TRUE), ('cancelled', 'Отменён', FALSE);

INSERT INTO fact_sales (date_key, customer_key, book_key, payment_method_key, status_key, order_id,
                        quantity, unit_price, gross_amount, discount_amount, net_amount)
SELECT to_char(o.order_date, 'YYYYMMDD')::int,
       dc.customer_key, db.book_key, dpm.payment_method_key, ds.status_key, o.order_id,
       oi.quantity, oi.unit_price,
       oi.quantity * oi.unit_price,
       ROUND(oi.quantity * oi.unit_price * oi.discount, 2),
       oi.quantity * oi.unit_price - ROUND(oi.quantity * oi.unit_price * oi.discount, 2)
FROM bookstore.order_items oi
JOIN bookstore.orders o      ON o.order_id = oi.order_id
JOIN dim_customer dc         ON dc.customer_id = o.customer_id
JOIN dim_book db             ON db.book_id = oi.book_id
JOIN dim_order_status ds     ON ds.status_code = o.status
LEFT JOIN bookstore.payments p ON p.order_id = o.order_id
LEFT JOIN dim_payment_method dpm ON dpm.method_code = p.method;

ANALYZE;

-- =====================================================================
--  Пример OLAP-запроса к звезде: выручка по кварталам и корневым
--  категориям в разрезе ценовых сегментов (только завершённые заказы)
-- =====================================================================
SELECT d.year, d.quarter, b.root_category, b.price_segment,
       SUM(f.quantity)             AS books_sold,
       ROUND(SUM(f.net_amount), 0) AS net_revenue,
       COUNT(DISTINCT f.customer_key) AS buyers
FROM fact_sales f
JOIN dim_date d          ON d.date_key   = f.date_key
JOIN dim_book b          ON b.book_key   = f.book_key
JOIN dim_order_status s  ON s.status_key = f.status_key
WHERE s.is_completed AND d.year = 2025
GROUP BY d.year, d.quarter, b.root_category, b.price_segment
ORDER BY d.quarter, net_revenue DESC
LIMIT 12;
