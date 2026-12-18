# Buổi 4 – Thiết kế Sales Data Mart

## 1. Business process & grain
- **Process:** bán hàng (sales).
- **Grain:** 1 dòng `mart.fact_sales` = 1 dòng `core.order_items` (1 sản phẩm trong 1 đơn).
- Lý do: grain thấp nhất có sẵn, cộng lên được theo ngày, khách, sản phẩm/category, phương thức thanh toán, trạng thái đơn. KPI cấp đơn (số đơn, AOV) dùng `COUNT(DISTINCT order_id)`.

## 2. Dimensions & fact (star schema, schema `mart`)
| Bảng | Key | Nguồn | Ghi chú |
|---|---|---|---|
| dim_date | date_key (YYYYMMDD) | generate_series theo năm của order_date | ngày, thứ, tuần, tháng, quý, cuối tuần |
| dim_customer | customer_key (surrogate) | core.customers | SCD type 1 |
| dim_product | product_key (surrogate) | core.products + core.categories | denormalize category, parent category |
| dim_payment_method | payment_method_key | danh sách cố định | thêm `unknown` cho đơn chưa có payment |
| dim_order_status | order_status_key | danh sách cố định | `is_revenue` = chỉ completed |
| **fact_sales** | sales_key, order_item_id (unique) | core.order_items + orders + payments | measures bên dưới |

**Measures:** quantity, unit_price, gross_amount = qty × unit_price, discount_amount, net_amount = gross − discount, cost_amount = qty × cost_price, gross_profit = net − cost. Degenerate: order_id, channel.

**Phương thức thanh toán của đơn:** ưu tiên payment `success`, sau đó payment mới nhất; đơn chưa có payment → `unknown`.

```
            dim_date
               |
dim_customer — fact_sales — dim_product
               |        \
   dim_payment_method   dim_order_status
```

## 3. DDL & load
File `sql/student/04_data_mart.sql` (chạy lại được): DROP/CREATE schema `mart`, load dimension trước, fact sau.
```
docker exec -i ecommerce-postgres psql -U de_user -d ecommerce -v ON_ERROR_STOP=1 < sql/student/04_data_mart.sql
```
Kết quả load: dim_date 365, dim_customer 1000, dim_product 500, dim_payment_method 5, dim_order_status 5, fact_sales 12 717.

## 4. KPI từ mart
Doanh thu/AOV theo tháng, top category, doanh thu theo phương thức thanh toán, theo segment × kênh, tỷ lệ huỷ đơn. KPI tháng khớp đúng kết quả buổi 3 (tính trên OLTP).

## 5. Đối soát OLTP ↔ Data Mart (tất cả PASS)
| # | Check | Kết quả |
|---|---|---|
| 5.1 | Số dòng order_items = fact_sales (12 717) | PASS |
| 5.2 | Số đơn (5 000) và số khách có đơn (994) | PASS |
| 5.3 | Tổng quantity / gross / discount / net | PASS |
| 5.4 | Doanh thu completed theo tháng: orders.order_total vs mart | PASS (diff = 0 cả 6 tháng) |
| 5.5 | Từng đơn khớp order_total, không thiếu/thừa item | PASS (0 / 0 / 0) |

## Minh chứng
- `docs/evidence/04-data-mart-results.txt` – log chạy đầy đủ (DDL, load, KPI, đối soát)
- `docs/evidence/04-mart-schema.txt` – cấu trúc bảng mart
- `docs/evidence/04-docker-ps.txt` – container Postgres đang chạy
