-- =====================================================================
--  Анализ производительности
--  Анализируем запрос с JOIN (04_join_query.sql) — реестр заказов
--  за месяц. Запускать по шагам: ШАГ 1 -> ШАГ 2 -> ШАГ 3.
-- =====================================================================
SET search_path TO bookstore;

-- ---------------------------------------------------------------------
-- ШАГ 1. План ДО оптимизации (индексов, кроме PK/UNIQUE, нет)
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.order_id, o.order_date::date, c.first_name || ' ' || c.last_name AS customer,
       c.email, a.city, o.status,
       COUNT(oi.book_id) AS positions, SUM(oi.quantity) AS books_qty,
       ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS order_total,
       COALESCE(p.method, '—') AS pay_method, COALESCE(p.status, 'не оплачен') AS pay_status, p.paid_at
FROM orders o
INNER JOIN customers   c  ON c.customer_id = o.customer_id
INNER JOIN addresses   a  ON a.address_id  = o.address_id
INNER JOIN order_items oi ON oi.order_id   = o.order_id
LEFT  JOIN payments    p  ON p.order_id    = o.order_id
WHERE o.order_date >= DATE '2025-12-01' AND o.order_date < DATE '2026-01-01'
GROUP BY o.order_id, o.order_date, c.first_name, c.last_name, c.email,
         a.city, o.status, p.method, p.status, p.paid_at
ORDER BY o.order_date DESC
LIMIT 20;

-- ---------------------------------------------------------------------
-- ШАГ 2. Оптимизация структуры: индексы
-- ---------------------------------------------------------------------
-- (1) главный индекс: фильтр по диапазону дат + сортировка ORDER BY order_date DESC
CREATE INDEX IF NOT EXISTS idx_orders_order_date ON orders (order_date);

-- (2) индексы на внешние ключи (PostgreSQL НЕ создаёт их автоматически):
--     ускоряют JOIN и выборки «все заказы клиента», «продажи книги»,
--     а также проверки FK при DELETE в родительских таблицах
CREATE INDEX IF NOT EXISTS idx_orders_customer_id    ON orders (customer_id);
CREATE INDEX IF NOT EXISTS idx_orders_address_id     ON orders (address_id);
CREATE INDEX IF NOT EXISTS idx_order_items_book_id   ON order_items (book_id);
CREATE INDEX IF NOT EXISTS idx_addresses_customer_id ON addresses (customer_id);
CREATE INDEX IF NOT EXISTS idx_books_category_id     ON books (category_id);
CREATE INDEX IF NOT EXISTS idx_reviews_customer_id   ON reviews (customer_id);

ANALYZE orders;

-- ---------------------------------------------------------------------
-- ШАГ 3. План ПОСЛЕ создания индексов + переписанный запрос:
--   позиции заказа агрегируются ДО соединения (подзапрос items),
--   поэтому GROUP BY идёт по 2 полям, а не по 10, и в соединения
--   попадает одна строка на заказ вместо 2–4.
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.order_id, o.order_date::date, c.first_name || ' ' || c.last_name AS customer,
       c.email, a.city, o.status,
       items.positions, items.books_qty, items.order_total,
       COALESCE(p.method, '—') AS pay_method, COALESCE(p.status, 'не оплачен') AS pay_status, p.paid_at
FROM orders o
INNER JOIN customers c ON c.customer_id = o.customer_id
INNER JOIN addresses a ON a.address_id  = o.address_id
INNER JOIN LATERAL (
        SELECT COUNT(*)                                                       AS positions,
               SUM(oi.quantity)                                               AS books_qty,
               ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS order_total
        FROM order_items oi
        WHERE oi.order_id = o.order_id
        HAVING COUNT(*) > 0                    -- сохраняем семантику INNER JOIN
     ) items ON TRUE
LEFT JOIN payments p ON p.order_id = o.order_id
WHERE o.order_date >= DATE '2025-12-01' AND o.order_date < DATE '2026-01-01'
ORDER BY o.order_date DESC
LIMIT 20;
