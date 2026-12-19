import SwiftUI
import SaberaAppSDK
import SaberaIOSBridge

final class GlassContext: PlatformContext {}

@main
struct SabakeruApp: App {
    @Environment(\.scenePhase) var phase
    init() {
        GlassesSDK.shared.setProd(isProd: true)
        GlassesSDK.shared.setDevicePersistence(persistence: NSUserDefaultsDevicePersistence())
        SaberaIOS.initialize(productImage: UIImage(systemName: "eyeglasses")!)
    }
    var body: some Scene {
        WindowGroup {
            #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-sortReplay") {
                SortReplay()
            } else { Panel() }
            #else
            Panel()
            #endif
        }
            .onChange(of: phase) { _, next in
                if next == .active { SaberaIOS.onAppActivated() }
            }
    }
}

struct Panel: View {
    @State private var observer: SdkFlowObserver?
    @State private var client: GlassClient?
    @State private var commands: CommandManager?
    @State private var status = ""
    @State private var mode: SortMode = .fixed
    @State private var busy = false
    @State private var captureMode = false
    @State private var showScanner = false
    @State private var confirmDisconnect = false
    @State private var sessions: [SortMode: Sorting] = [:]
    @AppStorage("largeSigns") private var largeSigns = true
    private let manager = GlassManager.companion.shared
    private var needsGlasses: Bool { mode != .phone && commands == nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Image("SabakeruLogo")
                        .resizable().scaledToFit().frame(maxWidth: 248)
                        .accessibilityLabel("SABAKERU")
                    device
                    VStack(alignment: .leading, spacing: 10) {
                        Text("仕分け方法").font(.headline)
                        ForEach([SortMode.fixed, .camera, .phone], id: \.self) { option in
                            modeButton(option)
                        }
                    }
                    if mode != .phone {
                        Toggle("眼鏡に大きく表示", isOn: $largeSigns)
                            .font(.subheadline).tint(.signal)
                        DisclosureGroup("発表用の画面取得") {
                            Toggle("グラスの静止画を取得可能にする", isOn: $captureMode)
                                .disabled(client != nil || busy).tint(.signal)
                            Text("対応する開発機専用。切断してから設定し、再接続してください。オンの間はログを購読し、グラスが深いスリープに入りません。")
                                .font(.caption).foregroundStyle(.secondary)
                        }.font(.subheadline)
                    }
                }.padding(.horizontal, 22).padding(.bottom, 18)
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    if needsGlasses { connect() } else { showScanner = true }
                } label: {
                    HStack {
                        Text(needsGlasses ? "SABERAを接続" : "仕分けを開始")
                        Spacer()
                        Image(systemName: needsGlasses ? "eyeglasses" : "arrow.right")
                    }.font(.headline).padding(.horizontal, 22).frame(height: 60)
                        .foregroundStyle(.white).background(.black, in: RoundedRectangle(cornerRadius: 17))
                }.disabled(busy).padding(.horizontal, 22).padding(.vertical, 10).background(.white)
            }
            .navigationDestination(isPresented: $showScanner) {
                SortPanel(commands: commands, captureClient: captureMode ? client : nil, mode: $mode, sessions: $sessions)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.light)
        .tint(.inkOrange)
        .onAppear {
            guard observer == nil else { return }
            observer = SdkFlowObserver(onValue: { value in
                client = value as? GlassClient
                commands = client?.createCommandManager()
                if client != nil { status = "" }
            }, onError: { status = $0.localizedDescription })
            observer?.collect(manager.connectedDevice)
        }
    }

    private var device: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "eyeglasses").font(.title2)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle().fill(client == nil ? Color.gray : .green).frame(width: 8, height: 8)
                        Text(client == nil ? "SABERA 未接続" : "SABERA 接続済み").font(.headline)
                    }
                    Text(client.map { $0.deviceName ?? $0.deviceIdentifier } ?? "本体の番号を確認して接続")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if busy { ProgressView() }
                else if client != nil {
                    Button("切断") { confirmDisconnect = true }
                } else if mode == .phone {
                    Button("接続") { connect() }
                }
            }
            if !status.isEmpty { Text(status).font(.caption).foregroundStyle(.red) }
        }.padding(16).background(Color.workSurface, in: RoundedRectangle(cornerRadius: 18))
            .confirmationDialog("SABERAを切断しますか？", isPresented: $confirmDisconnect, titleVisibility: .visible) {
                Button("切断", role: .destructive) {
                    guard let client else { return }
                    busy = true
                    manager.disconnect(glassClient: client) { error in
                        DispatchQueue.main.async { busy = false; status = error?.localizedDescription ?? "" }
                    }
                }
            }
    }

    private func connect() {
        guard !busy else { return }
        busy = true
        status = ""
        GlassesSDK.shared.setProd(isProd: !captureMode)
        GlassesSDK.shared.setSubscribeDeviceLogOnConnect(enabled: captureMode)
        manager.showAutomaticSelectionDialog(context: GlassContext()) { _, error in
            DispatchQueue.main.async { busy = false; status = error?.localizedDescription ?? "" }
        }
    }

    private func modeButton(_ option: SortMode) -> some View {
        let selected = option == mode
        return Button { mode = option } label: {
            HStack(spacing: 14) {
                Image(systemName: option.symbol).font(.title2).frame(width: 32)
                VStack(alignment: .leading, spacing: 5) {
                    Text(option.rawValue).font(.headline)
                    Text(option.help).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(selected ? Color.inkOrange : .secondary)
            }.padding(16).frame(maxWidth: .infinity, minHeight: 80)
                .background(selected ? Color.signal.opacity(0.065) : .white, in: RoundedRectangle(cornerRadius: 17))
                .overlay(RoundedRectangle(cornerRadius: 17).stroke(selected ? Color.signal : .black.opacity(0.13), lineWidth: selected ? 2 : 1))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension Color {
    static let signal = Color(red: 1, green: 0.27, blue: 0)
    static let inkOrange = Color(red: 0.73, green: 0.19, blue: 0)
    static let workSurface = Color(white: 0.96)
}

extension SortMode {
    var symbol: String {
        switch self {
        case .fixed: "square.grid.3x2.fill"
        case .camera: "viewfinder"
        case .phone: "iphone"
        }
    }
    var help: String {
        switch self {
        case .fixed: "眼鏡に矢印と棚番号を表示"
        case .camera: "棚のQRをもとに眼鏡で誘導"
        case .phone: "眼鏡を使わず画面で確認"
        }
    }
}
