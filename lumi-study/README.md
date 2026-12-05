# LUMI Study

Ứng dụng iPhone native cho việc ôn Toán, Vật lý, Hóa học, THPT và HSA. SwiftUI + SQLite, hoạt động offline, không cần tài khoản. Dữ liệu thật khởi đầu trống. Chế độ **Minh họa** dùng kho riêng, luôn có nhãn và không ghi vào snapshot widget thật.

Bản dựng ngày **06/12/2026 (UTC+7)** đã [build và kiểm thử thành công trên GitHub Actions](https://github.com/hduc09/studywithducnh/actions/runs/47546570677): 43 core tests, 2 UI tests trên iPhone 16 simulator iOS 18.5. App và widget target iOS 15.5. IPA thật đã tạo và đối chiếu checksum; xem `VALIDATION.md` để phân biệt compile/simulator với những bước chưa kiểm chứng trên iPhone/TrollStore và MCP cá nhân.

## Thiết kế và tương thích

5 tab: Hôm nay, Kế hoạch, Tập trung, Tiến bộ, Học liệu. Nền tối `#0B1020`, bề mặt `#151D2D`, mint `#77E2C3`; giao diện sáng dùng nền `#F6F5F1`. Thẻ 24 pt, lề 20 pt, cỡ chữ hệ thống, timer monospaced, điều khiển tối thiểu 44 pt. Màu môn học tách với nhãn kỳ thi. Không có hiệu ứng chuyển động bắt buộc.

- App, Widget và UI tests: deployment **iOS 15.5**. `NavigationView`, SwiftUI, UIKit, SQLite3, WidgetKit, UserNotifications, AVFoundation, PDFKit, Security/Keychain và Network; không có thư viện bên ngoài.
- iOS 15.5: widget Home Screen/Today, deep link và thông báo màn hình khóa. Widget không có nút tương tác giả.
- iOS 17+: chỉ dùng `containerBackground` qua kiểm tra availability để widget hiển thị đúng; luồng chính vẫn là iOS 15.5.
- Bản này không thêm accessory Lock Screen widgets, Live Activities hay App Intents. Không dùng Swift Charts, SwiftData hoặc NavigationStack.
- App và extension có entitlement riêng. Chỉ dùng application identifier, App Group; app có thêm Keychain group riêng. Không dùng quyền ngoài sandbox, daemon, injection hoặc background audio vô hạn.

## Cấu trúc

- `Core/Sources/LumiCore`: thực thể, SQLite, migration, timer, planner, phân tích bằng chứng, hàng đợi thông báo và kiểm tra schema.
- `Core/Tests`: kiểm thử độc lập bằng XCTest, dùng clock có thể điều khiển.
- `App/DesignSystem`, `Today`, `Planner`, `Focus`, `Progress`, `Learning`, `Notifications`, `Integrations`, `Settings`: các luồng giao diện và adapter nền tảng.
- `Shared/WidgetSnapshot.swift`, `Widgets`: snapshot tối thiểu và 4 widget thiết kế riêng.
- `Configuration`: entitlement app/extension, không có bí mật.
- `scripts/generate-project.py`: tạo lại Xcode project, Info.plist, icon và 4 âm báo gốc; Python standard library, không cần XcodeGen/CocoaPods.

## Chức năng

Tạo/sửa/xóa việc, môn, chủ đề, kỳ thi, deadline, hoạt động, nguồn, trạng thái và lịch sử. Xóa việc không xóa giờ học. Lịch ngày/tuần, lịch cố định/lặp, khóa phiên, kéo việc vào ngày rồi chọn giờ. Gợi ý offline có bản xem trước, lý do, khoảng nghỉ, dự phòng, giới hạn ngày và danh sách phần chưa xếp; có Hoàn tác, không tự dồn toàn bộ việc sang hôm sau.

Timer 25/5, 50/10, tùy chỉnh hoặc đếm tiến. Chỉ một phiên mở. Lưu từng đoạn học/nghỉ/tạm dừng; `mach_continuous_time` cùng boot session là nguồn đo chính, bao gồm thời gian thiết bị ngủ. Khi cần dùng timestamp sau reboot hoặc có thay đổi đồng hồ đáng ngờ, phiên chờ đối chiếu. Đếm ngược được chặn tại giới hạn, học thêm thành đoạn riêng. Kết thúc idempotent, không tự hoàn thành task. Nhập tay có nhãn và phát hiện chồng lấn; sửa/loại trùng/xác nhận trước khi cộng tổng chính thức.

Thời gian phân chia theo ngày/múi giờ và môn, không nhân đôi khi gắn THPT + HSA. Báo cáo kế hoạch, hoạt động, đề thi cùng cấu trúc/điều kiện, câu mới/làm lại và mức hỗ trợ. Mức kiến thức dựa trên câu hỏi có định danh nguồn; không nâng mức nhờ giờ học/video. Bấm đánh giá để xem bằng chứng, số câu độc lập và dữ liệu còn thiếu. Quy tắc theo dõi của app được giải thích, không dự báo chắc điểm thi.

Sổ lỗi có đề/ảnh liên kết, nguồn/trang/câu, đáp án, lời giải, nguyên nhân, tự nhắc và lịch sử làm lại. Tạo việc chữa lỗi/flashcard. Thẻ công thức yêu cầu điều kiện; lịch ôn mặc định 1–3–7–14–30 ngày, chỉnh được và thay đổi theo kết quả. Nhập đề tổng hoặc từng câu, có phiên bản/thang điểm/điều kiện, không tự suy ra thống kê chủ đề từ tổng điểm.

Học liệu PDF/ảnh/ghi chú/âm thanh lưu cục bộ. PDF đọc ngoài main thread và lưu trang. Không có OCR tự động; công thức/đề được đối chiếu theo nguồn gốc.

Nhắc một lần/lặp, nhắc trước, hết timer, đến hạn ôn, nhắc tổng kết do người dùng đặt, hoãn 5/10/15 phút, giờ yên lặng, riêng tư màn hình khóa, kiểm tra quyền và thông báo thử. ID ổn định, dựng lại hàng đợi khi sửa lịch. Dùng giới hạn nội bộ tối đa 60 sự kiện gần nhất, để chỗ cho snooze/test. Không dùng BGTaskScheduler để báo thức. iOS có quyền quyết định thông báo theo im lặng/Focus; không có Critical Alerts và không hứa chuông reo như Clock.

4 âm WAV là tổng hợp gốc từ mã nguồn, không lấy bản nhạc bên thứ ba. Nhập âm thanh từ Files, chọn điểm đầu và độ dài tối đa 29 giây, chuyển WAV PCM mono 22.05 kHz bằng AVFoundation ngoài main thread. Có nghe thử và chuông mặc định khi file không phù hợp. Nhạc nền trong app độc lập với chuông hệ thống và dừng khi app không ở foreground.

## HSA và nguồn

Bản tham chiếu được kiểm tra ngày **05/12/2026** là [dạng thức HSA áp dụng từ 2026 của ĐHQGHN](https://www.hsa.edu.vn/huong-dan/dang-thuc-bai-thi), QĐ 01/QĐ-ĐTSKT. App lưu năm, mã phiên bản, nguồn và thời điểm kiểm tra. Khi năm thi khác 2026, không tự xác nhận bản cũ; cho nhập cấu trúc đã đối chiếu nguồn. Ngày thi do người dùng nhập, có nhãn chính thức/dự kiến. HSA bao gồm năng lực ngoài Toán–Lý–Hóa; cần kế hoạch Văn–Ngôn ngữ và nhánh tự chọn.

## Anh Quang

Vào **Hồ sơ & Cài đặt → Kết nối → Anh Quang**. Nhập URL MCP cá nhân và Bearer token nếu server yêu cầu; không nhúng URL cá nhân vào source. Keychain lưu hai giá trị này, không mặc định dùng đăng nhập ChatGPT.

Adapter hỗ trợ phát hiện modern MCP 2026-07-28 (`server/discover`, metadata từng request), Streamable HTTP có initialize của các bản 2025, và HTTP+SSE 2024 với endpoint do server cung cấp. Không đoán REST endpoint. Sau lifecycle lấy `tools/list`, phân trang, đọc và kiểm tra schema rồi mới gọi các công cụ đọc học tập được hỗ trợ. Có timeout, hủy, retry tối đa một lần cho lỗi mạng khi đọc, cache đã lọc bí mật và trạng thái hết quyền. Không thực thi dữ liệu server thành mã. Chuyển hướng HTTP không được chuyển bí mật sang origin khác.

Số tổng chỉ lấy từ `study_stats`. Dữ liệu nguồn ngoài không tự nhập thành phiên giờ học trong app. Có lưu bản đọc vào Học liệu, thêm vào kế hoạch rồi học/lưu lỗi. Cache che URL/token, widget và bản xuất không lấy cấu hình Keychain. Chưa có endpoint cá nhân trong dự án nên kiểm tra server thật phải thực hiện sau khi bạn nhập trong app.

Tham chiếu giao thức: [MCP versioning](https://modelcontextprotocol.io/specification/2026-07-28/basic/versioning), [Streamable HTTP](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/streamable-http). Âm thông báo theo [Apple UNNotificationSound](https://developer.apple.com/documentation/usernotifications/unnotificationsound).

## Build trên Mac hoặc GitHub Actions

```bash
cd lumi-study
python3 scripts/generate-project.py
swift test --package-path Core
bash scripts/build-ipa.sh
bash scripts/test-simulator.sh
```

Trong workspace Windows hiện tại, thư mục project có tên `LUMIStudy`; trên GitHub và trong ZIP source là `lumi-study`. Mở `LUMIStudy.xcodeproj` sau khi chạy generator. Project có target `LUMIStudy`, `LUMIWidgets`, `LUMIStudyUITests`, scheme shared `LUMIStudy`. IPA đầu ra `dist/LUMIStudy-TrollStore.ipa`. Script build kiểm tra app và extension thực sự là iPhone arm64, minimum OS và Mach-O deployment 15.5, widget nhúng, 4 âm <30 giây và entitlement tối thiểu.

GitHub workflow nằm ở gốc repo `.github/workflows/build-lumi-study.yml`; project nằm trong `lumi-study/` trên nhánh riêng. Workflow chạy core tests → build IPA → UI tests simulator → ảnh chụp thật chế độ Minh họa → tải artifacts. Nhánh main không bị sửa.

## Cài TrollStore và widget

IPA được ký ad-hoc với entitlement riêng app/extension; TrollStore sẽ thực hiện cơ chế ký/cài của chính nó. Không phải bản phân phối App Store/TestFlight. Xem [TrollStore chính thức](https://github.com/opa334/TrollStore) về bảo toàn entitlement.

1. Tải IPA về Files trên iPhone đã có TrollStore.
2. Chia sẻ IPA → TrollStore → Install; cập nhật bản cùng bundle ID để giữ dữ liệu (nên sao lưu trước).
3. Mở LUMI, thiết lập hoặc bỏ qua onboarding. Thử tạo việc và mở lại app để kiểm tra lưu dữ liệu.
4. Nhấn giữ màn hình chính → dấu + → LUMI Study. Chọn một trong 4 widget. Chạm để kiểm tra điều hướng.
5. Mở Cài đặt trong app → Kiểm tra widget & TrollStore để kiểm tra App Group.

Không giả định jailbreak. Việc extension được hệ thống đăng ký và App Group hoạt động trên IPA TrollStore phải kiểm tra trên iPhone thật; nếu widget chưa thấy, kiểm tra đăng ký app trong TrollStore và mở lại app. App không tự sửa thiết lập hệ thống hoặc xin entitlement ngoài sandbox để đoán cách khắc phục.

## Sao lưu, quyền riêng tư và migration

SQLite WAL, giao dịch nguyên tử, migration `user_version` 1→2, từ chối database mới hơn. Sao lưu JSON v2 có tệp nhúng và kiểm tra đường dẫn/dung lượng, khôi phục có điểm Hoàn tác, không ghi đè tài liệu trùng tên. Bản sao lưu giữ số giây học và timestamp nhưng loại định danh boot/mốc đồng hồ thiết bị; phiên mở được nhập lại sẽ đi qua bước đối chiếu. CSV có số giây đã ghi/số giây chính thức và nhãn nguồn/trạng thái, chống formula injection khi mở trong Excel. Không giả định iCloud hoạt động trên mọi cấu hình TrollStore.

`PrivacyInfo.xcprivacy` khai báo việc đo timer và đọc/ghi UserDefaults riêng của app. Không có theo dõi hay analytics. Nguồn đồng hồ liên tục theo [Apple mach_continuous_time](https://developer.apple.com/documentation/kernel/1646199-mach_continuous_time).

## Nghiệm thu và giới hạn kiểm chứng

Kết quả build/test thực tế sẽ được ghi trong `VALIDATION.md`. Các kiểm tra tự động bao gồm timer, pause/rest, countdown cap, học thêm, idempotence, restore timer, đổi giờ/reboot, qua nửa đêm, múi giờ, THPT+HSA, overlap nhập tay, planner, bằng chứng độc lập, phiên bản đề, lịch ôn, notification IDs/privacy, SQLite/migration, schema MCP, redaction và CSV.

UI tests có luồng tạo việc → timer → tạm dừng/tiếp tục → kết thúc → mở lại; không tự hoàn thành task. Ảnh simulator là ảnh từ bản chạy với nhãn Minh họa, không phải mockup. Compile, simulator, iOS 15.5 thật, TrollStore/widget thật và MCP server cá nhân được ghi tách riêng. Không tuyên bố đã cài trên thiết bị chỉ dựa trên CI.
