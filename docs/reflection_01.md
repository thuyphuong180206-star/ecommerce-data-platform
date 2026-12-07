# Reflection – Session 01

**1. Khó khăn khi cài Docker/DBeaver và cách xử lý.**
Docker Desktop trên Windows cần WSL2 và phải mở ứng dụng trước, nếu không `docker compose` báo không kết nối được Docker engine. Tôi bật WSL2, mở Docker Desktop rồi mới chạy lệnh. Trước khi kết nối DBeaver, tôi kiểm tra port 5432 không bị chiếm và container ở trạng thái healthy.

**2. Lý do chọn data type.**
Tiền dùng `NUMERIC(14,2)` để tính chính xác, không sai số như FLOAT; ví dụ 0.1 + 0.2 với FLOAT ra 0.30000000000000004. Thời gian dùng `TIMESTAMPTZ` vì dữ liệu nguồn có múi giờ +07:00. ID dùng VARCHAR có prefix (`CUS000001`) theo data contract và có CHECK định dạng.

**3. Quan hệ 1:N giữa customers và orders.**
Một khách hàng có nhiều đơn, mỗi đơn thuộc đúng một khách. Ví dụ CUS000001 có ORD000001, ORD000007, ORD000015; cả ba lưu `customer_id = 'CUS000001'` và FK chặn đơn của khách không tồn tại.

**4. Khi schema cần sửa.**
Tôi dùng `ALTER TABLE` (thêm cột, đổi constraint) trong một migration script mới, đánh số và commit, để không mất dữ liệu. Chỉ tạo lại bảng khi môi trường dev còn trống.
