# BTVN buổi 2 – Business Questions

Doanh thu = `order_total` của bảng `core.orders`. Trừ khi ghi chú, các câu tính trên mọi status.

## Câu 1: Total revenue tháng 7/2026

```sql
SELECT COALESCE(SUM(order_total), 0) AS revenue_2026_07, COUNT(*) AS orders_2026_07
FROM core.orders
WHERE order_date >= '2026-07-01' AND order_date < '2026-08-01';
```

**Đáp án:** 0 (0 đơn).
**Nhận xét:** dữ liệu chỉ đến 29/06/2026, nên tháng 7/2026 không có đơn nào.

## Câu 2: Customer có tổng chi tiêu cao nhất

```sql
SELECT c.customer_id, c.full_name, SUM(o.order_total) AS total_spent
FROM core.orders o
JOIN core.customers c ON c.customer_id = o.customer_id
GROUP BY c.customer_id, c.full_name
ORDER BY total_spent DESC
LIMIT 1;
```

**Đáp án:** CUS000575, Jessica Marquez, 209,701,000 VND.
**Nhận xét:** con số này gồm cả đơn cancelled. Nếu chỉ tính đơn completed, người đứng đầu là CUS000736 (Gordon Rogers, 173,654,000 VND).

## Câu 3: Category có số lượng orders cao nhất

```sql
SELECT cat.category_name, COUNT(DISTINCT oi.order_id) AS orders
FROM core.order_items oi
JOIN core.products p     ON p.product_id = oi.product_id
JOIN core.categories cat ON cat.category_id = p.category_id
GROUP BY cat.category_name
ORDER BY orders DESC
LIMIT 3;
```

**Đáp án:** Kitchen, 1,046 đơn (Skincare 1,039; Phones 883).
**Nhận xét:** Kitchen và Skincare gần ngang nhau, chênh 7 đơn.

## Câu 4: Average order value (AOV)

```sql
SELECT ROUND(AVG(order_total), 2) AS aov_all_status
FROM core.orders;
```

**Đáp án:** 12,341,286.40 VND (mọi status, 5,000 đơn).
**Nhận xét:** AOV chỉ tính đơn completed dao động từ 11.96 đến 12.64 triệu mỗi tháng (xem `02-lab-results.txt`).

## Câu 5: Số customers có hơn 3 orders

```sql
SELECT COUNT(*) AS customers_over_3_orders
FROM (
    SELECT customer_id
    FROM core.orders
    GROUP BY customer_id
    HAVING COUNT(*) > 3
) t;
```

**Đáp án:** 719 customers.
**Nhận xét:** 719 trên 994 khách có đơn (khoảng 72%) đã mua trên 3 lần, tần suất mua lặp lại khá cao.
