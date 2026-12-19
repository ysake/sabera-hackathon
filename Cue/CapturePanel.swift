import SwiftUI
import SaberaAppSDK

struct CapturePanel: View {
    let client: GlassClient
    @Binding var capturing: Bool
    let stable: Bool
    let preview: UIImage?
    @State private var file: URL?
    @State private var image: UIImage?
    @State private var status = ""
    @State private var job: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 8) {
            Button {
                guard !capturing else { return }
                capturing = true
                job = Task { await capture() }
            } label: {
                Label(capturing ? "取得中・スキャン停止中" : "グラスの画面を取得", systemImage: "camera")
            }.disabled(capturing || !stable)
            Text(status.isEmpty ? "A 固定案内で商品を読み、点灯中に取得してください" : status)
                .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            if let preview, stable && !capturing {
                ShareLink(item: Image(uiImage: preview),
                          preview: SharePreview("SABAKERU 送信元画像", image: Image(uiImage: preview))) {
                    Text("送信元画像を共有（実機取得とは別）").font(.footnote)
                }
            }
            if let image, let file {
                Image(uiImage: image).resizable().scaledToFit().frame(height: 120)
                ShareLink(item: file) { Label("PNGを共有", systemImage: "square.and.arrow.up") }
            }
        }.onDisappear { job?.cancel() }
    }

    @MainActor private func capture() async {
        defer { capturing = false }
        status = "表示を変えずにお待ちください"
        image = nil
        file = nil
        var started = ProcessInfo.processInfo.systemUptime
        var stage = "画面転送"
        do {
            // Stop scan-triggered writes before asking for a stable display buffer.
            try await Task.sleep(for: .milliseconds(650))
            started = ProcessInfo.processInfo.systemUptime
            guard let pixels = try await GlassScreenshotKt.captureScreenshot(client) else {
                status = "画面が安定しません。案内を点灯したまま再試行してください。"
                return
            }
            guard pixels.size == 640 * 480 else {
                status = "受信サイズが不正です（\(pixels.size) / 307200 バイト）"
                return
            }
            try Task.checkCancellation()
            var rgb = [UInt8](repeating: 0, count: 640 * 480 * 3)
            for i in 0..<(640 * 480) {
                rgb[i * 3 + 1] = UInt8(bitPattern: pixels.get(index: Int32(i)))
            }
            guard let provider = CGDataProvider(data: Data(rgb) as CFData),
                  let frame = CGImage(width: 640, height: 480, bitsPerComponent: 8,
                    bitsPerPixel: 24, bytesPerRow: 1920, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: [], provider: provider, decode: nil, shouldInterpolate: false,
                    intent: .defaultIntent),
                  let png = UIImage(cgImage: frame).pngData() else {
                status = "PNGに変換できませんでした"
                return
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("SABAKERU-\(UUID().uuidString).png")
            stage = "PNG保存"
            try png.write(to: url, options: .atomic)
            image = UIImage(cgImage: frame)
            file = url
            status = "グラスから取得済み・640 × 480"
        } catch is CancellationError {
            return
        } catch {
            let ns = error as NSError
            let cause = ns.kotlinException
            let kind = cause.map { String(describing: type(of: $0)) } ?? "\(ns.domain) (\(ns.code))"
            let elapsed = String(format: "%.1f", ProcessInfo.processInfo.systemUptime - started)
            let reason: String
            if cause is GlassScreenshotTimeoutException {
                reason = "画面データの受信時間を超えました。グラスを近づけ、点灯中に再試行してください。"
            } else if kind.contains("IllegalState") {
                reason = "接続またはログ購読を確認してください。一度切断し、画面取得をオンにして再接続してください。"
            } else {
                reason = ns.localizedDescription
            }
            status = "\(reason)\n\(stage) · \(kind) · \(elapsed)秒"
            // Keep only the most recent diagnostic, never the buffer or device log.
            let report = "\(stage) / \(kind) / \(elapsed)s"
            let path = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            try? Data(report.utf8).write(to: path.appendingPathComponent("capture-status.txt"), options: .atomic)
        }
    }
}
