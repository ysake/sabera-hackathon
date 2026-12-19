import SwiftUI
import SaberaAppSDK

struct CapturePanel: View {
    let client: GlassClient
    @Binding var capturing: Bool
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
            }.disabled(capturing)
            Text(status.isEmpty ? "案内が点灯している間に取得してください" : status)
                .font(.caption).foregroundStyle(.secondary)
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
        do {
            guard let pixels = try await GlassScreenshotKt.captureScreenshot(client),
                  pixels.size == 640 * 480 else {
                status = "表示が安定してからもう一度お試しください"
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
            try png.write(to: url, options: .atomic)
            image = UIImage(cgImage: frame)
            file = url
            status = "グラスから取得済み・640 × 480"
        } catch {
            status = "取得できませんでした。接続と開発ファームウェアを確認してください。"
        }
    }
}
