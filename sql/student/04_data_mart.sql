-- =====================================================================
-- Buổi 4 - Sales Data Mart (star schema) trên schema `mart`
-- Nguồn: schema OLTP `core` (buổi 1-3). Chạy lại nhiều lần được (DROP + CREATE + load lại).
-- Chạy: docker exec -i ecommerce-postgres psql -U de_user -d ecommerce -v ON_ERROR_STOP=1 < sql/student/04_data_mart.sql
-- =====================================================================
SET timezone = 'Asia/Ho_Chi_Minh';

-- ---------------------------------------------------------------------
-- BƯỚC 1. Business process & grain
--   Process : Bán hàng (sales) - ghi nhận từng sản phẩm được bán trong đơn.
--   Grain   : 1 dòng fact_sales = 1 dòng order_item (1 sản phẩm trong 1 đơn hàng).
--   Lý do   : grain thấp nhất có sẵn -> cộng lên được theo ngày, khách, sản phẩm,
--             category, phương thức thanh toán, trạng thái đơn. KPI cấp đơn (số đơn, AOV)
--             tính bằng COUNT(DISTINCT order_id) trên fact.
--   Measures: quantity, unit_price, gross_amount, discount_amount, net_amount,
--             cost_amount, gross_profit (đều additive, trừ unit_price).
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- BƯỚC 2 + 3. Thiết kế dimension/fact và viết DDL
-- ---------------------------------------------------------------------
\echo '=== BƯỚC 3a: DDL ==='
DROP SCHEMA IF EXISTS mart CASCADE;
CREATE SCHEMA mart;

-- dim_date: 1 dòng / ngày, key dạng YYYYMMDD
CREATE TABLE mart.dim_date (
    date_key      INTEGER     PRIMARY KEY,          -- 20260131
    full_date     DATE        NOT NULL UNIQUE,
    day_of_month  SMALLINT    NOT NULL,
    day_of_week   SMALLINT    NOT NULL,             -- 1 = Thứ 2 ... 7 = Chủ nhật (ISO)
    day_name      VARCHAR(10) NOT NULL,
    is_weekend    BOOLEAN     NOT NULL,
    week_of_year  SMALLINT    NOT NULL,
    month         SMALLINT    NOT NULL,
    month_name    VARCHAR(10) NOT NULL,
    year_month    CHAR(7)     NOT NULL,             -- 2026-01
    quarter       SMALLINT    NOT NULL,
    year          SMALLINT    NOT NULL
);

-- dim_customer: SCD type 1 (ghi đè thuộc tính mới nhất)
CREATE TABLE mart.dim_customer (
    customer_key      SERIAL       PRIMARY KEY,
    customer_id       VARCHAR(9)   NOT NULL UNIQUE,  -- natural key từ core
    full_name         VARCHAR(150) NOT NULL,
    city              VARCHAR(100),
    customer_segment  VARCHAR(50),
    status            VARCHAR(10)  NOT NULL
);

-- dim_product: denormalize category vào product (star, không snowflake)
CREATE TABLE mart.dim_product (
    product_key      SERIAL        PRIMARY KEY,
    product_id       VARCHAR(9)    NOT NULL UNIQUE,
    product_name     VARCHAR(200)  NOT NULL,
    category_id      VARCHAR(6)    NOT NULL,
    category_name    VARCHAR(100)  NOT NULL,
    parent_category  VARCHAR(100),
    list_price       NUMERIC(14,2) NOT NULL,
    cost_price       NUMERIC(14,2) NOT NULL,
    status           VARCHAR(15)   NOT NULL
);

CREATE TABLE mart.dim_payment_method (
    payment_method_key  SERIAL      PRIMARY KEY,
    payment_method      VARCHAR(15) NOT NULL UNIQUE,  -- cash, bank_transfer, card, e_wallet, unknown
    method_group        VARCHAR(15) NOT NULL          -- offline / online / unknown
);

