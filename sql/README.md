# Hướng dẫn chạy SQL – Lab 1

Chạy trong PowerShell tại thư mục gốc repo. Docker Desktop phải đang mở.

## 1. Tạo database (PostgreSQL 16 trong Docker)

```powershell
docker compose up -d postgres      # chỉ chạy postgres; mock-api dùng từ buổi sau
docker compose ps                  # ecommerce-postgres phải là Up (healthy)
```

Database `ecommerce`, user `de_user` / `de_password` được tạo tự động theo `.env.example`.

## 2. Tạo schema + 6 bảng

```powershell
docker cp sql ecommerce-postgres:/tmp/        # chép thư mục sql vào container (giữ nguyên UTF-8)
docker exec ecommerce-postgres psql -U de_user -d ecommerce -v ON_ERROR_STOP=1 -f /tmp/sql/student/01_create_oltp.sql
```

Kết quả mong đợi: `CREATE SCHEMA`, `CREATE TABLE` x6, `CREATE INDEX` x12, không có `ERROR`.
Script chạy lại nhiều lần được (dùng `IF NOT EXISTS`).

## 3. Kiểm chứng

```powershell
docker exec ecommerce-postgres psql -U de_user -d ecommerce -f /tmp/sql/student/01_verify.sql
```

Kiểm tra:
- `table_count = 6` trong schema `core`
- 6 FK: products→categories, orders→customers, order_items→orders, order_items→products, payments→orders
- 12 dòng `PASS [...] bị chặn: ... violates ... constraint` (bản ghi sai bị từ chối)
- Cuối cùng `customers_after_rollback = 0` (test không để lại dữ liệu)

## Làm lại từ đầu (DB trống)

```powershell
docker compose down -v     # xóa cả volume dữ liệu
docker compose up -d postgres
```

## Thứ tự file

| File | Nội dung |
|---|---|
| `student/01_create_oltp.sql` | DDL: schema `core`, 6 bảng, PK/FK/CHECK/UNIQUE, index, phần Bonus |
| `student/01_verify.sql` | Kiểm chứng số bảng, PK, FK, constraint và test bản ghi sai |
