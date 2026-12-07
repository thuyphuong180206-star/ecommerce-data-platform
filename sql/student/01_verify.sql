-- =====================================================================
-- Lab 1 - Kiểm chứng schema core (chạy SAU 01_create_oltp.sql)
-- Toàn bộ dữ liệu test nằm trong transaction và bị ROLLBACK ở cuối,
-- nên chạy xong DB vẫn trống (Lab 1 không nạp seed).
-- =====================================================================

\echo '=== 0. Database đang dùng ==='
SELECT version();
SELECT current_database();

\echo '=== 1. Schema core có đúng 6 bảng ==='
SELECT COUNT(*) AS table_count
FROM information_schema.tables
WHERE table_schema = 'core' AND table_type = 'BASE TABLE';

SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'core' AND table_type = 'BASE TABLE'
ORDER BY table_name;

\echo '=== 2. Khóa chính (PK) của từng bảng ==='
SELECT tc.table_name, kcu.column_name AS pk_column
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
  ON tc.constraint_name = kcu.constraint_name AND tc.table_schema = kcu.table_schema
WHERE tc.table_schema = 'core' AND tc.constraint_type = 'PRIMARY KEY'
ORDER BY tc.table_name;

\echo '=== 3. Quan hệ khóa ngoại (FK): bảng con -> bảng cha ==='
SELECT conrelid::regclass  AS child_table,
       a.attname           AS fk_column,
       confrelid::regclass AS parent_table
FROM pg_constraint c
JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = ANY (c.conkey)
WHERE c.contype = 'f' AND c.connamespace = 'core'::regnamespace
ORDER BY 1, 2;

\echo '=== 4. Số constraint CHECK / UNIQUE / index ==='
SELECT conrelid::regclass AS table_name,
       COUNT(*) FILTER (WHERE contype = 'c') AS check_count,
       COUNT(*) FILTER (WHERE contype = 'u') AS unique_count
FROM pg_constraint
WHERE connamespace = 'core'::regnamespace
GROUP BY conrelid
ORDER BY 1;

SELECT tablename, indexname
FROM pg_indexes
WHERE schemaname = 'core'
ORDER BY tablename, indexname;

\echo '=== 5. Test: bản ghi hợp lệ được nhận, bản ghi sai bị constraint từ chối ==='
BEGIN;

-- Dữ liệu hợp lệ
INSERT INTO core.categories (category_id, category_name) VALUES ('CAT001', 'Điện thoại');
INSERT INTO core.customers (customer_id, full_name, email, signup_date)
VALUES ('CUS000001', 'Nguyen Van A', 'a@example.com', '2026-01-01 09:00:00+07');
INSERT INTO core.products (product_id, product_name, category_id, unit_price, cost_price)
VALUES ('PRD000001', 'Phone X', 'CAT001', 10000000, 8000000);
INSERT INTO core.orders (order_id, customer_id, order_date, status, channel, gross_amount, discount_amount, net_amount)
VALUES ('ORD000001', 'CUS000001', '2026-11-01 10:00:00+07', 'completed', 'web', 10000000, 500000, 9500000);
INSERT INTO core.order_items (order_item_id, order_id, product_id, quantity, unit_price, discount_amount)
VALUES ('ITM00000001', 'ORD000001', 'PRD000001', 1, 10000000, 500000);
INSERT INTO core.payments (payment_id, order_id, payment_date, amount, payment_method, status)
VALUES ('PAY000001', 'ORD000001', '2026-11-01 10:05:00+07', 9500000, 'card', 'success');

SELECT 'customers' AS tbl, COUNT(*) FROM core.customers
UNION ALL SELECT 'orders', COUNT(*) FROM core.orders
UNION ALL SELECT 'payments', COUNT(*) FROM core.payments;

