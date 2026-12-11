-- =====================================================================
--  Запрос с CTE (WITH)
--  Задача: найти «звёзд» каждой категории за 2025 год — книги, чья
--  выручка выше средней выручки книги в своей категории, и вывести
--  ТОП-10 таких книг вместе со средним рейтингом покупателей.
-- =====================================================================
SET search_path TO bookstore;

WITH
-- 1) выручка и число проданных экземпляров по каждой книге за 2025 год
book_sales AS (
    SELECT oi.book_id,
           SUM(oi.quantity)                                   AS sold_qty,
           SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS revenue,
           COUNT(DISTINCT o.order_id)                         AS orders_cnt
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id
    WHERE o.status IN ('paid', 'shipped', 'delivered')
      AND o.order_date >= DATE '2025-01-01'
      AND o.order_date <  DATE '2026-01-01'
    GROUP BY oi.book_id
),
-- 2) средняя выручка книги внутри каждой категории
category_avg AS (
    SELECT b.category_id,
           AVG(bs.revenue) AS avg_revenue
    FROM book_sales bs
    JOIN books b ON b.book_id = bs.book_id
    GROUP BY b.category_id
),
-- 3) средний рейтинг и количество отзывов по книге
book_rating AS (
    SELECT book_id,
           ROUND(AVG(rating), 2) AS avg_rating,
           COUNT(*)              AS reviews_cnt
    FROM reviews
    GROUP BY book_id
)
SELECT b.title,
       c.name                                   AS category,
       bs.sold_qty,
       bs.orders_cnt,
       ROUND(bs.revenue, 2)                     AS revenue,
       ROUND(ca.avg_revenue, 2)                 AS category_avg_revenue,
       ROUND(bs.revenue / ca.avg_revenue, 2)    AS times_above_avg,
       COALESCE(br.avg_rating, 0)               AS avg_rating,
       COALESCE(br.reviews_cnt, 0)              AS reviews_cnt
FROM book_sales bs
JOIN books        b  ON b.book_id      = bs.book_id
JOIN categories   c  ON c.category_id  = b.category_id
JOIN category_avg ca ON ca.category_id = b.category_id
LEFT JOIN book_rating br ON br.book_id = bs.book_id
WHERE bs.revenue > ca.avg_revenue          -- фильтрация по агрегату из CTE
ORDER BY bs.revenue DESC
LIMIT 10;
