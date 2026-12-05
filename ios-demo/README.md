# Study Note — app iPhone mẫu

App SwiftUI cho iPhone chạy iOS 16 trở lên: thêm ghi chú, tìm kiếm, đánh dấu hoàn thành, vuốt sang trái để xóa. Ghi chú lưu trên máy bằng UserDefaults và vẫn còn khi mở lại app.

## Trạng thái

Đã build thành công bằng Xcode 16.4 trên runner macOS của GitHub Actions ngày 05/12/2026. File kết quả: `dist/StudyNote-unsigned.ipa` (69.136 byte), dành cho iPhone arm64, iOS 16 trở lên. Đã kiểm tra cấu trúc IPA và đối chiếu SHA-256 sau khi tải về. Chưa chạy thử trên iPhone hoặc simulator.

- [Build thành công và tải artifact](https://github.com/hduc09/studywithducnh/actions/runs/47538372376)
- [Mã nguồn trên nhánh riêng](https://github.com/hduc09/studywithducnh/tree/codex/studynote-ipa-demo-20261205/ios-demo)
- SHA-256 của IPA: `13ff29def58762173f3a6d2d53dcb793d149fbc39169b8c35c62ecc888cbbbaa`.

Trong repo `studywithducnh`, project nằm trong `ios-demo/`; workflow ở `.github/workflows/build-studynote-demo.yml` tại gốc repo và tự chạy khi push lên nhánh demo. Nhánh `main` không bị sửa. Các hướng dẫn bên dưới áp dụng khi dùng bộ source ZIP độc lập.

## Build bằng Windows, không cần sở hữu Mac

GitHub Actions chạy Xcode trên máy Mac do GitHub cung cấp:

1. Tạo repository trên GitHub. Upload toàn bộ mã nguồn, gồm thư mục `.github/workflows`, `StudyNote`, `StudyNote.xcodeproj` và `scripts`.
2. Đảm bảo file workflow nằm tại `.github/workflows/build-ios.yml` ngay ở gốc repository; không bọc toàn bộ project trong một thư mục con.
3. Vào **Actions → Build iOS IPA → Run workflow**. Nếu GitHub yêu cầu bật Actions cho repository, bật trước khi chạy. Push lên nhánh `main` hoặc `master` cũng tự chạy build.
4. Khi job xanh, vào phần **Artifacts**, tải **StudyNote-unsigned-IPA** và giải nén để lấy `StudyNote-unsigned.ipa`.

Workflow dùng runner `macos-15`, build mã máy arm64 cho iPhone thật, đóng gói `Payload/StudyNote.app`, rồi kiểm tra cấu trúc IPA và kiến trúc executable. Workflow không cần chứng chỉ Apple để tạo bản unsigned này.

**IPA unsigned cần được ký phù hợp trước khi cài lên iPhone.** Build thành công chưa có nghĩa là có thể chạm vào file và cài trực tiếp. Dự án này chưa cấu hình ký, provisioning, TestFlight hoặc App Store.

Runner GitHub tiêu chuẩn miễn phí cho repository public theo tài liệu hiện tại; repository private áp dụng quota và chính sách thanh toán của tài khoản. Chọn repository theo nhu cầu bảo mật và kiểm tra quota trước khi chạy.

## Build trên Mac có Xcode

```bash
bash scripts/build-ipa.sh
```

Kết quả: `dist/StudyNote-unsigned.ipa`. Có thể mở `StudyNote.xcodeproj` bằng Xcode để chạy simulator. Muốn cài trực tiếp qua Xcode, chọn Team và đổi bundle identifier thành giá trị riêng trong Signing & Capabilities.

## Nguồn tham khảo

- [GitHub-hosted runners](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)
- [Apple: What is app signing?](https://help.apple.com/xcode/mac/current/en.lproj/dev3a05256b8.html)

## Kiểm tra sau khi cài bản đã ký

Thêm một ghi chú, đóng rồi mở lại app để kiểm tra lưu dữ liệu. Thử tìm theo tiêu đề và nội dung, đánh dấu hoàn thành rồi tìm kiếm và vuốt xóa một ghi chú để kiểm tra đúng mục bị xóa. Chưa thực hiện các bước kiểm tra thiết bị này trong phiên Windows.