-- Mỗi test chạy 1 câu INSERT sai; nếu bị chặn -> in "PASS: <lỗi>", nếu lọt -> báo FAIL
CREATE OR REPLACE FUNCTION pg_temp.expect_reject(p_name TEXT, p_sql TEXT)
RETURNS VOID AS $$
BEGIN
    EXECUTE p_sql;
    RAISE WARNING 'FAIL  [%] bản ghi sai KHÔNG bị chặn', p_name;
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'PASS  [%] bị chặn: %', p_name, SQLERRM;
END;
$$ LANGUAGE plpgsql;

SELECT pg_temp.expect_reject('quantity <= 0',
  $q$INSERT INTO core.order_items (order_item_id, order_id, product_id, quantity, unit_price)
     VALUES ('ITM00000002', 'ORD000001', 'PRD000001', 0, 100)$q$);

SELECT pg_temp.expect_reject('amount âm',
  $q$INSERT INTO core.payments (payment_id, order_id, payment_date, amount, payment_method)
     VALUES ('PAY000002', 'ORD000001', '2026-11-02 10:00:00+07', -1, 'cash')$q$);

SELECT pg_temp.expect_reject('giá sản phẩm âm',
  $q$INSERT INTO core.products (product_id, product_name, category_id, unit_price, cost_price)
     VALUES ('PRD000002', 'Bad', 'CAT001', -5, 0)$q$);

SELECT pg_temp.expect_reject('order status sai enum',
  $q$INSERT INTO core.orders (order_id, customer_id, order_date, status, channel)
     VALUES ('ORD000002', 'CUS000001', '2026-11-01', 'done', 'web')$q$);

SELECT pg_temp.expect_reject('discount > gross',
  $q$INSERT INTO core.orders (order_id, customer_id, order_date, channel, gross_amount, discount_amount, net_amount)
     VALUES ('ORD000003', 'CUS000001', '2026-11-01', 'web', 100, 200, 0)$q$);

SELECT pg_temp.expect_reject('FK: customer không tồn tại',
  $q$INSERT INTO core.orders (order_id, customer_id, order_date, channel)
     VALUES ('ORD000004', 'CUS999999', '2026-11-01', 'web')$q$);

SELECT pg_temp.expect_reject('FK: payment cho order không tồn tại',
  $q$INSERT INTO core.payments (payment_id, order_id, payment_date, amount, payment_method)
     VALUES ('PAY000003', 'ORD999999', '2026-11-01', 100, 'cash')$q$);

SELECT pg_temp.expect_reject('email trùng',
  $q$INSERT INTO core.customers (customer_id, full_name, email, signup_date)
     VALUES ('CUS000002', 'Tran B', 'a@example.com', '2026-01-01')$q$);

SELECT pg_temp.expect_reject('email sai định dạng',
  $q$INSERT INTO core.customers (customer_id, full_name, email, signup_date)
     VALUES ('CUS000003', 'Le C', 'not-an-email', '2026-01-01')$q$);

SELECT pg_temp.expect_reject('ID sai định dạng',
  $q$INSERT INTO core.customers (customer_id, full_name, email, signup_date)
     VALUES ('C1', 'Pham D', 'd@example.com', '2026-01-01')$q$);

SELECT pg_temp.expect_reject('Bonus: order_date ở tương lai',
  $q$INSERT INTO core.orders (order_id, customer_id, order_date, channel)
     VALUES ('ORD000005', 'CUS000001', NOW() + INTERVAL '30 days', 'web')$q$);

SELECT pg_temp.expect_reject('Bonus: payment_date < order_date',
  $q$INSERT INTO core.payments (payment_id, order_id, payment_date, amount, payment_method)
     VALUES ('PAY000004', 'ORD000001', '2026-10-01 10:00:00+07', 100, 'cash')$q$);

ROLLBACK;

\echo '=== 6. Sau ROLLBACK, các bảng vẫn trống ==='
SELECT COUNT(*) AS customers_after_rollback FROM core.customers;
