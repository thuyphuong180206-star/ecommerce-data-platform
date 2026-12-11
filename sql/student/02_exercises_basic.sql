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
