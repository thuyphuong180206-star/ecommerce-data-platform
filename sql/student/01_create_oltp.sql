-- =====================================================================
-- Lab 1 - Session 01: OLTP schema cho E-commerce Data Platform
-- Database : ecommerce (PostgreSQL 16)
-- Schema   : core
-- Nguồn    : docs/business_requirements.md + docs/data_contract.md
-- Chạy lại nhiều lần không lỗi (IF NOT EXISTS / DROP ... IF EXISTS).
--
-- Quan hệ giữa các bảng (cha -> con, đều là 1:N):
--   categories  1 --- N  products      (mỗi sản phẩm thuộc đúng 1 category)
--   customers   1 --- N  orders        (mỗi order thuộc đúng 1 customer)
--   orders      1 --- N  order_items   (1 order có 1..N dòng hàng)
--   products    1 --- N  order_items   (1 sản phẩm xuất hiện trong nhiều dòng hàng)
--   orders      1 --- N  payments      (1 order có thể có nhiều lần thanh toán: failed rồi success, refund...)
--
-- Quy ước data type:
--   ID       : VARCHAR có prefix theo data contract (CUS000001, PRD000001...) + CHECK định dạng
--   Tiền     : NUMERIC(14,2), đơn vị VND (không dùng FLOAT vì sai số làm tròn)
--   Thời gian: TIMESTAMPTZ (dữ liệu nguồn có timezone +07:00)
--   Enum     : VARCHAR + CHECK IN (...) theo data contract
--   Audit    : source_system, ingested_at, created_at, updated_at
-- =====================================================================

CREATE SCHEMA IF NOT EXISTS core;

