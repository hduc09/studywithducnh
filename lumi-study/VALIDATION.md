# Nhật ký nghiệm thu

## Trạng thái hiện tại

- Source và project tái tạo: đã triển khai.
- Compile iPhone arm64 iOS 15.5: đang chờ chạy GitHub Actions.
- Core regression tests: đã viết, đang chờ thực thi trên macOS.
- Simulator UI tests / ảnh chụp: đang chờ thực thi.
- Cài trên iPhone iOS 15.5 + TrollStore: chưa có quyền truy cập thiết bị để kiểm tra.
- Widget registration / App Group / deep link trên IPA TrollStore thật: chưa kiểm chứng.
- Thông báo khóa máy, im lặng/Focus, chuông nhập và âm lượng hệ thống trên máy thật: chưa kiểm chứng.
- MCP endpoint Anh Quang cá nhân: chưa được nhập; chưa kiểm tra server thật.
- VoiceOver, Reduce Motion và mọi cỡ font trên thiết bị thật: có cấu hình hỗ trợ, chưa nghiệm thu thủ công trên thiết bị.

## Các bước kiểm tra thiết bị

1. Cài IPA bằng TrollStore, mở app, tạo việc; đóng và mở lại.
2. Tạo task Toán gắn THPT+HSA; xếp lịch có một khoảng bận và một phiên khóa.
3. Chạy 30 phút thực có 10 phút nghỉ: chỉ 20 phút học. Chạy countdown 30 phút có pause 10 phút: kết thúc sau 40 phút thực, ghi 30 phút học.
4. Khóa/mở máy, chuyển tab, tắt/mở lại app; kiểm tra không reset. Hết giờ không tự hoàn thành việc. Kết thúc từ notification rồi mở lại không tạo bản ghi thứ hai.
5. Thêm phiên nhập tay chồng lấn; kiểm tra chờ đối chiếu, sửa/loại trùng. Thử qua nửa đêm và thay múi giờ, tổng thời gian không nhân đôi.
6. Không có bài làm phải hiện Chưa đủ dữ liệu. Làm lại cùng một mã câu không tăng số câu độc lập.
7. Sắp lại hôm nay với 45 phút, xem phần chưa xếp và Hoàn tác; sửa/xóa lịch rồi kiểm tra thông báo tương ứng.
8. Bật nhắc → cấp quyền tại thời điểm này; nghe 4 chuông, nhập file có đoạn 29 giây; thử hoãn 5/10/15 và giờ yên lặng.
9. Thêm 4 widget, kiểm tra container và đích mở task/timer/báo cáo; dữ liệu cũ phải có nhãn. Không có nút tương tác giả.
10. Nhập endpoint riêng Anh Quang, xem schema, đọc state/study_stats/videos, lưu nguồn thành học liệu → kế hoạch → phiên → lỗi → ôn. Tắt mạng và kiểm tra core vẫn hoạt động.
11. Sao lưu có PDF/ảnh, khôi phục và Hoàn tác; kiểm tra tệp xuất không có URL/token MCP. Kiểm tra file CSV.
12. Thử sáng/tối, cỡ chữ lớn nhất, VoiceOver, Reduce Motion và chuỗi tiếng Việt dài.
