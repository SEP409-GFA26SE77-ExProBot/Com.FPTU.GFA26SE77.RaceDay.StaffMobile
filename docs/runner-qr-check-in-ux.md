# Bàn giao triển khai luồng quét vé runner trong StaffMobile

Hãy triển khai bốn cải tiến dưới đây trong ứng dụng Flutter StaffMobile. Người dùng là staff đứng tại quầy check-in hoặc phát kit. Một lượt phục vụ bắt đầu khi runner đưa vé QR và kết thúc khi staff sẵn sàng đón người kế tiếp. Sau khi sửa, **dùng `mobile_mcp` chạy app và chụp ảnh màn hình để người yêu cầu xem trực tiếp kết quả**.

Phạm vi là màn hình **Quét QR vé runner**. StaffMobile còn có màn hình staff tự quét mã của BTC để vào ca. Hai luồng dùng chung widget camera, vì vậy mọi hành vi mới dành riêng cho vé runner cần được kích hoạt từ luồng vé. Dùng controller, API và quy tắc phát kit hiện có.

## 1. Quét xong thấy ngay người cần đối chiếu

Hiện tại, khi đọc được QR, camera đóng và màn hình quầy hiển thị thông tin runner bên dưới phần nhập BIB/CCCD. Trên điện thoại nhỏ, staff có thể phải cuộn mới đọc được tên.

- Khi tra cứu QR thành công, tự cuộn đến thẻ của runner vừa quét. Có sẵn cơ chế `_reveal(_previewKey)` khi tra cứu thành viên nhóm để dùng lại.
- Đặt **BIB và họ tên** ở đầu thẻ, tiếp theo là cự ly, CCCD và các thao tác được phép. Giữ số 0 đầu BIB, chẳng hạn **00125**. Giữ thông báo hiện có khi thiếu CCCD hoặc khi đang offline.
- Đổi nhãn tiếng Anh **Verify check-in** thành **Xác nhận check-in**. Giữ nhãn **Xác nhận VĐV có mặt** cho loại vé đang dùng thao tác đó. Việc quét chỉ mở thông tin. Bấm **Huỷ** ở bước đối chiếu phải giữ nguyên trạng thái của runner.

## 2. Xử lý xong có thể quét người tiếp theo tại chỗ

- Đặt nút **Quét vé tiếp theo** ngay trên thẻ kết quả, kể cả kết quả chờ đồng bộ. Nếu staff quét lại một vé đã check-in và app dừng ở thẻ đối chiếu, đặt nút này ngay trên thẻ đó.
- Khi còn bước phát kit hợp lệ, để nút phát kit nổi bật và hiển thị trạng thái kit hiện tại. Staff có thể hoàn tất việc trao kit rồi mở camera bằng một lần chạm.
- Chỉ mở camera khi staff bấm. Nút quét tiếp phải hoạt động cả khi thẻ của vé đã check-in vẫn đang mở. Chặn bấm lặp trong lúc đang xử lý hoặc mở camera. Nếu staff quay ra trước khi đọc vé mới, họ vẫn xem được thông tin của lượt vừa rồi.

## 3. Có đường xử lý ngay khi không đọc được vé

- Nếu QR sai giải hoặc không hợp lệ, đưa thông báo vào tầm nhìn và đặt **Quét lại** ngay cạnh. Nút này mở lại camera cho đúng giải đang chọn. Giữ nguyên nguyên nhân lỗi do luồng tra cứu cung cấp.
- Trên màn hình camera, đổi **Quay về nhập BIB** thành **Nhập BIB / CCCD**. Khi staff chọn nút này, quay về quầy, đưa ô nhập vào tầm nhìn, đặt con trỏ và mở bàn phím. Staff có thể chuyển giữa BIB và CCCD như hiện tại.
- Phân biệt thao tác chọn nhập tay với thao tác quay lại thông thường. Chỉ chủ động mở bàn phím khi staff chọn nhập tay. Nút nhập tay cũng dùng được khi camera bị từ chối quyền.