-- ---------------------------------------------------------------------
-- 1. categories (bảng cha của products)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS core.categories (
    category_id     VARCHAR(6)    PRIMARY KEY
                    CHECK (category_id ~ '^CAT[0-9]{3}$'),
    category_name   VARCHAR(100)  NOT NULL UNIQUE,
    description     TEXT,
    -- audit
    source_system   VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at     TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- ---------------------------------------------------------------------
-- 2. customers (bảng cha của orders)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS core.customers (
    customer_id     VARCHAR(9)    PRIMARY KEY
                    CHECK (customer_id ~ '^CUS[0-9]{6}$'),
    full_name       VARCHAR(150)  NOT NULL,
    -- BR1: email hợp lệ và không trùng
    email           VARCHAR(255)  NOT NULL UNIQUE
                    CHECK (email ~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$'),
    phone           VARCHAR(20),
    city            VARCHAR(100),
    segment         VARCHAR(50),
    signup_date     TIMESTAMPTZ   NOT NULL,
    status          VARCHAR(10)   NOT NULL DEFAULT 'active'
                    CHECK (status IN ('active', 'inactive')),
    -- audit
    source_system   VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at     TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- ---------------------------------------------------------------------
-- 3. products (con của categories, cha của order_items)
--    FK category_id -> categories: sản phẩm phải thuộc 1 category có thật
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS core.products (
    product_id      VARCHAR(9)    PRIMARY KEY
                    CHECK (product_id ~ '^PRD[0-9]{6}$'),
    product_name    VARCHAR(200)  NOT NULL,
    category_id     VARCHAR(6)    NOT NULL
                    REFERENCES core.categories (category_id),
    -- BR2: giá bán và giá vốn không âm
    unit_price      NUMERIC(14,2) NOT NULL CHECK (unit_price >= 0),
    cost_price      NUMERIC(14,2) NOT NULL CHECK (cost_price >= 0),
    status          VARCHAR(15)   NOT NULL DEFAULT 'active'
                    CHECK (status IN ('active', 'inactive', 'discontinued')),
    -- audit
    source_system   VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at     TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- ---------------------------------------------------------------------
-- 4. orders (con của customers, cha của order_items và payments)
--    FK customer_id -> customers: BR3 order thuộc đúng 1 customer
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS core.orders (
    order_id        VARCHAR(9)    PRIMARY KEY
                    CHECK (order_id ~ '^ORD[0-9]{6}$'),
    customer_id     VARCHAR(9)    NOT NULL
                    REFERENCES core.customers (customer_id),
    order_date      TIMESTAMPTZ   NOT NULL,
    -- BR5: trạng thái order
    status          VARCHAR(10)   NOT NULL DEFAULT 'pending'
                    CHECK (status IN ('pending', 'confirmed', 'shipped', 'completed', 'cancelled')),
    channel         VARCHAR(15)   NOT NULL
                    CHECK (channel IN ('web', 'mobile_app', 'social')),
    gross_amount    NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (gross_amount >= 0),
    discount_amount NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
    net_amount      NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (net_amount >= 0),
    -- audit
    source_system   VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at     TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    -- BR4: discount không vượt gross; net = gross - discount
    CONSTRAINT chk_orders_discount_le_gross CHECK (discount_amount <= gross_amount),
    CONSTRAINT chk_orders_net_amount        CHECK (net_amount = gross_amount - discount_amount)
);

-- ---------------------------------------------------------------------
-- 5. order_items (con của orders và products)
--    FK order_id   -> orders  : dòng hàng phải thuộc 1 order có thật
--    FK product_id -> products: dòng hàng phải là sản phẩm có thật
--    ON DELETE CASCADE: xóa order thì xóa luôn các dòng hàng của nó
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS core.order_items (
    order_item_id   VARCHAR(11)   PRIMARY KEY
                    CHECK (order_item_id ~ '^ITM[0-9]{8}$'),
    order_id        VARCHAR(9)    NOT NULL
                    REFERENCES core.orders (order_id) ON DELETE CASCADE,
    product_id      VARCHAR(9)    NOT NULL
                    REFERENCES core.products (product_id),
    -- BR4: quantity > 0, discount không âm và không vượt gross của dòng
    quantity        INTEGER       NOT NULL CHECK (quantity > 0),
    unit_price      NUMERIC(14,2) NOT NULL CHECK (unit_price >= 0),
    discount_amount NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
    -- audit
    source_system   VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at     TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_items_discount_le_gross CHECK (discount_amount <= quantity * unit_price),
    -- 1 sản phẩm chỉ xuất hiện 1 lần trong 1 order (tăng quantity thay vì thêm dòng)
    CONSTRAINT uq_items_order_product UNIQUE (order_id, product_id)
);

-- ---------------------------------------------------------------------
-- 6. payments (con của orders)
--    FK order_id -> orders: BR7 payment phải tham chiếu order tồn tại
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS core.payments (
    payment_id      VARCHAR(9)    PRIMARY KEY
                    CHECK (payment_id ~ '^PAY[0-9]{6}$'),
    order_id        VARCHAR(9)    NOT NULL
                    REFERENCES core.orders (order_id),
    payment_date    TIMESTAMPTZ   NOT NULL,
    amount          NUMERIC(14,2) NOT NULL CHECK (amount >= 0),
    payment_method  VARCHAR(15)   NOT NULL
                    CHECK (payment_method IN ('cash', 'bank_transfer', 'card', 'e_wallet')),
    -- BR6: trạng thái payment
    status          VARCHAR(10)   NOT NULL DEFAULT 'pending'
                    CHECK (status IN ('pending', 'success', 'failed', 'refunded')),
    -- audit
    source_system   VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at     TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- ---------------------------------------------------------------------
-- 7. Indexes: cột FK (PostgreSQL không tự tạo index cho FK) và cột lọc theo thời gian
-- ---------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_products_category_id   ON core.products (category_id);
CREATE INDEX IF NOT EXISTS idx_orders_customer_id     ON core.orders (customer_id);
CREATE INDEX IF NOT EXISTS idx_orders_order_date      ON core.orders (order_date);
CREATE INDEX IF NOT EXISTS idx_orders_status          ON core.orders (status);
CREATE INDEX IF NOT EXISTS idx_order_items_order_id   ON core.order_items (order_id);
CREATE INDEX IF NOT EXISTS idx_order_items_product_id ON core.order_items (product_id);
CREATE INDEX IF NOT EXISTS idx_payments_order_id      ON core.payments (order_id);
CREATE INDEX IF NOT EXISTS idx_payments_payment_date  ON core.payments (payment_date);
-- BR8: nạp incremental theo updated_at
CREATE INDEX IF NOT EXISTS idx_customers_updated_at   ON core.customers (updated_at);
CREATE INDEX IF NOT EXISTS idx_products_updated_at    ON core.products (updated_at);
CREATE INDEX IF NOT EXISTS idx_orders_updated_at      ON core.orders (updated_at);
CREATE INDEX IF NOT EXISTS idx_payments_updated_at    ON core.payments (updated_at);

-- =====================================================================
-- Session 01 Bonus
-- =====================================================================

-- (a) CHECK: order_date không ở tương lai (cho lệch 5 phút do đồng hồ máy)
ALTER TABLE core.orders DROP CONSTRAINT IF EXISTS chk_orders_order_date_not_future;
ALTER TABLE core.orders ADD CONSTRAINT chk_orders_order_date_not_future
    CHECK (order_date <= NOW() + INTERVAL '5 minutes');

-- (b) CHECK: payment_date không ở tương lai
ALTER TABLE core.payments DROP CONSTRAINT IF EXISTS chk_payments_date_not_future;
ALTER TABLE core.payments ADD CONSTRAINT chk_payments_date_not_future
    CHECK (payment_date <= NOW() + INTERVAL '5 minutes');

-- (c) BR7: payment_date >= order_date. So sánh 2 bảng khác nhau nên CHECK
--     không làm được -> dùng trigger BEFORE INSERT/UPDATE.
CREATE OR REPLACE FUNCTION core.fn_check_payment_date()
RETURNS TRIGGER AS $$
DECLARE
    v_order_date TIMESTAMPTZ;
BEGIN
    SELECT order_date INTO v_order_date FROM core.orders WHERE order_id = NEW.order_id;
    IF v_order_date IS NOT NULL AND NEW.payment_date < v_order_date THEN
        RAISE EXCEPTION 'payment_date (%) must be >= order_date (%) for order %',
            NEW.payment_date, v_order_date, NEW.order_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_payments_check_date ON core.payments;
CREATE TRIGGER trg_payments_check_date
    BEFORE INSERT OR UPDATE OF payment_date, order_id ON core.payments
    FOR EACH ROW EXECUTE FUNCTION core.fn_check_payment_date();

-- (d) DEFAULT cho audit fields: created_at / updated_at / ingested_at DEFAULT NOW(),
--     source_system DEFAULT 'manual' đã khai báo ngay trong từng CREATE TABLE ở trên.
