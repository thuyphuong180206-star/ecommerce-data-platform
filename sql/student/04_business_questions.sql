-- BTVN buổi 2 – Phần 1.4: 5 business questions (doanh thu = order_total, mọi status trừ khi ghi chú)

-- Q1: Total revenue tháng 7/2026
SELECT COALESCE(SUM(order_total), 0) AS revenue_2026_07, COUNT(*) AS orders_2026_07
FROM core.orders
WHERE order_date >= '2026-07-01' AND order_date < '2026-08-01';

-- Q2: Customer có tổng chi tiêu cao nhất (mọi status)
SELECT c.customer_id, c.full_name, SUM(o.order_total) AS total_spent
FROM core.orders o
JOIN core.customers c ON c.customer_id = o.customer_id
GROUP BY c.customer_id, c.full_name
ORDER BY total_spent DESC
LIMIT 1;

-- Q3: Category có số lượng orders cao nhất (đếm order phân biệt)
SELECT cat.category_name, COUNT(DISTINCT oi.order_id) AS orders
FROM core.order_items oi
JOIN core.products p     ON p.product_id = oi.product_id
JOIN core.categories cat ON cat.category_id = p.category_id
GROUP BY cat.category_name
ORDER BY orders DESC
LIMIT 3;

-- Q4: Average order value (AOV), mọi status
SELECT ROUND(AVG(order_total), 2) AS aov_all_status
FROM core.orders;

-- Q5: Số customers có hơn 3 orders
SELECT COUNT(*) AS customers_over_3_orders
FROM (
    SELECT customer_id
    FROM core.orders
    GROUP BY customer_id
    HAVING COUNT(*) > 3
) t;