## 4. Nhìn kết quả là biết cần làm gì

Áp dụng cùng cách diễn đạt ở thẻ đối chiếu và thẻ kết quả. Mỗi trạng thái dùng cả biểu tượng và chữ để staff đọc được ngay cả khi khó phân biệt màu.

| Tình huống | Hiển thị cho staff |
| --- | --- |
| Máy chủ xác nhận lượt mới | Dấu tích và **Check-in thành công**, kèm BIB và tên. |
| Vé đã check-in trên máy chủ | Biểu tượng thông tin, **Đã check-in trước đó** và giờ ghi nhận ban đầu nếu có. Hiện trạng thái nhận kit hoặc thao tác phát kit phù hợp. |
| Lượt đã lưu trên máy | Biểu tượng chờ đồng bộ và **Đã lưu trên máy · Chờ đồng bộ**. Khi quét trùng lượt đang chờ, cho biết lượt đó đã được lưu trước đó. Chỉ tính lượt đã xác nhận sau khi máy chủ xác nhận. |
| Vé sai giải hoặc QR không hợp lệ | Biểu tượng cảnh báo, lý do và nút **Quét lại**. |

## Kiểm tra và bàn giao ảnh

1. Bắt đầu ở `lib/features/check_in/presentation/screens/check_in_screen.dart` và `qr_scanner_screen.dart` cùng thư mục. Tham khảo các tình huống nghiệp vụ trong [check-in-validation.md](check-in-validation.md). Cập nhật widget test đang tìm nhãn tiếng Anh và bổ sung kiểm tra cho các tương tác mới. Chạy `flutter analyze` và `flutter test` trong repo StaffMobile.
2. Dùng **`mobile_mcp`** chọn thiết bị hoặc máy ảo, mở bản app vừa sửa theo chiều dọc và thao tác bằng tài khoản, giải và vé thử. Kiểm tra một lượt từ quét vé đến đối chiếu, xác nhận rồi quét người kế tiếp. Thử thêm vé đã check-in, QR sai giải, nhập tay và lượt chờ đồng bộ. Với offline, tải danh sách runner trước khi ngắt mạng.
3. **Chụp bằng `mobile_mcp`** và lưu ảnh PNG vào `docs/screenshots/runner-qr-check-in/`. Dùng dữ liệu giả cho tên, CCCD và QR. Các ảnh cần cho người xem thấy:

   | Ảnh | Nội dung cần nhìn thấy |
   | --- | --- |
   | `01-camera.png` | Khung quét vé và nút **Nhập BIB / CCCD**. |
   | `02-doi-chieu.png` | Màn hình ngay sau khi quét, trước khi staff tự cuộn. BIB và họ tên đã ở trong tầm nhìn. |
   | `03-thanh-cong.png` | Kết quả xác nhận cùng nút **Quét vé tiếp theo** và thao tác kit nếu còn. |
   | `04-da-check-in.png` | Quét lại cùng vé thấy giờ check-in ban đầu và trạng thái kit. |
   | `05-sai-giai.png` | Lý do vé bị từ chối và nút **Quét lại**. |
   | `06-nhap-tay.png` | Sau khi chọn nhập tay từ camera, ô nhập đã có con trỏ và bàn phím đang mở. |
   | `07-cho-dong-bo.png` | Lượt offline hiển thị **Chờ đồng bộ**. |

4. Trong câu trả lời bàn giao, **đính kèm hoặc liên kết trực tiếp từng ảnh** với chú thích ngắn bằng tiếng Việt, kèm thiết bị đã dùng và kết quả kiểm tra. Nếu thiếu `mobile_mcp`, thiết bị hoặc dữ liệu cho một tình huống, ghi rõ ảnh nào còn thiếu và nguyên nhân. Phân biệt rõ luồng đã quét bằng camera với luồng chỉ kiểm tra qua nhập tay.
