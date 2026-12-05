import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

enum SoundFiles {
    static var directory: URL { FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Sounds", isDirectory: true) }
    static func installBuiltIns() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for name in ["soft", "piano", "knock", "clear"] {
            if let source = Bundle.main.url(forResource: name, withExtension: "wav"), !FileManager.default.fileExists(atPath: directory.appendingPathComponent(name + ".wav").path) { try FileManager.default.copyItem(at: source, to: directory.appendingPathComponent(name + ".wav")) }
        }
    }
    static func list() -> [String] { ["default", "silent"] + ((try? FileManager.default.contentsOfDirectory(atPath: directory.path).filter { $0.hasSuffix(".wav") || $0.hasSuffix(".caf") || $0.hasSuffix(".aiff") }.sorted()) ?? []) }
    static func title(_ name: String) -> String {
        ["soft.wav": "Chuông mềm", "piano.wav": "Piano ngắn", "knock.wav": "Tiếng gõ", "clear.wav": "Chuông rõ", "default": "Mặc định hệ thống", "silent": "Không âm thanh"][name] ?? name
    }
    static func importClip(url: URL, start: Double, duration: Double) async throws -> String {
        let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try await Task.detached(priority: .userInitiated) {
            let source = try AVAudioFile(forReading: url)
            let rate = source.processingFormat.sampleRate
            let offset = AVAudioFramePosition(max(0, start) * rate)
            guard offset < source.length, duration > 0 else { throw StorageError.database("Đoạn âm thanh không hợp lệ") }
            source.framePosition = offset
            let frames = AVAudioFrameCount(min(Double(source.length - offset), min(29, duration) * rate))
            guard Double(frames) * Double(source.processingFormat.channelCount) * 4 <= 64 * 1024 * 1024 else { throw StorageError.database("File âm thanh cần quá nhiều bộ nhớ; chọn file gọn hơn hoặc chuông mặc định") }
            guard frames > 0, let input = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: frames), let targetFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 22050, channels: 1, interleaved: true), let converter = AVAudioConverter(from: source.processingFormat, to: targetFormat), let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: AVAudioFrameCount(ceil(min(29, duration) * 22050) + 256)) else { throw StorageError.database("Không chuyển đổi được định dạng âm thanh") }
            try source.read(into: input, frameCount: frames)
            var served = false, conversionError: NSError?
            let status = converter.convert(to: output, error: &conversionError) { _, status in
                if served { status.pointee = .endOfStream; return nil }; served = true; status.pointee = .haveData; return input
            }
            guard status != .error, conversionError == nil, output.frameLength > 0 else { throw StorageError.database("File âm thanh bị lỗi; chọn chuông mặc định hoặc thử file khác") }
            // Cap the converted output as well as the requested time range.
            output.frameLength = min(output.frameLength, AVAudioFrameCount(29 * 22050))
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let name = "custom-\(UUID().uuidString.prefix(8)).wav"
            let file = try AVAudioFile(forWriting: directory.appendingPathComponent(name), settings: targetFormat.settings)
            try file.write(from: output); return name
        }.value
    }
}
@MainActor final class SoundPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var playing = false
    private var player: AVAudioPlayer?
    func play(_ url: URL, loop: Bool = false) {
        stop()
        do { try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers]); try AVAudioSession.sharedInstance().setActive(true); player = try AVAudioPlayer(contentsOf: url); player?.delegate = self; player?.numberOfLoops = loop ? -1 : 0; playing = player?.play() == true }
        catch { AppStore.current?.error = "Không nghe được file này. Thử chuông mặc định hoặc file âm thanh khác." }
    }
    func stop() { player?.stop(); player = nil; playing = false }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { Task { @MainActor in self.playing = false } }
}
struct BackgroundMusicView: View {
    @EnvironmentObject var store: AppStore; @Environment(\.scenePhase) var phase
    @StateObject private var player = SoundPlayer(); @State private var selected: UUID?
    var body: some View {
        let audio = store.data.resources.filter { $0.kind == .audio && $0.localFile != nil }
        if !audio.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Nhạc nền tùy chọn").font(.headline)
                Picker("Âm thanh", selection: $selected) { Text("Chọn file đã nhập").tag(Optional<UUID>.none); ForEach(audio) { Text($0.title).tag(Optional($0.id)) } }
                QuietButton(title: player.playing ? "Dừng nhạc" : "Nghe khi học", icon: player.playing ? "stop" : "play") { if player.playing { player.stop() } else if let item = audio.first(where: { $0.id == selected }), let file = item.localFile { player.play(store.directory.appendingPathComponent(file), loop: true) } }
                Text("Chỉ phát khi app đang mở. Nhạc nền và chuông thông báo là hai lựa chọn riêng.").font(.caption).foregroundColor(Lumi.secondary)
            }.lumiCard().onChange(of: phase) { if $0 != .active { player.stop() } }
        }
    }
}
struct SoundPickerView: View {
    @EnvironmentObject var store: AppStore; @Environment(\.dismiss) var dismiss
    @Binding var selection: String
    @StateObject private var player = SoundPlayer()
    @State private var sounds = SoundFiles.list(); @State private var importing = false
    @State private var sourceURL: URL?; @State private var start = 0.0; @State private var duration = 5.0; @State private var busy = false
    var body: some View { Form {
        Section("Chuông thông báo") { ForEach(sounds, id: \.self) { sound in HStack { Button { selection = sound } label: { HStack { Text(SoundFiles.title(sound)); if selection == sound { Image(systemName: "checkmark") } } }; Spacer(); if sound != "default" && sound != "silent" { Button { player.play(SoundFiles.directory.appendingPathComponent(sound)) } label: { Image(systemName: "play.circle").frame(width: 44, height: 44) }.buttonStyle(.borderless).accessibilityLabel("Nghe thử " + SoundFiles.title(sound)) } } } }
        Section("Nhập từ Files") {
            Button("Chọn file âm thanh") { importing = true }
            if let sourceURL = sourceURL { Text(sourceURL.lastPathComponent).font(.caption); TextField("Bắt đầu ở giây", value: $start, format: .number).keyboardType(.decimalPad); Stepper("Độ dài \(Int(duration)) giây", value: $duration, in: 1...29); Button("Chuyển đổi và dùng đoạn này") { busy = true; Task { do { let name = try await SoundFiles.importClip(url: sourceURL, start: start, duration: duration); sounds = SoundFiles.list(); selection = name; self.sourceURL = nil } catch { store.error = "Không chuyển đổi được âm thanh. Chọn chuông mặc định hoặc thử file khác." }; busy = false } }.disabled(busy) }
            if busy { SwiftUI.ProgressView("Đang chuyển đổi…") }
            Text("WAV PCM · tối đa 29 giây. Âm nghe thử không thay đổi âm lượng thông báo của iOS.").font(.caption).foregroundColor(.secondary)
        }
    }.navigationTitle("Chọn chuông").navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in if case .success(let url) = result { sourceURL = url } else { store.error = "Không mở được file âm thanh." } }
        .onDisappear { player.stop() }
    }
}
