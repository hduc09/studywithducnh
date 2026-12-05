# Nhật ký nghiệm thu

## Bản dựng đã xác minh ngày 06/12/2026 (UTC+7)

- Source code commit: `4773998e37ce98790dc04b8b066d962a284e2d42`.
- [GitHub Actions: thành công](https://github.com/hduc09/studywithducnh/actions/runs/47546570677).
- Môi trường: macOS runner, Xcode 16.4, SDK iOS 18.5; deployment app và widget là iOS 15.5.
- IPA: `LUMIStudy-TrollStore.ipa`, 1.812.267 byte; SHA-256 `922716682d097a4909b016fd20f9bcee3c751744d675201b87b285a66669e937`.
- Đã đối chiếu checksum artifact và IPA sau khi tải về Windows. Có app, widget nhúng, privacy manifest, 4 âm WAV dưới 30 giây; Mach-O arm64 và minimum iOS 15.5 của cả hai target đều đạt.
- App và widget đã ký ad-hoc với entitlement tối thiểu riêng; App Group trùng nhau, app có Keychain group riêng; không có quyền bỏ sandbox hay platform-application.

## Kết quả đã thực hiện

- Source và project tái tạo: đã triển khai.
- Compile iPhone arm64, deployment iOS 15.5: **đạt** cho app và widget, đã tạo IPA thật.
- Core regression tests: **43/43 đạt**, 0 lỗi. Các ca 30 phút/10 phút dùng clock giả lập có thể điều khiển, không phải phép đo 30 phút trên iPhone thật.
- Simulator UI tests: **2/2 đạt**, iPhone 16, iOS 18.5. Luồng tạo việc → bắt đầu timer → pause/resume → kết thúc → mở lại dữ liệu và trạng thái chưa tự hoàn thành việc đã đạt. Ca không có bài làm thì không hiện thành thạo cũng đạt.
- Ảnh từ bản chạy: **7 ảnh thật**, gồm 5 tab tối, Hôm nay sáng và Hôm nay ở cỡ chữ accessibility lớn nhất. Dữ liệu có nhãn Minh họa và ở kho riêng. Đã xem ảnh và chỉnh tương phản nhãn trong giao diện sáng. Nội dung lớn được xuống dòng/cuộn; chưa xem thủ công mọi biểu mẫu ở mọi cỡ chữ.
- Clock nền tảng dùng `mach_continuous_time`, gồm thời gian thiết bị ngủ; boot identity/mốc clock thô không nằm trong bản sao lưu portable. Kiểm tra ngủ/khóa máy thực tế vẫn nằm trong nghiệm thu thiết bị bên dưới.

## Chưa kiểm chứng trên thiết bị thật / nguồn cá nhân

- Cài trên iPhone iOS 15.5 + TrollStore: chưa có quyền truy cập thiết bị để kiểm tra.
- Widget registration / App Group / deep link trên IPA TrollStore thật: chưa kiểm chứng.
- Thông báo khóa máy, im lặng/Focus, chuông nhập và âm lượng hệ thống trên máy thật: chưa kiểm chứng.
- MCP endpoint Anh Quang cá nhân: chưa được nhập; chưa kiểm tra server thật.
- VoiceOver, Reduce Motion và mọi cỡ font trên thiết bị thật: có cấu hình hỗ trợ, chưa nghiệm thu thủ công trên thiết bị.

Giới hạn phạm vi kiểm thử: chưa tự động hóa đầy đủ thao tác import PDF/ảnh/âm thanh bằng Files, nghe chuông qua phần cứng, sao lưu/khôi phục toàn bộ qua file picker, đăng ký widget từ SpringBoard hoặc các transport MCP với endpoint cá nhân. Các phần này có code thật và đã compile; không coi compile là chứng nhận hoạt động trên TrollStore.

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
