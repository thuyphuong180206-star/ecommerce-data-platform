-- =====================================================================
-- Buổi 3 – SQL nâng cao cho KPI & Customer Analytics
-- Quy ước: doanh thu = core.orders.order_total, chỉ tính status = 'completed'
--          doanh thu dòng hàng = quantity * unit_price - discount_amount
--          ngày/tháng tính theo giờ VN (Asia/Ho_Chi_Minh)
-- =====================================================================
SET TIME ZONE 'Asia/Ho_Chi_Minh';

-- ---------------------------------------------------------------------
-- TODO 1: Refactor business report bằng CTE nhiều bước
-- Báo cáo KPI theo tháng: orders, customers, revenue, AOV, % tăng trưởng MoM
-- ---------------------------------------------------------------------
\echo '=== TODO 1: Monthly KPI report (CTE nhiều bước) ==='
WITH completed_orders AS (          -- B1: lọc đơn hợp lệ
    SELECT order_id, customer_id, order_total,
           DATE_TRUNC('month', order_date)::date AS order_month
    FROM core.orders
    WHERE status = 'completed'
),
monthly_kpi AS (                    -- B2: tổng hợp theo tháng
    SELECT order_month,
           COUNT(*)                    AS orders,
           COUNT(DISTINCT customer_id) AS customers,
           SUM(order_total)            AS revenue
    FROM completed_orders
    GROUP BY order_month
),
with_prev AS (                      -- B3: lấy doanh thu tháng trước
    SELECT m.*,
           LAG(revenue) OVER (ORDER BY order_month) AS prev_revenue
    FROM monthly_kpi m
)
SELECT order_month,                 -- B4: tính KPI cuối
       orders,
       customers,
       revenue,
       ROUND(revenue / orders, 2) AS aov,
       ROUND((revenue - prev_revenue) / NULLIF(prev_revenue, 0) * 100, 2) AS mom_growth_pct
FROM with_prev
ORDER BY order_month;

