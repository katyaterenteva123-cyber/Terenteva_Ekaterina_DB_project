-- =====================================================================
--  Запросы с оконными функциями
-- =====================================================================
SET search_path TO bookstore;

-- ---------------------------------------------------------------------
-- 5.1 Помесячная динамика выручки по корневым категориям за 2025 год:
--   RANK()          — место категории среди категорий в этом месяце;
--   LAG()           — выручка прошлого месяца и прирост в %;
--   SUM() OVER      — накопительный итог выручки категории с начала года;
--   AVG() OVER      — скользящее среднее за 3 месяца.
-- ---------------------------------------------------------------------
WITH monthly AS (
    SELECT COALESCE(parent.name, c.name)                          AS root_category,
           date_trunc('month', o.order_date)::date                AS month,
           SUM(oi.quantity * oi.unit_price * (1 - oi.discount))   AS revenue
    FROM orders o
    JOIN order_items oi ON oi.order_id   = o.order_id
    JOIN books b        ON b.book_id     = oi.book_id
    JOIN categories c   ON c.category_id = b.category_id
    LEFT JOIN categories parent ON parent.category_id = c.parent_category_id
    WHERE o.status <> 'cancelled'
      AND o.order_date >= DATE '2025-01-01' AND o.order_date < DATE '2026-01-01'
    GROUP BY 1, 2
)
SELECT root_category,
       month,
       ROUND(revenue, 0)                                                     AS revenue,
       RANK() OVER (PARTITION BY month ORDER BY revenue DESC)               AS rank_in_month,
       ROUND(LAG(revenue) OVER w, 0)                                         AS prev_month,
       ROUND(100.0 * (revenue - LAG(revenue) OVER w) / LAG(revenue) OVER w, 1) AS growth_pct,
       ROUND(SUM(revenue) OVER (w ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW), 0) AS running_total,
       ROUND(AVG(revenue) OVER (w ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 0)          AS moving_avg_3m
FROM monthly
WINDOW w AS (PARTITION BY root_category ORDER BY month)
ORDER BY root_category, month;

-- ---------------------------------------------------------------------
-- 5.2 Активность покупателей: порядковый номер заказа клиента,
--   интервал с предыдущим заказом (LAG) и доля заказа в его общих
--   тратах (SUM() OVER). Показываем 3 последних заказа ТОП-5 клиентов.
-- ---------------------------------------------------------------------
WITH order_totals AS (
    SELECT o.order_id, o.customer_id, o.order_date,
           SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS total
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.status <> 'cancelled'
    GROUP BY o.order_id
),
ranked AS (
    SELECT customer_id, order_id, order_date::date AS order_date,
           ROUND(total, 2)                                                          AS total,
           ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date)        AS order_no,
           ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date DESC)   AS from_last,
           order_date::date - LAG(order_date::date) OVER (PARTITION BY customer_id ORDER BY order_date) AS days_since_prev,
           ROUND(100 * total / SUM(total) OVER (PARTITION BY customer_id), 2)      AS share_pct,
           SUM(total) OVER (PARTITION BY customer_id)                               AS customer_ltv
    FROM order_totals
),
top_customers AS (
    SELECT DISTINCT customer_id, customer_ltv,
           DENSE_RANK() OVER (ORDER BY customer_ltv DESC) AS ltv_rank
    FROM ranked
)
SELECT t.ltv_rank, c.first_name || ' ' || c.last_name AS customer,
       ROUND(t.customer_ltv, 0) AS ltv,
       r.order_no, r.order_date, r.total, r.days_since_prev, r.share_pct
FROM ranked r
JOIN top_customers t ON t.customer_id = r.customer_id
JOIN customers c     ON c.customer_id = r.customer_id
WHERE t.ltv_rank <= 5 AND r.from_last <= 3
ORDER BY t.ltv_rank, r.order_no;
