import SwiftUI
import SaberaAppSDK
import SaberaIOSBridge

final class GlassContext: PlatformContext {}

@main
struct CueApp: App {
    @Environment(\.scenePhase) var phase
    init() {
        GlassesSDK.shared.setProd(isProd: true)
        GlassesSDK.shared.setDevicePersistence(persistence: NSUserDefaultsDevicePersistence())
        SaberaIOS.initialize(productImage: UIImage(systemName: "eyeglasses")!)
    }
    var body: some Scene {
        WindowGroup { Panel() }
            .onChange(of: phase) { _, next in
                if next == .active { SaberaIOS.onAppActivated() }
            }
    }
}

struct Panel: View {
    @State private var observer: SdkFlowObserver?
    @State private var client: GlassClient?
    @State private var commands: CommandManager?
    @State private var message = "ysake"
    @State private var status = ""
    @AppStorage("cue.script") private var script = "自己紹介　ysakeです\n課題　話すときに手元を見てしまう\n実演　眼鏡をタップして次へ\n結び　目線を上げたまま話せます"
    @State private var gestures: SdkFlowObserver?
    @State private var cards: [String] = []
    @State private var index = 0
    @State private var lastGesture = ""

    private var lines: [String] {
        script.split(whereSeparator: { $0.isNewline })
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func show(_ position: Int) {
        guard cards.indices.contains(position) else { return }
        index = position
        commands?.sendEmptyScreenContent(content: "\(position + 1)/\(cards.count)  \(cards[position])")
    }

    private func stop() {
        cards = []
        commands?.enterHomePage()
    }

    private func observeGestures() {
        gestures?.cancel()
        gestures = nil
        cards = []
        lastGesture = ""
        guard let commands else { return }
        let listener = SdkFlowObserver(onValue: { value in
            guard let gesture = value as? GestureType else { return }
            lastGesture = gesture.name
            guard !cards.isEmpty else { return }
            switch gesture.name {
            case "SINGLE_TAP": show(index + 1)
            case "DOUBLE_TAP": show(index - 1)
            case "HOLD": stop()
            default: break
            }
        }, onError: { status = $0.localizedDescription })
        gestures = listener
        listener.collect(commands.gestureEvents)
    }
    private let manager = GlassManager.companion.shared

    var body: some View {
        NavigationStack {
            Form {
                Image("SabakeruLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 106)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("SABAKERU")
                    .listRowBackground(Color.white)
                Section {
                    NavigationLink {
                        SortPanel(commands: commands)
                    } label: {
                        Label("仕分けを開始", systemImage: "barcode.viewfinder")
                            .font(.headline)
                    }.disabled(!cards.isEmpty)
                }
                Section("貸出機の番号を確認して選択") {
                    if let client {
                        Text(client.deviceName ?? client.deviceIdentifier)
                        Button("切断") {
                            manager.disconnect(glassClient: client) { error in
                                DispatchQueue.main.async { status = error?.localizedDescription ?? "" }
                            }
                        }
                    } else {
                        Button("SABERAを探す") {
                            manager.showAutomaticSelectionDialog(context: GlassContext()) { _, error in
                                DispatchQueue.main.async { status = error?.localizedDescription ?? "" }
                            }
                        }
                    }
                    if !status.isEmpty { Text(status) }
                }
                Section("発表メモ") {
                    if cards.isEmpty {
                        TextField("1行に1枚のメモ", text: $script, axis: .vertical)
                            .lineLimit(4...8)
                        Button("メモを開始（\(lines.count)枚）") {
                            cards = lines
                            commands?.enterEmptyScreenPage()
                            show(0)
                        }.disabled(commands == nil || lines.isEmpty)
                    } else {
                        Text("\(index + 1) / \(cards.count)").foregroundStyle(.secondary)
                        Text(cards[index]).font(.title2.bold())
                        HStack {
                            Button("戻る") { show(index - 1) }.disabled(index == 0)
                            Spacer()
                            Button("次へ") { show(index + 1) }.disabled(index == cards.count - 1)
                        }.buttonStyle(.bordered)
                        Button("終了してホームに戻す") { stop() }
                    }
                    Text("1タップで次へ、2タップで戻る、長押しで終了")
                        .font(.footnote)
                    if !lastGesture.isEmpty { Text("受信　\(lastGesture)").font(.caption) }
                }
                Section("眼鏡に表示する文") {
                    TextField("メッセージ", text: $message, axis: .vertical)
                    Button("眼鏡に送る") {
                        commands?.enterEmptyScreenPage()
                        commands?.sendEmptyScreenContent(content: message)
                    }.disabled(commands == nil || message.isEmpty)
                    Button("ホームに戻す") { commands?.enterHomePage() }
                        .disabled(commands == nil)
                }.disabled(!cards.isEmpty)
            }.navigationTitle("SABAKERU")
                .toolbar(.hidden, for: .navigationBar)
                .scrollDismissesKeyboard(.immediately)
        }.onAppear {
            guard observer == nil else { return }
            observer = SdkFlowObserver(onValue: { value in
                client = value as? GlassClient
                commands = client?.createCommandManager()
                observeGestures()
            }, onError: { status = $0.localizedDescription })
            observer?.collect(manager.connectedDevice)
        }
    }
}
