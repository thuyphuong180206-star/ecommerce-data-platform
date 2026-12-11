-- Buổi 2: 10 business questions
-- Quy ước: doanh thu = order_total (bảng orders) của đơn status = 'completed'; item net = quantity*unit_price - discount_amount

-- TODO 1: Tổng số khách hàng active theo city
SELECT city, COUNT(*) AS active_customers
FROM core.customers
WHERE status = 'active'
GROUP BY city
ORDER BY active_customers DESC, city;

-- TODO 2: Top 10 sản phẩm có unit_price cao nhất
SELECT product_id, product_name, unit_price
FROM core.products
ORDER BY unit_price DESC, product_id
LIMIT 10;

-- TODO 3: Số đơn theo ngày và status
SELECT order_date::date AS order_day, status, COUNT(*) AS orders
FROM core.orders
GROUP BY order_date::date, status
ORDER BY order_day, status
LIMIT 10;

-- TODO 4: Revenue/AOV của completed orders theo tháng
SELECT DATE_TRUNC('month', order_date) AS month,
       COUNT(*) AS completed_orders,
       SUM(order_total) AS revenue,
       ROUND(AVG(order_total), 2) AS aov
FROM core.orders
WHERE status = 'completed'
GROUP BY 1
ORDER BY 1;

-- TODO 5: Revenue theo category (completed orders, item net)
SELECT cat.category_name,
       SUM(oi.quantity * oi.unit_price - oi.discount_amount) AS revenue
FROM core.order_items oi
JOIN core.orders o       ON o.order_id = oi.order_id
JOIN core.products p     ON p.product_id = oi.product_id
JOIN core.categories cat ON cat.category_id = p.category_id
WHERE o.status = 'completed'
GROUP BY cat.category_name
ORDER BY revenue DESC;

-- TODO 6: Top 10 customers theo revenue (completed orders)
SELECT c.customer_id, c.full_name, SUM(o.order_total) AS revenue
FROM core.orders o
JOIN core.customers c ON c.customer_id = o.customer_id
WHERE o.status = 'completed'
GROUP BY c.customer_id, c.full_name
ORDER BY revenue DESC
LIMIT 10;

-- TODO 7: Top 10 products theo quantity (completed orders)
SELECT p.product_id, p.product_name, SUM(oi.quantity) AS total_quantity
FROM core.order_items oi
JOIN core.orders o   ON o.order_id = oi.order_id
JOIN core.products p ON p.product_id = oi.product_id
WHERE o.status = 'completed'
GROUP BY p.product_id, p.product_name
ORDER BY total_quantity DESC, p.product_id
LIMIT 10;

-- TODO 8: Payment success rate (%)
SELECT COUNT(*) AS payments,
       COUNT(*) FILTER (WHERE payment_status = 'success') AS success_payments,
       ROUND(100.0 * COUNT(*) FILTER (WHERE payment_status = 'success') / COUNT(*), 2) AS success_rate_pct
FROM core.payments;

-- TODO 9: Revenue theo channel (completed orders)
SELECT channel, COUNT(*) AS completed_orders, SUM(order_total) AS revenue
FROM core.orders
WHERE status = 'completed'
GROUP BY channel
ORDER BY revenue DESC;

-- TODO 10: Đối soát SUM(order_total) với tổng item net amount
WITH item_net AS (
    SELECT order_id, SUM(quantity * unit_price - discount_amount) AS items_net
    FROM core.order_items
    GROUP BY order_id
),
recon AS (
    SELECT o.order_id, o.order_total, COALESCE(i.items_net, 0) AS items_net
    FROM core.orders o
    LEFT JOIN item_net i ON i.order_id = o.order_id
)
SELECT COUNT(*) AS orders_checked,
       SUM(order_total) AS total_order_amount,
       SUM(items_net) AS total_item_net,
       SUM(order_total) - SUM(items_net) AS total_diff,
       COUNT(*) FILTER (WHERE order_total <> items_net) AS diff_orders
FROM recon;

-- =====================================================================
-- BTVN buổi 2 – Phần 1 (Q1–Q15)
-- Quy ước: "total_amount" của đề = core.orders.order_total; "order_status" = core.orders.status
-- =====================================================================

-- ---------- 1.1 Basic queries ----------

-- Q1: SELECT with filtering – orders có total_amount > 100
SELECT order_id, customer_id, order_date, order_total AS total_amount, status
FROM core.orders
WHERE order_total > 100
ORDER BY order_date;

-- Q2: NULL handling – customers chưa có order nào
SELECT c.customer_id, c.full_name, c.email
FROM core.customers c
LEFT JOIN core.orders o ON o.customer_id = c.customer_id
WHERE o.order_id IS NULL
ORDER BY c.customer_id;

