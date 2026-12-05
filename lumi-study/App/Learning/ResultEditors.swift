import SwiftUI

struct PracticeEditor: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    @State private var subject: Subject = .math; @State private var exam: Exam = .thpt
    @State private var source = ""; @State private var format = ""; @State private var score = ""; @State private var maximum = "10"
    @State private var minutes = 90; @State private var date = Date(); @State private var full = true
    @State private var section = "Toàn bài"; @State private var conditions = "Tự làm, có bấm giờ"; @State private var blanks = ""
    @State private var types = ["Trắc nghiệm"]
    var body: some View {
        NavigationView { Form {
            Section("Nguồn và dạng đề") {
                Picker("Môn", selection: $subject) { ForEach(Subject.allCases) { Text($0.name).tag($0) } }
                Picker("Kỳ thi", selection: $exam) { ForEach(Exam.allCases) { Text($0.rawValue).tag($0) } }
                TextField("Nguồn / tên đề", text: $source)
                TextField("Mã cấu trúc / phiên bản để so sánh", text: $format)
                if exam == .hsa { Button("Dùng dạng thức HSA 2026 đã kiểm tra nguồn") { format = ExamFormatVersion.hsa2026.id; maximum = "150"; minutes = 195 }; Text("Chỉ chọn khi đề này thực sự theo bản 2026. Không mặc định áp dụng cho năm khác.").font(.caption).foregroundColor(.secondary) }
                Toggle("Thi thử đầy đủ", isOn: $full); TextField("Phần thi", text: $section); TextField("Điều kiện làm bài", text: $conditions)
            }
            Section("Kết quả") { TextField("Điểm", text: $score).keyboardType(.decimalPad); TextField("Thang điểm", text: $maximum).keyboardType(.decimalPad); Stepper("Thời gian \(minutes) phút", value: $minutes, in: 1...300); TextField("Số câu bỏ trống (nếu biết)", text: $blanks).keyboardType(.numberPad); DatePicker("Ngày làm", selection: $date, in: ...Date()) }
            Section("Loại câu có trong đề") { ForEach(["Trắc nghiệm", "Đúng/sai", "Trả lời ngắn"], id: \.self) { type in Toggle(type, isOn: Binding(get: { types.contains(type) }, set: { on in if on { types.append(type) } else { types.removeAll { $0 == type } } })) } }
            Section { Text("Điểm tổng không được dùng để suy ra lỗi theo chủ đề. Ghi từng câu trong Tiến bộ nếu bạn muốn có bằng chứng kiến thức.").font(.caption).foregroundColor(.secondary) }
        }.navigationTitle("Kết quả thi thử").navigationBarTitleDisplayMode(.inline).toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Lưu") {
                guard let value = Double(score.replacingOccurrences(of: ",", with: ".")), let maxScore = Double(maximum.replacingOccurrences(of: ",", with: ".")), maxScore > 0, value >= 0, value <= maxScore else { store.error = "Kiểm tra điểm và thang điểm."; return }
                var p = PracticeAttempt(subject: subject, exam: exam, source: source, formatID: format, score: value, maxScore: maxScore, minutes: minutes)
                p.date = date; p.fullExam = full; p.section = section; p.conditions = conditions; p.unanswered = Int(blanks); p.questionTypes = types
                store.change { $0.practices.append(p) }; dismiss()
            }.disabled(source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || format.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || types.isEmpty) }
        } }.navigationViewStyle(.stack)
    }
}
struct QuestionEditor: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    @State private var subject: Subject = .math; @State private var topic = ""; @State private var key = ""
    @State private var correct = false; @State private var assistance: Assistance = .none; @State private var retry = false
    @State private var date = Date(); @State private var blank = false; @State private var type = "Trắc nghiệm"; @State private var practiceID: UUID?
    var body: some View {
        NavigationView { Form {
            Section("Định danh câu hỏi") {
                TextField("Nguồn · trang · số câu (giữ nguyên khi làm lại)", text: $key)
                Text("Cùng nguồn và câu dùng cùng mã. Lặp một câu nhiều lần không được tính là nhiều bằng chứng độc lập.").font(.caption).foregroundColor(.secondary)
                Picker("Môn", selection: $subject) { ForEach(Subject.allCases) { Text($0.name).tag($0) } }; TextField("Chủ đề", text: $topic)
                Picker("Đề đã lưu (tùy chọn)", selection: $practiceID) { Text("Không liên kết").tag(Optional<UUID>.none); ForEach(store.data.practices) { Text($0.source).tag(Optional($0.id)) } }
                Picker("Loại câu", selection: $type) { ForEach(["Trắc nghiệm", "Đúng/sai", "Trả lời ngắn"], id: \.self) { Text($0).tag($0) } }
            }
            Section("Kết quả đối chiếu") { Toggle("Làm đúng", isOn: $correct); Toggle("Bỏ trống", isOn: $blank); Picker("Mức hỗ trợ", selection: $assistance) { ForEach(Assistance.allCases, id: \.self) { Text($0.rawValue).tag($0) } }; Toggle("Đây là lần làm lại", isOn: $retry); DatePicker("Thời điểm", selection: $date, in: ...Date()) }
        }.navigationTitle("Ghi câu làm").navigationBarTitleDisplayMode(.inline).toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Lưu") {
                let normalized = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                var q = QuestionAttempt(questionKey: normalized, subject: subject, topic: topic.trimmingCharacters(in: .whitespacesAndNewlines), correct: correct && !blank)
                q.assistance = assistance; q.isRetry = retry || store.data.questions.contains { $0.questionKey == normalized && $0.subject == subject }; q.date = date; q.leftBlank = blank; q.kind = type; q.practiceID = practiceID
                store.change { $0.questions.append(q) }; dismiss()
            }.disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
        } }.navigationViewStyle(.stack)
    }
}
