-- =====================================================================
--  Запрос с JOIN (INNER + LEFT), 5 таблиц
--  Задача: реестр заказов за декабрь 2025 года для отдела продаж —
--  покупатель, город доставки, состав и сумма заказа, статус оплаты.
--  LEFT JOIN payments нужен, чтобы НЕ потерять заказы без оплаты
--  (статус 'new'): у них способ и статус оплаты будут NULL ->
--  выводим «не оплачен».
-- =====================================================================
SET search_path TO bookstore;

SELECT o.order_id,
       o.order_date::date                                   AS order_date,
       c.first_name || ' ' || c.last_name                   AS customer,
       c.email,
       a.city,
       o.status                                             AS order_status,
       COUNT(oi.book_id)                                    AS positions,
       SUM(oi.quantity)                                     AS books_qty,
       ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS order_total,
       COALESCE(p.method, '—')                              AS pay_method,
       COALESCE(p.status, 'не оплачен')                     AS pay_status,
       p.paid_at
FROM orders o
INNER JOIN customers   c  ON c.customer_id = o.customer_id
INNER JOIN addresses   a  ON a.address_id  = o.address_id
INNER JOIN order_items oi ON oi.order_id   = o.order_id
LEFT  JOIN payments    p  ON p.order_id    = o.order_id
WHERE o.order_date >= DATE '2025-12-01'
  AND o.order_date <  DATE '2026-01-01'
GROUP BY o.order_id, o.order_date, c.first_name, c.last_name, c.email,
         a.city, o.status, p.method, p.status, p.paid_at
ORDER BY o.order_date DESC
LIMIT 20;
