-- =====================================================================
-- Session 01 - Tạo schema core (OLTP) khớp data/seed/*.csv
-- Chạy lại nhiều lần được (IF NOT EXISTS / DROP ... IF EXISTS).
-- Thứ tự tạo bảng theo FK: categories -> customers, products -> orders -> order_items, payments
-- =====================================================================

CREATE SCHEMA IF NOT EXISTS core;

-- ---------- categories ----------
CREATE TABLE IF NOT EXISTS core.categories (
    category_id         VARCHAR(6)    PRIMARY KEY
                        CHECK (category_id ~ '^CAT[0-9]{3}$'),
    category_name       VARCHAR(100)  NOT NULL UNIQUE,
    parent_category_id  VARCHAR(6)    NULL
                        REFERENCES core.categories (category_id),
    ingested_at         TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_at          TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- ---------- customers ----------
CREATE TABLE IF NOT EXISTS core.customers (
    customer_id       VARCHAR(9)    PRIMARY KEY
                      CHECK (customer_id ~ '^CUS[0-9]{6}$'),
    full_name         VARCHAR(150)  NOT NULL,
    email             VARCHAR(255)  NOT NULL UNIQUE
                      CHECK (email ~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$'),
    phone             VARCHAR(20),
    city              VARCHAR(100),
    customer_segment  VARCHAR(50),
    status            VARCHAR(10)   NOT NULL DEFAULT 'active'
                      CHECK (status IN ('active', 'inactive')),
    source_system     VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at       TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_at        TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- ---------- products ----------
CREATE TABLE IF NOT EXISTS core.products (
    product_id      VARCHAR(9)    PRIMARY KEY
                    CHECK (product_id ~ '^PRD[0-9]{6}$'),
    product_name    VARCHAR(200)  NOT NULL,
    category_id     VARCHAR(6)    NOT NULL
                    REFERENCES core.categories (category_id),
    unit_price      NUMERIC(14,2) NOT NULL CHECK (unit_price >= 0),
    cost_price      NUMERIC(14,2) NOT NULL CHECK (cost_price >= 0),
    status          VARCHAR(15)   NOT NULL DEFAULT 'active'
                    CHECK (status IN ('active', 'inactive', 'discontinued')),
    source_system   VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at     TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- ---------- orders ----------
CREATE TABLE IF NOT EXISTS core.orders (
    order_id        VARCHAR(9)    PRIMARY KEY
                    CHECK (order_id ~ '^ORD[0-9]{6}$'),
    customer_id     VARCHAR(9)    NOT NULL
                    REFERENCES core.customers (customer_id),
    order_date      TIMESTAMPTZ   NOT NULL,
    status          VARCHAR(10)   NOT NULL DEFAULT 'pending'
                    CHECK (status IN ('pending', 'confirmed', 'shipped', 'completed', 'cancelled')),
    shipping_city   VARCHAR(100),
    channel         VARCHAR(15)   NOT NULL
                    CHECK (channel IN ('web', 'mobile_app', 'social')),
    order_total     NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (order_total >= 0),
    source_system   VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at     TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- ---------- order_items ----------
CREATE TABLE IF NOT EXISTS core.order_items (
    order_item_id   VARCHAR(11)   PRIMARY KEY
                    CHECK (order_item_id ~ '^ITM[0-9]{8}$'),
    order_id        VARCHAR(9)    NOT NULL
                    REFERENCES core.orders (order_id) ON DELETE CASCADE,
    product_id      VARCHAR(9)    NOT NULL
                    REFERENCES core.products (product_id),
    quantity        INTEGER       NOT NULL CHECK (quantity > 0),
    unit_price      NUMERIC(14,2) NOT NULL CHECK (unit_price >= 0),
    discount_amount NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
    source_system   VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at     TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_items_discount_le_gross CHECK (discount_amount <= quantity * unit_price),
    CONSTRAINT uq_items_order_product UNIQUE (order_id, product_id)
);

-- ---------- payments ----------
CREATE TABLE IF NOT EXISTS core.payments (
    payment_id      VARCHAR(9)    PRIMARY KEY
                    CHECK (payment_id ~ '^PAY[0-9]{6}$'),
    order_id        VARCHAR(9)    NOT NULL
                    REFERENCES core.orders (order_id),
    payment_date    TIMESTAMPTZ   NOT NULL,
    payment_method  VARCHAR(15)   NOT NULL
                    CHECK (payment_method IN ('cash', 'bank_transfer', 'card', 'e_wallet')),
    payment_status  VARCHAR(10)   NOT NULL DEFAULT 'pending'
                    CHECK (payment_status IN ('pending', 'success', 'failed', 'refunded')),
    amount          NUMERIC(14,2) NOT NULL CHECK (amount >= 0),
    source_system   VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at     TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- ---------- indexes ----------
CREATE INDEX IF NOT EXISTS idx_categories_parent_id   ON core.categories (parent_category_id);
CREATE INDEX IF NOT EXISTS idx_products_category_id   ON core.products (category_id);
CREATE INDEX IF NOT EXISTS idx_orders_customer_id     ON core.orders (customer_id);
CREATE INDEX IF NOT EXISTS idx_orders_order_date      ON core.orders (order_date);
CREATE INDEX IF NOT EXISTS idx_orders_status          ON core.orders (status);
CREATE INDEX IF NOT EXISTS idx_order_items_order_id   ON core.order_items (order_id);
CREATE INDEX IF NOT EXISTS idx_order_items_product_id ON core.order_items (product_id);
CREATE INDEX IF NOT EXISTS idx_payments_order_id      ON core.payments (order_id);
CREATE INDEX IF NOT EXISTS idx_payments_payment_date  ON core.payments (payment_date);
CREATE INDEX IF NOT EXISTS idx_customers_updated_at   ON core.customers (updated_at);
CREATE INDEX IF NOT EXISTS idx_products_updated_at    ON core.products (updated_at);
CREATE INDEX IF NOT EXISTS idx_orders_updated_at      ON core.orders (updated_at);
CREATE INDEX IF NOT EXISTS idx_payments_updated_at    ON core.payments (updated_at);

-- ---------- ràng buộc thời gian ----------
ALTER TABLE core.orders DROP CONSTRAINT IF EXISTS chk_orders_order_date_not_future;
ALTER TABLE core.orders ADD CONSTRAINT chk_orders_order_date_not_future
    CHECK (order_date <= NOW() + INTERVAL '5 minutes');
ALTER TABLE core.payments DROP CONSTRAINT IF EXISTS chk_payments_date_not_future;
ALTER TABLE core.payments ADD CONSTRAINT chk_payments_date_not_future
    CHECK (payment_date <= NOW() + INTERVAL '5 minutes');

-- ---------- trigger: payment_date >= order_date ----------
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