-- ---------------------------------------------------------------------
-- TODO 2: Running revenue theo ngày (running total + 7-day moving average)
-- ---------------------------------------------------------------------
\echo '=== TODO 2: Running revenue theo ngày ==='
WITH daily AS (
    SELECT order_date::date AS order_day,
           SUM(order_total) AS daily_revenue
    FROM core.orders
    WHERE status = 'completed'
    GROUP BY 1
)
SELECT order_day,
       daily_revenue,
       SUM(daily_revenue) OVER (ORDER BY order_day
                                ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_revenue,
       SUM(daily_revenue) OVER (PARTITION BY DATE_TRUNC('month', order_day)
                                ORDER BY order_day)                               AS mtd_revenue,
       ROUND(AVG(daily_revenue) OVER (ORDER BY order_day
                                ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 2)     AS ma7_revenue
FROM daily
ORDER BY order_day;

-- Đối soát: dòng running_revenue cuối cùng phải bằng tổng doanh thu completed
\echo '=== TODO 2 – Đối soát running total ==='
WITH daily AS (
    SELECT order_date::date AS order_day, SUM(order_total) AS daily_revenue
    FROM core.orders WHERE status = 'completed' GROUP BY 1
),
running AS (
    SELECT order_day, SUM(daily_revenue) OVER (ORDER BY order_day) AS running_revenue
    FROM daily
)
SELECT (SELECT running_revenue FROM running ORDER BY order_day DESC LIMIT 1) AS last_running_revenue,
       (SELECT SUM(order_total) FROM core.orders WHERE status = 'completed') AS total_completed_revenue,
       CASE WHEN (SELECT running_revenue FROM running ORDER BY order_day DESC LIMIT 1)
               = (SELECT SUM(order_total) FROM core.orders WHERE status = 'completed')
            THEN 'PASS' ELSE 'FAIL' END AS check_result;

-- ---------------------------------------------------------------------
-- TODO 3: DENSE_RANK product trong từng category (top 3 theo doanh thu)
-- So sánh ROW_NUMBER / RANK / DENSE_RANK
-- ---------------------------------------------------------------------
\echo '=== TODO 3: Top 3 product mỗi category (DENSE_RANK) ==='
WITH product_revenue AS (
    SELECT cat.category_name,
           p.product_id,
           p.product_name,
           SUM(oi.quantity)                                     AS units_sold,
           SUM(oi.quantity * oi.unit_price - oi.discount_amount) AS revenue
    FROM core.order_items oi
    JOIN core.orders o       ON o.order_id = oi.order_id
    JOIN core.products p     ON p.product_id = oi.product_id
    JOIN core.categories cat ON cat.category_id = p.category_id
    WHERE o.status = 'completed'
    GROUP BY cat.category_name, p.product_id, p.product_name
),
ranked AS (
    SELECT pr.*,
           ROW_NUMBER() OVER w AS row_num,
           RANK()       OVER w AS rnk,
           DENSE_RANK() OVER w AS dense_rnk
    FROM product_revenue pr
    WINDOW w AS (PARTITION BY category_name ORDER BY revenue DESC)
)
SELECT category_name, dense_rnk, row_num, rnk, product_id, product_name, units_sold, revenue
FROM ranked
WHERE dense_rnk <= 3
ORDER BY category_name, dense_rnk, product_id;

-- ---------------------------------------------------------------------
-- TODO 4: first_purchase, recency, frequency, monetary (RFM-like)
-- Mốc tham chiếu = ngày đặt hàng lớn nhất trong dữ liệu (không dùng NOW()
-- để kết quả chạy lại vẫn giống nhau)
-- ---------------------------------------------------------------------
\echo '=== TODO 4: RFM-like – top 20 khách theo monetary ==='
CREATE OR REPLACE VIEW core.v_customer_rfm AS
WITH ref AS (
    SELECT MAX(order_date)::date AS ref_date FROM core.orders
),
cust AS (
    SELECT customer_id,
           MIN(order_date)::date AS first_purchase,
           MAX(order_date)::date AS last_purchase,
           COUNT(*)              AS frequency,
           SUM(order_total)      AS monetary
    FROM core.orders
    WHERE status = 'completed'
    GROUP BY customer_id
),
rfm AS (
    SELECT c.*,
           ref.ref_date - c.last_purchase                     AS recency_days,
           NTILE(5) OVER (ORDER BY ref.ref_date - c.last_purchase DESC) AS r_score,
           NTILE(5) OVER (ORDER BY c.frequency)                AS f_score,
           NTILE(5) OVER (ORDER BY c.monetary)                 AS m_score
    FROM cust c CROSS JOIN ref
)
SELECT customer_id, first_purchase, last_purchase, recency_days, frequency, monetary,
       r_score, f_score, m_score,
       CONCAT(r_score, f_score, m_score) AS rfm_code,
       CASE
           WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN 'Champions'
           WHEN r_score >= 3 AND f_score >= 3                  THEN 'Loyal'
           WHEN r_score >= 4 AND f_score <= 2                  THEN 'New / Promising'
           WHEN r_score <= 2 AND f_score >= 3                  THEN 'At Risk'
           WHEN r_score <= 2 AND f_score <= 2                  THEN 'Hibernating'
           ELSE 'Need Attention'
       END AS segment
FROM rfm;

SELECT r.customer_id, c.full_name, r.first_purchase, r.recency_days,
       r.frequency, r.monetary, r.rfm_code, r.segment
FROM core.v_customer_rfm r
JOIN core.customers c ON c.customer_id = r.customer_id
ORDER BY r.monetary DESC
LIMIT 20;

\echo '=== TODO 4: Phân bố segment ==='
SELECT segment,
       COUNT(*)                          AS customers,
       ROUND(AVG(recency_days), 1)       AS avg_recency_days,
       ROUND(AVG(frequency), 2)          AS avg_frequency,
       ROUND(AVG(monetary), 0)           AS avg_monetary,
       SUM(monetary)                     AS total_monetary
FROM core.v_customer_rfm
GROUP BY segment
ORDER BY total_monetary DESC;

\echo '=== TODO 4 – Đối soát: tổng monetary = tổng doanh thu completed ==='
SELECT (SELECT SUM(monetary) FROM core.v_customer_rfm)                    AS rfm_total,
       (SELECT SUM(order_total) FROM core.orders WHERE status = 'completed') AS orders_total,
       (SELECT COUNT(*) FROM core.v_customer_rfm)                         AS rfm_customers,
       (SELECT COUNT(DISTINCT customer_id) FROM core.orders WHERE status = 'completed') AS buying_customers;

-- ---------------------------------------------------------------------
-- TODO 5: cohort_month × activity_month (retention theo cohort)
-- cohort_month = tháng mua (completed) đầu tiên; month_number = số tháng kể từ cohort
-- ---------------------------------------------------------------------
\echo '=== TODO 5: Cohort analysis (dạng dài) ==='
WITH first_order AS (
    SELECT customer_id,
           DATE_TRUNC('month', MIN(order_date))::date AS cohort_month
    FROM core.orders
    WHERE status = 'completed'
    GROUP BY customer_id
),
activity AS (
    SELECT DISTINCT o.customer_id,
           DATE_TRUNC('month', o.order_date)::date AS activity_month
    FROM core.orders o
    WHERE o.status = 'completed'
),
cohort_activity AS (
    SELECT f.cohort_month,
           a.activity_month,
           (EXTRACT(YEAR FROM AGE(a.activity_month, f.cohort_month)) * 12
            + EXTRACT(MONTH FROM AGE(a.activity_month, f.cohort_month)))::int AS month_number,
           COUNT(DISTINCT a.customer_id) AS active_customers
    FROM first_order f
    JOIN activity a ON a.customer_id = f.customer_id
    GROUP BY 1, 2, 3
),
cohort_size AS (
    SELECT cohort_month, COUNT(*) AS cohort_customers
    FROM first_order GROUP BY cohort_month
)
SELECT ca.cohort_month,
       ca.activity_month,
       ca.month_number,
       cs.cohort_customers,
       ca.active_customers,
       ROUND(ca.active_customers * 100.0 / cs.cohort_customers, 1) AS retention_pct
FROM cohort_activity ca
JOIN cohort_size cs ON cs.cohort_month = ca.cohort_month
ORDER BY ca.cohort_month, ca.month_number;

\echo '=== TODO 5: Cohort retention matrix (% theo month_number) ==='
WITH first_order AS (
    SELECT customer_id, DATE_TRUNC('month', MIN(order_date))::date AS cohort_month
    FROM core.orders WHERE status = 'completed' GROUP BY customer_id
),
activity AS (
    SELECT DISTINCT customer_id, DATE_TRUNC('month', order_date)::date AS activity_month
    FROM core.orders WHERE status = 'completed'
),
joined AS (
    SELECT f.cohort_month, a.customer_id,
           (EXTRACT(YEAR FROM AGE(a.activity_month, f.cohort_month)) * 12
            + EXTRACT(MONTH FROM AGE(a.activity_month, f.cohort_month)))::int AS m
    FROM first_order f JOIN activity a ON a.customer_id = f.customer_id
)
SELECT cohort_month,
       COUNT(DISTINCT customer_id) FILTER (WHERE m = 0) AS size,
       ROUND(NULLIF(COUNT(DISTINCT customer_id) FILTER (WHERE m = 1), 0) * 100.0 / COUNT(DISTINCT customer_id) FILTER (WHERE m = 0), 1) AS m1,
       ROUND(NULLIF(COUNT(DISTINCT customer_id) FILTER (WHERE m = 2), 0) * 100.0 / COUNT(DISTINCT customer_id) FILTER (WHERE m = 0), 1) AS m2,
       ROUND(NULLIF(COUNT(DISTINCT customer_id) FILTER (WHERE m = 3), 0) * 100.0 / COUNT(DISTINCT customer_id) FILTER (WHERE m = 0), 1) AS m3,
       ROUND(NULLIF(COUNT(DISTINCT customer_id) FILTER (WHERE m = 4), 0) * 100.0 / COUNT(DISTINCT customer_id) FILTER (WHERE m = 0), 1) AS m4,
       ROUND(NULLIF(COUNT(DISTINCT customer_id) FILTER (WHERE m = 5), 0) * 100.0 / COUNT(DISTINCT customer_id) FILTER (WHERE m = 0), 1) AS m5,
       ROUND(NULLIF(COUNT(DISTINCT customer_id) FILTER (WHERE m = 6), 0) * 100.0 / COUNT(DISTINCT customer_id) FILTER (WHERE m = 0), 1) AS m6
FROM joined
GROUP BY cohort_month
ORDER BY cohort_month;

\echo '=== TODO 5 – Đối soát: tổng cohort size = số khách có đơn completed ==='
SELECT (SELECT COUNT(*) FROM (SELECT customer_id FROM core.orders WHERE status = 'completed'
                              GROUP BY customer_id) t) AS total_cohort_customers,
       (SELECT COUNT(DISTINCT customer_id) FROM core.orders WHERE status = 'completed') AS buying_customers;
