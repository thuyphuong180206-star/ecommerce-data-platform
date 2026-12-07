# E-commerce Data Platform – AI-Native Data Engineer

Repo thực hành xuyên suốt khóa học. Buổi 1: thiết kế OLTP schema `core` (6 bảng) trên PostgreSQL 16.

## Cấu trúc

```
database/ecommerce_oltp.dbml     ERD (DBML, vẽ trên dbdiagram.io)
docs/                            business requirements, data contract, reflection, evidence
labs/session_01.md               đề lab buổi 1
sql/student/01_create_oltp.sql   DDL schema core
sql/student/01_verify.sql        SQL kiểm chứng
sql/README.md                    hướng dẫn chạy
docker-compose.yml, .env.example PostgreSQL 16 (+ mock API cho buổi sau)
```

## Chạy nhanh

Xem [sql/README.md](sql/README.md).

## Minh chứng buổi 1

- ERD dbdiagram: https://dbdiagram.io/d/ecommerce_oltp-6b16934f07275d76d32ae353

| Yêu cầu | File |
|---|---|
| Docker container running | [docs/evidence/01-docker-ps.png](docs/evidence/01-docker-ps.png) |
| DBeaver kết nối | [docs/evidence/01-dbeaver.png](docs/evidence/01-dbeaver.png) |
| Verify DB (`version()`, `current_database()`) | [docs/evidence/01-verify-db.txt](docs/evidence/01-verify-db.txt) |
| ERD | [docs/evidence/01-erd.png](docs/evidence/01-erd.png), [database/ecommerce_oltp.dbml](database/ecommerce_oltp.dbml) |
| DDL | [sql/student/01_create_oltp.sql](sql/student/01_create_oltp.sql) |
| Log chạy DDL | [docs/evidence/01-ddl-log.txt](docs/evidence/01-ddl-log.txt) |
| Kiểm chứng 6 bảng, FK, bản ghi sai bị chặn | [docs/evidence/01-verify-schema.txt](docs/evidence/01-verify-schema.txt) |
| Git log | [docs/evidence/01-git-log.png](docs/evidence/01-git-log.png) |
| Reflection | [docs/reflection_01.md](docs/reflection_01.md) |
| Bonus (CHECK/DEFAULT/trigger, sql/README) | cuối `01_create_oltp.sql` (`-- Session 01 Bonus`), [sql/README.md](sql/README.md) |

Ghi chú thiết kế: đề BTVN gợi ý 7 bảng có `order_status` và ID SERIAL; repo theo `labs/session_01.md` + data contract nên dùng **6 bảng**, ID dạng `CUS000001`, trạng thái kiểm soát bằng `CHECK IN (...)`.
