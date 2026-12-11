-- =====================================================================
--  Книжный интернет-магазин «BookStore»
--  DDL-скрипт для PostgreSQL 12+ (модель в 3НФ)
-- =====================================================================

DROP SCHEMA IF EXISTS bookstore CASCADE;
CREATE SCHEMA bookstore;
SET search_path TO bookstore;

-- ---------------------------------------------------------------------
-- 1. Покупатели
-- ---------------------------------------------------------------------
CREATE TABLE customers (
    customer_id   SERIAL       PRIMARY KEY,
    first_name    VARCHAR(50)  NOT NULL,
    last_name     VARCHAR(50)  NOT NULL,
    email         VARCHAR(100) NOT NULL UNIQUE,
    phone         VARCHAR(20)  UNIQUE,
    birth_date    DATE,
    registered_at TIMESTAMP    NOT NULL DEFAULT now(),
    CONSTRAINT chk_customers_email CHECK (email LIKE '%_@_%._%'),
    CONSTRAINT chk_customers_birth CHECK (birth_date IS NULL OR birth_date > DATE '1900-01-01')
);

-- ---------------------------------------------------------------------
-- 2. Адреса доставки (у покупателя может быть несколько адресов)
-- ---------------------------------------------------------------------
CREATE TABLE addresses (
    address_id  SERIAL       PRIMARY KEY,
    customer_id INT          NOT NULL REFERENCES customers(customer_id) ON DELETE CASCADE,
    city        VARCHAR(60)  NOT NULL,
    street      VARCHAR(120) NOT NULL,
    house       VARCHAR(10)  NOT NULL,
    apartment   VARCHAR(10),
    postal_code CHAR(6)      NOT NULL,
    is_default  BOOLEAN      NOT NULL DEFAULT FALSE,
    CONSTRAINT chk_addresses_postal CHECK (postal_code ~ '^[0-9]{6}$')
);
-- у покупателя не более одного адреса «по умолчанию»
CREATE UNIQUE INDEX uq_addresses_default
    ON addresses(customer_id) WHERE is_default;

-- ---------------------------------------------------------------------
-- 3. Категории (иерархия: жанр -> поджанр)
-- ---------------------------------------------------------------------
CREATE TABLE categories (
    category_id        SERIAL      PRIMARY KEY,
    name               VARCHAR(80) NOT NULL UNIQUE,
    parent_category_id INT         REFERENCES categories(category_id) ON DELETE SET NULL,
    CONSTRAINT chk_categories_not_self CHECK (parent_category_id <> category_id)
);

-- ---------------------------------------------------------------------
-- 4. Издательства
-- ---------------------------------------------------------------------
CREATE TABLE publishers (
    publisher_id SERIAL       PRIMARY KEY,
    name         VARCHAR(100) NOT NULL UNIQUE,
    country      VARCHAR(60)  NOT NULL DEFAULT 'Россия',
    website      VARCHAR(120)
);

-- ---------------------------------------------------------------------
-- 5. Авторы
-- ---------------------------------------------------------------------
CREATE TABLE authors (
    author_id  SERIAL      PRIMARY KEY,
    first_name VARCHAR(50) NOT NULL,
    last_name  VARCHAR(50) NOT NULL,
    birth_year SMALLINT,
    country    VARCHAR(60),
    CONSTRAINT chk_authors_birth CHECK (birth_year BETWEEN 1000 AND 2025)
);

-- ---------------------------------------------------------------------
-- 6. Книги (товары)
-- ---------------------------------------------------------------------
CREATE TABLE books (
    book_id        SERIAL        PRIMARY KEY,
    isbn           VARCHAR(17)   NOT NULL UNIQUE,
    title          VARCHAR(200)  NOT NULL,
    category_id    INT           NOT NULL REFERENCES categories(category_id),
    publisher_id   INT           NOT NULL REFERENCES publishers(publisher_id),
    publish_year   SMALLINT      NOT NULL,
    pages          SMALLINT,
    price          NUMERIC(10,2) NOT NULL,
    stock_quantity INT           NOT NULL DEFAULT 0,
    CONSTRAINT chk_books_price CHECK (price > 0),
    CONSTRAINT chk_books_stock CHECK (stock_quantity >= 0),
    CONSTRAINT chk_books_pages CHECK (pages IS NULL OR pages > 0),
    CONSTRAINT chk_books_year  CHECK (publish_year BETWEEN 1450 AND 2030)
);

