-- =====================================================================
-- Buổi 2 – BTVN Bonus: Advanced analytics & Performance
-- =====================================================================

-- Bonus 2.1.1: Cumulative revenue theo tháng (running total)
WITH monthly AS (
    SELECT DATE_TRUNC('month', order_date) AS month,
           SUM(order_total) AS revenue
    FROM core.orders
    WHERE status = 'completed'
    GROUP BY 1
)
SELECT month,
       revenue,
       SUM(revenue) OVER (ORDER BY month) AS cumulative_revenue
FROM monthly
ORDER BY month;

-- Bonus 2.1.2: Tỷ trọng doanh thu từng category (%)
WITH cat_revenue AS (
    SELECT cat.category_name,
           SUM(oi.quantity * oi.unit_price) AS revenue
    FROM core.order_items oi
    JOIN core.orders o       ON o.order_id = oi.order_id
    JOIN core.products p     ON p.product_id = oi.product_id
    JOIN core.categories cat ON cat.category_id = p.category_id
    WHERE o.status = 'completed'
    GROUP BY cat.category_name
)
SELECT category_name,
       revenue,
       ROUND(revenue / SUM(revenue) OVER () * 100, 2) AS revenue_share_pct
FROM cat_revenue
ORDER BY revenue DESC;

-- Bonus 2.1.3: Customers "churn" – không có order trong 30 ngày tính từ MAX(order_date)
WITH ref AS (SELECT MAX(order_date) AS max_date FROM core.orders),
last_order AS (
    SELECT customer_id, MAX(order_date) AS last_order_date
    FROM core.orders
    GROUP BY customer_id
)
SELECT c.customer_id, c.full_name, lo.last_order_date
FROM core.customers c
CROSS JOIN ref
LEFT JOIN last_order lo ON lo.customer_id = c.customer_id
WHERE lo.last_order_date IS NULL
   OR lo.last_order_date < ref.max_date - INTERVAL '30 days'
ORDER BY lo.last_order_date NULLS FIRST;

-- Bonus 2.2: Query dùng để chứng minh index (xem docs/explain_output/02-explain.md)
-- EXPLAIN (ANALYZE, BUFFERS)
-- SELECT * FROM core.orders WHERE customer_id = 'CUS000001';