CREATE TABLE mart.dim_order_status (
    order_status_key  SERIAL      PRIMARY KEY,
    order_status      VARCHAR(10) NOT NULL UNIQUE,
    is_revenue        BOOLEAN     NOT NULL,           -- chỉ completed được tính doanh thu
    is_final          BOOLEAN     NOT NULL
);

-- fact_sales: grain = 1 order_item
CREATE TABLE mart.fact_sales (
    sales_key           BIGSERIAL     PRIMARY KEY,
    order_item_id       VARCHAR(11)   NOT NULL UNIQUE,   -- degenerate key, chống load trùng
    order_id            VARCHAR(9)    NOT NULL,          -- degenerate dimension
    date_key            INTEGER       NOT NULL REFERENCES mart.dim_date (date_key),
    customer_key        INTEGER       NOT NULL REFERENCES mart.dim_customer (customer_key),
    product_key         INTEGER       NOT NULL REFERENCES mart.dim_product (product_key),
    payment_method_key  INTEGER       NOT NULL REFERENCES mart.dim_payment_method (payment_method_key),
    order_status_key    INTEGER       NOT NULL REFERENCES mart.dim_order_status (order_status_key),
    channel             VARCHAR(15)   NOT NULL,
    quantity            INTEGER       NOT NULL CHECK (quantity > 0),
    unit_price          NUMERIC(14,2) NOT NULL,
    gross_amount        NUMERIC(16,2) NOT NULL,   -- quantity * unit_price
    discount_amount     NUMERIC(16,2) NOT NULL,
    net_amount          NUMERIC(16,2) NOT NULL,   -- gross - discount
    cost_amount         NUMERIC(16,2) NOT NULL,   -- quantity * cost_price
    gross_profit        NUMERIC(16,2) NOT NULL,   -- net - cost
    loaded_at           TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_fact_sales_date     ON mart.fact_sales (date_key);
CREATE INDEX idx_fact_sales_customer ON mart.fact_sales (customer_key);
CREATE INDEX idx_fact_sales_product  ON mart.fact_sales (product_key);
CREATE INDEX idx_fact_sales_order    ON mart.fact_sales (order_id);

-- ---------------------------------------------------------------------
-- BƯỚC 3b. Load (dimension trước, fact sau)
-- ---------------------------------------------------------------------
\echo '=== BƯỚC 3b: Load ==='
INSERT INTO mart.dim_date
SELECT TO_CHAR(d, 'YYYYMMDD')::int,
       d::date,
       EXTRACT(DAY FROM d),
       EXTRACT(ISODOW FROM d),
       TRIM(TO_CHAR(d, 'Day')),
       EXTRACT(ISODOW FROM d) IN (6, 7),
       EXTRACT(WEEK FROM d),
       EXTRACT(MONTH FROM d),
       TRIM(TO_CHAR(d, 'Month')),
       TO_CHAR(d, 'YYYY-MM'),
       EXTRACT(QUARTER FROM d),
       EXTRACT(YEAR FROM d)
FROM generate_series(
        (SELECT DATE_TRUNC('year', MIN(order_date))::date FROM core.orders),
        (SELECT (DATE_TRUNC('year', MAX(order_date)) + INTERVAL '1 year - 1 day')::date FROM core.orders),
        INTERVAL '1 day') AS d;

INSERT INTO mart.dim_customer (customer_id, full_name, city, customer_segment, status)
SELECT customer_id, full_name, city, customer_segment, status
FROM core.customers;

INSERT INTO mart.dim_product (product_id, product_name, category_id, category_name,
                              parent_category, list_price, cost_price, status)
SELECT p.product_id, p.product_name, c.category_id, c.category_name,
       pc.category_name, p.unit_price, p.cost_price, p.status
FROM core.products p
JOIN core.categories c       ON c.category_id = p.category_id
LEFT JOIN core.categories pc ON pc.category_id = c.parent_category_id;

INSERT INTO mart.dim_payment_method (payment_method, method_group) VALUES
    ('cash',          'offline'),
    ('bank_transfer', 'online'),
    ('card',          'online'),
    ('e_wallet',      'online'),
    ('unknown',       'unknown');   -- đơn chưa có payment

INSERT INTO mart.dim_order_status (order_status, is_revenue, is_final) VALUES
    ('pending',   FALSE, FALSE),
    ('confirmed', FALSE, FALSE),
    ('shipped',   FALSE, FALSE),
    ('completed', TRUE,  TRUE),
    ('cancelled', FALSE, TRUE);

-- Mỗi đơn lấy 1 phương thức thanh toán: ưu tiên payment success, sau đó payment mới nhất
WITH order_payment AS (
    SELECT DISTINCT ON (order_id) order_id, payment_method
    FROM core.payments
    ORDER BY order_id, (payment_status = 'success') DESC, payment_date DESC
)
INSERT INTO mart.fact_sales (order_item_id, order_id, date_key, customer_key, product_key,
                             payment_method_key, order_status_key, channel,
                             quantity, unit_price, gross_amount, discount_amount,
                             net_amount, cost_amount, gross_profit)
SELECT oi.order_item_id,
       o.order_id,
       TO_CHAR(o.order_date, 'YYYYMMDD')::int,
       dc.customer_key,
       dp.product_key,
       dpm.payment_method_key,
       dos.order_status_key,
       o.channel,
       oi.quantity,
       oi.unit_price,
       oi.quantity * oi.unit_price,
       oi.discount_amount,
       oi.quantity * oi.unit_price - oi.discount_amount,
       oi.quantity * dp.cost_price,
       oi.quantity * oi.unit_price - oi.discount_amount - oi.quantity * dp.cost_price
FROM core.order_items oi
JOIN core.orders o              ON o.order_id = oi.order_id
JOIN mart.dim_customer dc       ON dc.customer_id = o.customer_id
JOIN mart.dim_product dp        ON dp.product_id = oi.product_id
JOIN mart.dim_order_status dos  ON dos.order_status = o.status
LEFT JOIN order_payment op      ON op.order_id = o.order_id
JOIN mart.dim_payment_method dpm ON dpm.payment_method = COALESCE(op.payment_method, 'unknown');

\echo '--- Số dòng sau load ---'
SELECT 'dim_date' AS table_name, COUNT(*) AS row_count FROM mart.dim_date
UNION ALL SELECT 'dim_customer',       COUNT(*) FROM mart.dim_customer
UNION ALL SELECT 'dim_product',        COUNT(*) FROM mart.dim_product
UNION ALL SELECT 'dim_payment_method', COUNT(*) FROM mart.dim_payment_method
UNION ALL SELECT 'dim_order_status',   COUNT(*) FROM mart.dim_order_status
UNION ALL SELECT 'fact_sales',         COUNT(*) FROM mart.fact_sales;

-- ---------------------------------------------------------------------
-- BƯỚC 4. Truy vấn KPI từ mart (chỉ dùng mart.*, không đụng core)
-- ---------------------------------------------------------------------
\echo '=== BƯỚC 4.1: KPI theo tháng (đơn completed) ==='
SELECT d.year_month,
       COUNT(DISTINCT f.order_id)                                   AS orders,
       COUNT(DISTINCT f.customer_key)                               AS customers,
       SUM(f.net_amount)                                            AS revenue,
       ROUND(SUM(f.net_amount) / COUNT(DISTINCT f.order_id), 2)     AS aov,
       SUM(f.gross_profit)                                          AS gross_profit,
       ROUND(SUM(f.gross_profit) / NULLIF(SUM(f.net_amount), 0) * 100, 2) AS margin_pct
FROM mart.fact_sales f
JOIN mart.dim_date d          ON d.date_key = f.date_key
JOIN mart.dim_order_status s  ON s.order_status_key = f.order_status_key
WHERE s.is_revenue
GROUP BY d.year_month
ORDER BY d.year_month;

\echo '=== BƯỚC 4.2: Top 10 category theo doanh thu ==='
SELECT p.category_name,
       SUM(f.quantity)     AS units,
       SUM(f.net_amount)   AS revenue,
       SUM(f.gross_profit) AS gross_profit
FROM mart.fact_sales f
JOIN mart.dim_product p      ON p.product_key = f.product_key
JOIN mart.dim_order_status s ON s.order_status_key = f.order_status_key
WHERE s.is_revenue
GROUP BY p.category_name
ORDER BY revenue DESC
LIMIT 10;

\echo '=== BƯỚC 4.3: Doanh thu theo phương thức thanh toán ==='
SELECT pm.payment_method, pm.method_group,
       COUNT(DISTINCT f.order_id) AS orders,
       SUM(f.net_amount)          AS revenue,
       ROUND(SUM(f.net_amount) * 100.0 / SUM(SUM(f.net_amount)) OVER (), 2) AS revenue_share_pct
FROM mart.fact_sales f
JOIN mart.dim_payment_method pm ON pm.payment_method_key = f.payment_method_key
JOIN mart.dim_order_status s    ON s.order_status_key = f.order_status_key
WHERE s.is_revenue
GROUP BY pm.payment_method, pm.method_group
ORDER BY revenue DESC;

\echo '=== BƯỚC 4.4: Doanh thu theo segment khách hàng & kênh ==='
SELECT c.customer_segment, f.channel,
       COUNT(DISTINCT f.order_id) AS orders,
       SUM(f.net_amount)          AS revenue
FROM mart.fact_sales f
JOIN mart.dim_customer c     ON c.customer_key = f.customer_key
JOIN mart.dim_order_status s ON s.order_status_key = f.order_status_key
WHERE s.is_revenue
GROUP BY c.customer_segment, f.channel
ORDER BY c.customer_segment, revenue DESC;

\echo '=== BƯỚC 4.5: Tỷ lệ huỷ đơn theo tháng ==='
SELECT d.year_month,
       COUNT(DISTINCT f.order_id) AS total_orders,
       COUNT(DISTINCT f.order_id) FILTER (WHERE s.order_status = 'cancelled') AS cancelled_orders,
       ROUND(COUNT(DISTINCT f.order_id) FILTER (WHERE s.order_status = 'cancelled') * 100.0
             / COUNT(DISTINCT f.order_id), 2) AS cancel_rate_pct
FROM mart.fact_sales f
JOIN mart.dim_date d         ON d.date_key = f.date_key
JOIN mart.dim_order_status s ON s.order_status_key = f.order_status_key
GROUP BY d.year_month
ORDER BY d.year_month;

-- ---------------------------------------------------------------------
-- BƯỚC 5. Đối soát OLTP (core) <-> Data Mart (mart): 5 check, cột result phải = PASS
-- ---------------------------------------------------------------------
\echo '=== BƯỚC 5: Đối soát OLTP <-> Data Mart ==='

\echo '--- 5.1 Số dòng: core.order_items vs mart.fact_sales ---'
SELECT (SELECT COUNT(*) FROM core.order_items) AS oltp_rows,
       (SELECT COUNT(*) FROM mart.fact_sales)  AS mart_rows,
       CASE WHEN (SELECT COUNT(*) FROM core.order_items) = (SELECT COUNT(*) FROM mart.fact_sales)
            THEN 'PASS' ELSE 'FAIL' END AS result;

\echo '--- 5.2 Số đơn & số khách có đơn ---'
SELECT (SELECT COUNT(DISTINCT o.order_id) FROM core.orders o
         WHERE EXISTS (SELECT 1 FROM core.order_items i WHERE i.order_id = o.order_id)) AS oltp_orders,
       (SELECT COUNT(DISTINCT order_id) FROM mart.fact_sales)                           AS mart_orders,
       (SELECT COUNT(DISTINCT o.customer_id) FROM core.orders o
         JOIN core.order_items i ON i.order_id = o.order_id)                            AS oltp_customers,
       (SELECT COUNT(DISTINCT customer_key) FROM mart.fact_sales)                       AS mart_customers,
       CASE WHEN (SELECT COUNT(DISTINCT order_id) FROM mart.fact_sales)
                 = (SELECT COUNT(DISTINCT o.order_id) FROM core.orders o
                     WHERE EXISTS (SELECT 1 FROM core.order_items i WHERE i.order_id = o.order_id))
             AND (SELECT COUNT(DISTINCT customer_key) FROM mart.fact_sales)
                 = (SELECT COUNT(DISTINCT o.customer_id) FROM core.orders o
                     JOIN core.order_items i ON i.order_id = o.order_id)
            THEN 'PASS' ELSE 'FAIL' END AS result;

\echo '--- 5.3 Tổng quantity / gross / discount / net ---'
WITH o AS (
    SELECT SUM(quantity) AS qty, SUM(quantity * unit_price) AS gross,
           SUM(discount_amount) AS discount, SUM(quantity * unit_price - discount_amount) AS net
    FROM core.order_items
), m AS (
    SELECT SUM(quantity) AS qty, SUM(gross_amount) AS gross,
           SUM(discount_amount) AS discount, SUM(net_amount) AS net
    FROM mart.fact_sales
)
SELECT 'oltp' AS side, o.* FROM o
UNION ALL SELECT 'mart', m.* FROM m
UNION ALL
SELECT CASE WHEN (o.qty, o.gross, o.discount, o.net) = (m.qty, m.gross, m.discount, m.net)
            THEN 'PASS' ELSE 'FAIL' END, NULL, NULL, NULL, NULL
FROM o, m;

\echo '--- 5.4 Doanh thu completed theo tháng: core.orders.order_total vs mart ---'
WITH oltp AS (
    SELECT TO_CHAR(order_date, 'YYYY-MM') AS ym, SUM(order_total) AS revenue
    FROM core.orders WHERE status = 'completed'
    GROUP BY 1
), mart AS (
    SELECT d.year_month AS ym, SUM(f.net_amount) AS revenue
    FROM mart.fact_sales f
    JOIN mart.dim_date d         ON d.date_key = f.date_key
    JOIN mart.dim_order_status s ON s.order_status_key = f.order_status_key
    WHERE s.is_revenue
    GROUP BY 1
)
SELECT COALESCE(oltp.ym, mart.ym) AS year_month,
       oltp.revenue AS oltp_revenue,
       mart.revenue AS mart_revenue,
       COALESCE(oltp.revenue, 0) - COALESCE(mart.revenue, 0) AS diff,
       CASE WHEN oltp.revenue = mart.revenue THEN 'PASS' ELSE 'FAIL' END AS result
FROM oltp FULL JOIN mart ON mart.ym = oltp.ym
ORDER BY 1;

\echo '--- 5.5 Không mất khoá / không lệch theo từng đơn (đếm đơn lệch & item mồ côi) ---'
WITH per_order AS (
    SELECT o.order_id, o.order_total,
           COALESCE(SUM(f.net_amount), 0) AS mart_total
    FROM core.orders o
    JOIN core.order_items i      ON i.order_id = o.order_id
    LEFT JOIN mart.fact_sales f  ON f.order_item_id = i.order_item_id
    GROUP BY o.order_id, o.order_total
)
SELECT (SELECT COUNT(*) FROM per_order WHERE order_total <> mart_total)           AS orders_mismatch,
       (SELECT COUNT(*) FROM core.order_items i
         WHERE NOT EXISTS (SELECT 1 FROM mart.fact_sales f
                            WHERE f.order_item_id = i.order_item_id))              AS items_missing_in_mart,
       (SELECT COUNT(*) FROM mart.fact_sales f
         WHERE NOT EXISTS (SELECT 1 FROM core.order_items i
                            WHERE i.order_item_id = f.order_item_id))              AS items_extra_in_mart,
       CASE WHEN (SELECT COUNT(*) FROM per_order WHERE order_total <> mart_total) = 0
             AND NOT EXISTS (SELECT 1 FROM core.order_items i
                              WHERE NOT EXISTS (SELECT 1 FROM mart.fact_sales f
                                                 WHERE f.order_item_id = i.order_item_id))
            THEN 'PASS' ELSE 'FAIL' END AS result;