-- ---------------------------------------------------------------------
-- 7. Книга—Автор (связь M:N)
-- ---------------------------------------------------------------------
CREATE TABLE book_authors (
    book_id      INT      NOT NULL REFERENCES books(book_id)   ON DELETE CASCADE,
    author_id    INT      NOT NULL REFERENCES authors(author_id) ON DELETE RESTRICT,
    author_order SMALLINT NOT NULL DEFAULT 1,
    PRIMARY KEY (book_id, author_id),
    CONSTRAINT chk_book_authors_order CHECK (author_order > 0)
);

-- ---------------------------------------------------------------------
-- 8. Заказы
-- ---------------------------------------------------------------------
CREATE TABLE orders (
    order_id    SERIAL      PRIMARY KEY,
    customer_id INT         NOT NULL REFERENCES customers(customer_id),
    address_id  INT         NOT NULL REFERENCES addresses(address_id),
    order_date  TIMESTAMP   NOT NULL DEFAULT now(),
    status      VARCHAR(20) NOT NULL DEFAULT 'new',
    CONSTRAINT chk_orders_status CHECK (status IN ('new','paid','shipped','delivered','cancelled'))
);

-- ---------------------------------------------------------------------
-- 9. Позиции заказа
--    unit_price хранится намеренно: это цена НА МОМЕНТ покупки,
--    она не зависит транзитивно от books.price (цена книги меняется).
-- ---------------------------------------------------------------------
CREATE TABLE order_items (
    order_id   INT           NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    book_id    INT           NOT NULL REFERENCES books(book_id),
    quantity   INT           NOT NULL,
    unit_price NUMERIC(10,2) NOT NULL,
    discount   NUMERIC(4,2)  NOT NULL DEFAULT 0,
    PRIMARY KEY (order_id, book_id),
    CONSTRAINT chk_items_qty      CHECK (quantity > 0),
    CONSTRAINT chk_items_price    CHECK (unit_price > 0),
    CONSTRAINT chk_items_discount CHECK (discount >= 0 AND discount < 1)
);

-- ---------------------------------------------------------------------
-- 10. Оплаты
-- ---------------------------------------------------------------------
CREATE TABLE payments (
    payment_id SERIAL        PRIMARY KEY,
    order_id   INT           NOT NULL UNIQUE REFERENCES orders(order_id) ON DELETE CASCADE,
    amount     NUMERIC(12,2) NOT NULL,
    method     VARCHAR(20)   NOT NULL,
    status     VARCHAR(20)   NOT NULL DEFAULT 'pending',
    paid_at    TIMESTAMP,
    CONSTRAINT chk_payments_amount CHECK (amount > 0),
    CONSTRAINT chk_payments_method CHECK (method IN ('card','sbp','cash','wallet')),
    CONSTRAINT chk_payments_status CHECK (status IN ('pending','completed','failed','refunded')),
    CONSTRAINT chk_payments_paid   CHECK (status <> 'completed' OR paid_at IS NOT NULL)
);

-- ---------------------------------------------------------------------
-- 11. Отзывы
-- ---------------------------------------------------------------------
CREATE TABLE reviews (
    review_id   SERIAL    PRIMARY KEY,
    book_id     INT       NOT NULL REFERENCES books(book_id) ON DELETE CASCADE,
    customer_id INT       NOT NULL REFERENCES customers(customer_id) ON DELETE CASCADE,
    rating      SMALLINT  NOT NULL,
    comment     TEXT,
    created_at  TIMESTAMP NOT NULL DEFAULT now(),
    CONSTRAINT chk_reviews_rating CHECK (rating BETWEEN 1 AND 5),
    CONSTRAINT uq_reviews_one_per_book UNIQUE (book_id, customer_id)
);

COMMENT ON TABLE customers    IS 'Покупатели магазина';
COMMENT ON TABLE addresses    IS 'Адреса доставки покупателей';
COMMENT ON TABLE categories   IS 'Категории (жанры) книг, иерархические';
COMMENT ON TABLE publishers   IS 'Издательства';
COMMENT ON TABLE authors      IS 'Авторы';
COMMENT ON TABLE books        IS 'Книги — товары магазина';
COMMENT ON TABLE book_authors IS 'Связь многие-ко-многим книга—автор';
COMMENT ON TABLE orders       IS 'Заказы';
COMMENT ON TABLE order_items  IS 'Позиции заказа (цена фиксируется на момент покупки)';
COMMENT ON TABLE payments     IS 'Оплаты заказов (1:1 с заказом)';
COMMENT ON TABLE reviews      IS 'Отзывы покупателей о книгах';