-- Q3: ORDER BY – top 10 customers theo tổng chi tiêu (từ bảng orders)
SELECT c.customer_id, c.full_name, SUM(o.order_total) AS total_spent
FROM core.customers c
JOIN core.orders o ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.full_name
ORDER BY total_spent DESC
LIMIT 10;

-- Q4: COUNT/DISTINCT – số customers khác nhau có đơn hàng
SELECT COUNT(DISTINCT customer_id) AS customers_with_orders
FROM core.orders;

-- Q5: LIMIT – 5 orders mới nhất theo order_date
SELECT order_id, customer_id, order_date, order_total AS total_amount, status
FROM core.orders
ORDER BY order_date DESC
LIMIT 5;

-- ---------- 1.2 Aggregate & grouping ----------

-- Q6: Tổng doanh thu theo từng tháng (order completed)
SELECT DATE_TRUNC('month', order_date) AS month,
       SUM(order_total) AS revenue,
       COUNT(*) AS orders
FROM core.orders
WHERE status = 'completed'
GROUP BY DATE_TRUNC('month', order_date)
ORDER BY month;

-- Q7: Trung bình giá trị đơn hàng theo từng customer
SELECT customer_id,
       AVG(order_total) AS avg_order_value,
       COUNT(*) AS orders
FROM core.orders
GROUP BY customer_id
ORDER BY avg_order_value DESC, customer_id
LIMIT 10;

-- Q8: Số lượng đơn hàng theo từng order_status
SELECT status, COUNT(*) AS orders
FROM core.orders
GROUP BY status
ORDER BY orders DESC;

-- Q9: Tổng doanh thu theo category (order_items -> products -> categories, order completed)
SELECT cat.category_id, cat.category_name,
       SUM(oi.quantity * oi.unit_price - oi.discount_amount) AS revenue
FROM core.order_items oi
JOIN core.orders o       ON o.order_id = oi.order_id
JOIN core.products p     ON p.product_id = oi.product_id
JOIN core.categories cat ON cat.category_id = p.category_id
WHERE o.status = 'completed'
GROUP BY cat.category_id, cat.category_name
ORDER BY revenue DESC;

-- Q10: HAVING – categories có tổng doanh thu > 1000
SELECT cat.category_id, cat.category_name,
       SUM(oi.quantity * oi.unit_price - oi.discount_amount) AS revenue
FROM core.order_items oi
JOIN core.orders o       ON o.order_id = oi.order_id
JOIN core.products p     ON p.product_id = oi.product_id
JOIN core.categories cat ON cat.category_id = p.category_id
WHERE o.status = 'completed'
GROUP BY cat.category_id, cat.category_name
HAVING SUM(oi.quantity * oi.unit_price - oi.discount_amount) > 1000
ORDER BY revenue DESC;

-- ---------- 1.3 JOIN operations ----------

-- Q11: orders kèm customer_name, customer_email
SELECT o.order_id, o.order_date, o.status,
       c.full_name AS customer_name, c.email AS customer_email
FROM core.orders o
JOIN core.customers c ON c.customer_id = o.customer_id
ORDER BY o.order_date;

-- Q12: chi tiết từng order_item kèm product_name, price
SELECT oi.order_item_id, oi.order_id, p.product_name,
       oi.unit_price AS price, oi.quantity
FROM core.order_items oi
JOIN core.products p ON p.product_id = oi.product_id
ORDER BY oi.order_id, oi.order_item_id;

-- Q13: orders có payments nhưng chưa có order_items (LEFT JOIN + IS NULL một phía)
SELECT o.order_id, o.status, COUNT(p.payment_id) AS payments
FROM core.orders o
JOIN core.payments p          ON p.order_id = o.order_id
LEFT JOIN core.order_items oi ON oi.order_id = o.order_id
WHERE oi.order_item_id IS NULL
GROUP BY o.order_id, o.status;

-- Q14: products chưa từng được bán
SELECT p.product_id, p.product_name, p.unit_price
FROM core.products p
LEFT JOIN core.order_items oi ON oi.product_id = p.product_id
WHERE oi.order_item_id IS NULL
ORDER BY p.product_id;

-- Q15: Đối soát – SUM(quantity*unit_price - discount) theo order so với orders.order_total
-- MATCH khi bằng nhau; DIFF khi khác nhau
SELECT o.order_id,
       o.order_total,
       COALESCE(SUM(oi.quantity * oi.unit_price - oi.discount_amount), 0) AS items_total,
       o.order_total - COALESCE(SUM(oi.quantity * oi.unit_price - oi.discount_amount), 0) AS diff,
       CASE WHEN o.order_total = COALESCE(SUM(oi.quantity * oi.unit_price - oi.discount_amount), 0)
            THEN 'MATCH' ELSE 'DIFF' END AS check_result
FROM core.orders o
LEFT JOIN core.order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_id, o.order_total
ORDER BY o.order_id;
