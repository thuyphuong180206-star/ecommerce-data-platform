# BTVN buổi 2 – Bonus 2.2: Performance & Optimization

## 1. Vì sao cần INDEX cho cột hay dùng trong WHERE/JOIN

- Không có index, PostgreSQL phải quét tuần tự (Seq Scan) toàn bộ bảng để tìm dòng khớp điều kiện.
- Index là cấu trúc tra cứu (B-tree) trên cột, cho phép tìm nhanh các dòng cần thiết mà không đọc hết bảng.
- Cột dùng trong `WHERE` và khóa `JOIN` (ví dụ `orders.customer_id`) là ứng viên tốt, vì được lọc hoặc ghép liên tục.
- Đổi lại, index tốn dung lượng và làm chậm `INSERT`/`UPDATE`, nên chỉ tạo cho cột thật sự truy vấn thường xuyên.
- Ví dụ trong buổi này là `customer_id` của `core.orders`, dùng để lấy đơn của một khách.

## 2. Query

```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM core.orders WHERE customer_id = 'CUS000001';
```

## 3. Output: CÓ index (`idx_orders_customer_id`)

```
Bitmap Heap Scan on orders  (cost=4.35..31.29 rows=9 width=87) (actual time=0.068..0.081 rows=9 loops=1)
  Recheck Cond: ((customer_id)::text = 'CUS000001'::text)
  Buffers: shared hit=9
  ->  Bitmap Index Scan on idx_orders_customer_id  (cost=0.00..4.35 rows=9 width=0) (actual time=0.064..0.064 rows=9 loops=1)
        Index Cond: ((customer_id)::text = 'CUS000001'::text)
        Buffers: shared hit=2
Execution Time: 0.107 ms
```

## 4. Output: KHÔNG có index (đã `DROP INDEX`)

```
Seq Scan on orders  (cost=0.00..140.50 rows=9 width=87) (actual time=0.045..0.308 rows=9 loops=1)
  Filter: ((customer_id)::text = 'CUS000001'::text)
  Rows Removed by Filter: 4991
  Buffers: shared hit=78
Execution Time: 0.315 ms
```

## 5. Nhận xét

| Chỉ số | Có index | Không có index |
|---|---|---|
| Phương thức quét | Bitmap Index Scan + Bitmap Heap Scan | Seq Scan |
| Dòng đọc bỏ đi | 0 | 4,991 |
| Buffers (số block đọc) | 9 | 78 |
| Execution Time | 0.107 ms | 0.315 ms |

- Cả hai cách đều trả về 9 dòng, nhưng có index chỉ đọc 9 block thay vì 78.
- Chênh lệch thời gian nhỏ vì bảng chỉ có 5,000 dòng và nằm hoàn toàn trong bộ nhớ đệm. Với bảng lớn hơn hàng triệu dòng, khác biệt sẽ rõ hơn nhiều.
- Số liệu lấy từ một lần chạy trên PostgreSQL 16 trong Docker. Thời gian có thể thay đổi giữa các lần chạy.
