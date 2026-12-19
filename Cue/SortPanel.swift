import SwiftUI
import SaberaAppSDK
import VisionKit
import AVFoundation

struct SortPanel: View {
    @Environment(\.scenePhase) private var phase
    @State private var previousIdleTimer: Bool?
    let commands: CommandManager?
    @Binding var mode: SortMode
    @Binding var sessions: [SortMode: Sorting]
    @State private var confirmReset = false
    @State private var products = UserDefaults.standard.dictionary(forKey: "janShelves") as? [String:String] ?? [:]
    @State private var registering: String?
    @State private var initialCode: String?
    private var glasses: Bool { mode != .phone }
    @State private var allowed = false
    @State private var error = ""
    @State private var hint = "荷物を中央の円に合わせる"
    @State private var destination = ""
    @State private var timer: Task<Void, Never>?
    @State private var active = false
    @State private var guiding = false
    @AppStorage("largeSigns") private var largeSigns = true
    @State private var canvasVisible = false
    private var current: Sorting { sessions[mode] ?? Sorting() }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Label(mode.rawValue, systemImage: mode.symbol).font(.headline)
                    Spacer()
                    if glasses {
                        Label(commands == nil ? "未接続" : "接続中", systemImage: "eyeglasses")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                if let code = registering {
                    VStack(spacing: 12) {
                        Text("商品の仕分け先を選択").font(.headline)
                        Text("奥が1、手前が2").font(.caption).foregroundStyle(.secondary)
                        Text("JAN  " + code).monospacedDigit()
                        Grid {
                            ForEach([["A1","B1","C1"],["A2","B2","C2"]], id: \.self) { row in
                                GridRow {
                                    ForEach(row, id: \.self) { shelf in
                                        Button(shelf) {
                                            let firstScan = products[code] == nil
                                            products[code] = shelf
                                            UserDefaults.standard.set(products, forKey: "janShelves")
                                            registering = nil
                                            if firstScan {
                                                initialCode = code
                                                scan(code)
                                            }
                                        }.buttonStyle(.borderedProminent).controlSize(.large)
                                    }
                                }
                            }
                        }
                        Button("登録をやめる") { registering = nil }
                    }.frame(minHeight: 244).frame(maxWidth: .infinity).background(.white, in: RoundedRectangle(cornerRadius: 20))
                } else if glasses && commands == nil {
                    ContentUnavailableView("SABERA 未接続", systemImage: "eyeglasses", description: Text("ホームに戻り、SABERAを接続してください。"))
                } else if !error.isEmpty {
                    ContentUnavailableView("カメラを使用できません", systemImage: "camera", description: Text(error))
                } else if allowed {
                    Reader(mode: mode, parcel: current.parcel, target: current.target, initialCode: initialCode, guide: guide, read: { [mode] code in
                        if self.mode == mode { scan(code) }
                    }, fail: { error = $0 })
                        .id(mode)
                        .frame(height: 258).clipShape(RoundedRectangle(cornerRadius: 20))
                        .overlay {
                            if !glasses {
                                Circle().stroke(Color.signal, lineWidth: 3).frame(width: 84, height: 84)
                                    .overlay(Image(systemName: "plus").foregroundStyle(.white))
                            }
                        }.allowsHitTesting(false)
                }
                if registering == nil && allowed && error.isEmpty && (!glasses || commands != nil) {
                    instruction
                }
                HStack(spacing: 0) {
                    metric("完了", String(current.metrics.count))
                    metric("平均秒", current.metrics.count == 0 ? "—" : String(format: "%.2f", current.metrics.average))
                    metric("誤照合", String(current.metrics.errors))
                }.padding(.vertical, 14).background(.white, in: RoundedRectangle(cornerRadius: 18))
                if !current.awaitingShelf && registering == nil {
                    Text("初めて読む商品は、JANコードをスキャンして仕分け先を登録します。")
                        .font(.caption).foregroundStyle(.secondary)
                    if !products.isEmpty {
                        Menu("登録商品の仕分け先を変更") {
                            ForEach(products.keys.sorted(), id: \.self) { code in
                                Button(code + " → " + (products[code] ?? "")) { registering = code }
                            }
                        }
                    }
                }
                DisclosureGroup("方式別の実績") {
                    Grid(horizontalSpacing: 12, verticalSpacing: 10) {
                        GridRow { ForEach(["表示先","完了","平均秒","誤照合","再表示"], id: \.self) { Text($0) } }
                        ForEach(SortMode.allCases, id: \.self) { option in
                            row(option.rawValue, sessions[option]?.metrics ?? Metrics())
                        }
                    }.font(.subheadline.monospacedDigit()).padding(.vertical)
                    Text("初回の読み取りから正解までを計測。実績はアプリ終了まで保持します。")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("全方式の実績をリセット", role: .destructive) {
                        confirmReset = true
                    }.padding(.top, 8).disabled(current.awaitingShelf || registering != nil)
                }.padding().background(.white, in: RoundedRectangle(cornerRadius: 16))
            }.padding()
        }
        .background(Color.workSurface)
        .navigationTitle("仕分け").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .confirmationDialog("全方式の実績を消去しますか？", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("リセット", role: .destructive) {
                sessions.removeAll()
                resetParcel()
            }
        }
        .onAppear {
            active = true
            resetParcel()
            keepAwake(phase == .active)
        }
        .onChange(of: phase) { _, next in
            keepAwake(active && next == .active)
        }
        .task {
            guard DataScannerViewController.isSupported else { error = "この端末は読み取り非対応です"; return }
            allowed = await AVCaptureDevice.requestAccess(for: .video)
            if !allowed { error = "設定でSABAKERUのカメラを許可し、画面を開き直してください" }
        }
        .onChange(of: mode) { old, _ in
            sessions[old]?.cancel()
            resetParcel()
        }
        .onChange(of: commands == nil) { if commands == nil && glasses { resetParcel() } }
        .onDisappear {
            active = false
            keepAwake(false)
            resetParcel()
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.title2.bold().monospacedDigit())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity)
    }

    private var instruction: some View {
        let success = destination == "○" || current.confirmed
        let accent: Color = success ? .mint : Color(red: 1, green: 0.53, blue: 0.24)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(success ? "照合完了" : current.awaitingShelf ? "棚をスキャン" : "商品をスキャン",
                      systemImage: success ? "checkmark.circle.fill" : "barcode.viewfinder")
                    .font(.subheadline.bold()).foregroundStyle(accent)
                Spacer()
                if current.parcel != nil {
                    Button(current.confirmed ? "終了" : "取消") { resetParcel() }
                        .font(.subheadline).buttonStyle(.bordered).tint(.white)
                }
            }
            Text(destination.isEmpty ? hint : destination)
                .font(destination.isEmpty ? .headline : .system(size: 40, weight: .heavy))
                .minimumScaleFactor(0.6).lineLimit(2)
            if let parcel = current.parcel {
                Text("商品  " + parcel).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }.padding(18).frame(maxWidth: .infinity, minHeight: 110, alignment: .leading)
            .foregroundStyle(.white).background(Color(white: 0.09), in: RoundedRectangle(cornerRadius: 18))
    }

    private func keepAwake(_ enabled: Bool) {
        let app = UIApplication.shared
        if enabled {
            if previousIdleTimer == nil { previousIdleTimer = app.isIdleTimerDisabled }
            app.isIdleTimerDisabled = true
        } else if let previousIdleTimer {
            app.isIdleTimerDisabled = previousIdleTimer
            self.previousIdleTimer = nil
        }
    }

    func row(_ name: String, _ m: Metrics) -> some View {
        GridRow {
            Text(name)
            Text(String(m.count))
            Text(m.count == 0 ? "—" : String(format: "%.2f", m.average))
            Text(String(m.errors))
            Text(String(m.repeats))
        }
    }

    func clear() {
        guiding = false
        timer?.cancel()
        timer = nil
        if canvasVisible {
            commands?.removeCanvasImage(id: GlassSign.imageID)
            commands?.clearCanvas()
        }
        else if glasses && !destination.isEmpty { commands?.sendEmptyScreenContent(content: " ") }
        canvasVisible = false
        destination = ""
    }

    func display(_ text: String, on commands: CommandManager) {
        if largeSigns {
            GlassSign.send(text, to: commands)
            canvasVisible = true
        } else {
            commands.enterEmptyScreenPage()
            commands.sendEmptyScreenContent(content: text)
        }
    }

    func guide(_ parcel: String, _ direction: String?) {
        guard active, mode == .camera, current.parcel == parcel, let commands,
              let shelf = current.target else { return }
        guard let direction else {
            if guiding { clear() }
            return
        }
        guiding = true
        timer?.cancel()
        destination = "\(direction)   \(shelf)"
        display(destination, on: commands)
        timer = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            clear()
        }
    }

    func resetParcel() {
        initialCode = nil
        clear()
        sessions[mode]?.cancel()
        hint = glasses ? "背面カメラを荷物のQRに近づける" : "荷物を中央の円に合わせる"
    }

    func scan(_ code: String) {
        guard active, !confirmReset, registering == nil, !glasses || commands != nil else { return }
        if (mode == .fixed || current.parcel == nil) && Sorting.isJAN(code) && products[code] == nil {
            resetParcel()
            registering = code
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let event = sessions[mode, default: Sorting()].read(code, at: now, products: products, mode: mode)
        let feedback = UINotificationFeedbackGenerator()
        switch event {
        case .guide(let shelf), .wrong(let shelf):
            guiding = false
            let wrong = event == .wrong(shelf)
            timer?.cancel()
            hint = wrong ? "棚が違います" : "棚をスキャン"
            var text = wrong ? "×  正解 " + shelf : "棚   " + shelf
            if mode == .fixed, let arrow = ShelfMark.fixedDirection(
                target: shelf, from: wrong ? String(code.dropFirst()) : nil
            ) {
                text = (wrong ? "× " : "") + arrow + "  " + shelf
            }
            destination = mode == .camera ? (wrong ? "棚が違います" : "眼鏡に送信") : text
            if glasses, let commands { display(text, on: commands) }
            if wrong { feedback.notificationOccurred(.error) }
            else { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
            if mode == .fixed { return }
            timer = Task { @MainActor in
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                clear()
            }
        case .done:
            initialCode = nil
            timer?.cancel()
            guiding = false
            if glasses, let commands {
                destination = "○"
                display(destination, on: commands)
                timer = Task { @MainActor in
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                    guard !Task.isCancelled, destination == "○" else { return }
                    clear()
                }
            } else { clear() }
            hint = mode == .fixed ? "次の商品、または棚をスキャン" : "✓ 照合完了　次の荷物へ"
            feedback.notificationOccurred(.success)
        case .alreadyConfirmed: return
        case .busy: hint = "照合中です。先に棚を読み取ってください"
        case .unknown: hint = "未登録のコードです"
        case .idle: hint = "先に荷物をスキャン"
        }
    }
}
