# Kiểm tra tích hợp StaffMobile ↔ RunnerMobile

## Chuẩn bị

- Backend đang chạy; hai app trỏ cùng API.
- Một volunteer đã LinkUser và Active tại giải A, thêm giải B nếu muốn kiểm tra chọn nhiều giải.
- Một runner confirmed có BIB/QR tại A; một vé ở B; một hồ sơ chưa confirmed.
- Mỗi lần check-in thành công thay đổi dữ liệu thật, nên dùng dữ liệu thử.

## Các bước trên thiết bị

1. Đăng nhập Race-staff → hiện **Giải được phân công**, chưa tải danh sách runner. Nhấn **Vào check-in** tại giải A; kiểm tra đúng quầy/trạm và danh sách chỉ chứa runner confirmed. Mở menu RaceDay → **Chọn giải khác** để chọn giải B. Chỉ có một giải vẫn cần chọn; không có phân công thì hiện hướng dẫn liên hệ BTC.
2. Mở vé runner trên RunnerMobile → quét từ StaffMobile → thẻ đối chiếu tự vào tầm nhìn với BIB, tên, cự ly và CCCD. Nhấn Huỷ → không đổi trạng thái. Quét lại và nhấn “Xác nhận check-in” → hiện thành công và nút “Quét vé tiếp theo”.
3. Làm mới trang scan-qr UserWeb hoặc chi tiết vé RunnerMobile → cùng checkedInAtUtc.
4. Quét lại cùng vé → đã check-in trước đó; thời điểm không đổi. Kiểm tra trạng thái kit và nút “Quét vé tiếp theo”. Mở camera rồi quay lại → vẫn thấy vé vừa đối chiếu.
5. Quét vé B trong context A → báo sai giải ngay trong tầm nhìn, có nút “Quét lại” và không gửi check-in sai event.
6. Nhập BIB có số 0 đầu → giữ nguyên BIB. Nhập BIB không tồn tại/chưa confirmed → báo lỗi backend.
7. Từ chối camera → có hướng dẫn và nút “Nhập BIB / CCCD”. Nhấn nút → ô tra cứu có con trỏ và bàn phím mở. Thao tác quay lại thông thường không mở bàn phím. Bật quyền trong cài đặt rồi thử lại.
8. Mở camera → chuyển app nền → mở lại → camera hoạt động; thoát màn hình → camera dừng.
9. Tải roster khi online, ngắt mạng rồi quét một runner khác → hiện thông tin đã tải, CCCD cần kết nối mạng; chưa có queue item. Nhấn “Xác nhận check-in” → chờ đồng bộ; chưa tăng số đã xác nhận.
10. Quét lại offline → một queue item. Đóng/mở lại app bằng cùng tài khoản → queue còn.
11. Đăng xuất khi còn queue → có thông báo. Đăng nhập tài khoản khác → không thấy queue của tài khoản trước.
12. Khôi phục mạng → chờ tối đa 30 giây khi foreground hoặc nhấn đồng bộ → chỉ xác nhận sau HTTP thành công.
13. BTC thu hồi phân công trong lúc offline → đồng bộ báo lỗi, giữ queue và không hiện thành công giả.
14. Phiên hết hạn/HTTP 401 → về đăng nhập, queue được giữ cho đúng tài khoản.

## Phạm vi tự động

- Contract URL, Bearer header và body tương ứng UserWeb/backend.
- Đăng nhập Volunteer, token hết hạn, dẫn xuất username từ JWT backend.
- JSON QR nguyên bản, numeric BIB, sai event, dữ liệu hỏng, QR thanh toán.
- Server alreadyCheckedIn và timestamp đầu tiên.
- Preview chỉ đọc, hiển thị CCCD khi online và không lưu CCCD; huỷ không check-in, verify mới ghi nhận.
- Queue offline bền vững, chống trùng, cách ly tài khoản, thiếu cache/runner.
- HTTP business/auth/server errors không fallback offline.
- Đồng bộ giữ nguyên QR, lỗi không bị xóa, phân công bị thu hồi.
- Chống submit đồng thời, dispose khi request chưa hoàn tất.
- Widget đăng nhập và nhập BIB/check-in trên màn hình hẹp.

Camera thật và iOS cần được xác minh trên thiết bị; unit/widget test không thay thế bước này.
