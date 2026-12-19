import SwiftUI
import SaberaAppSDK
import VisionKit
import AVFoundation

struct SortPanel: View {
    @Environment(\.scenePhase) private var phase
    @State private var previousIdleTimer: Bool?
    let commands: CommandManager?
    @State private var mode = SortMode.fixed
    @State private var sessions: [SortMode: Sorting] = [:]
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
                Picker("案内方式", selection: $mode) {
                    ForEach(SortMode.allCases, id: \.self) { option in
                        Text(option.rawValue).tag(option)
                    }
                }.pickerStyle(.segmented).disabled(current.awaitingShelf || destination == "○" || registering != nil)
                if glasses {
                    Toggle("眼鏡に大きく表示", isOn: $largeSigns)
                        .disabled(current.awaitingShelf || !destination.isEmpty)
                    Text(mode == .fixed ? "SABERA · 棚の中央から見た方向を表示" : "SABERA · 棚のQRにカメラを向けて誘導")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let code = registering {
                    VStack(spacing: 12) {
                        Text("商品の仕分け先を選択").font(.headline)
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
                    }.frame(height: 230)
                } else if glasses && commands == nil {
                    Text("前の画面でSABERAに接続してください")
                } else if !error.isEmpty {
                    Text(error)
                } else if allowed {
                    Reader(mode: mode, parcel: current.parcel, target: current.target, initialCode: initialCode, guide: guide, read: { [mode] code in
                        if self.mode == mode { scan(code) }
                    }, fail: { error = $0 })
                        .id(mode)
                        .frame(height: 230).clipShape(RoundedRectangle(cornerRadius: 20))
                        .overlay {
                            if !glasses {
                            Circle().stroke(.mint, lineWidth: 3).frame(width: 84, height: 84)
                                .overlay(Image(systemName: "plus").foregroundStyle(.white))
                            }
                        }.allowsHitTesting(false)
                }
                Text(destination.isEmpty ? hint : destination)
                    .font(destination.isEmpty ? .headline : .largeTitle.bold())
                    .frame(height: 48)
                if let id = current.parcel, registering == nil {
                    HStack {
                        Text(id + (current.confirmed ? "  照合済み" : "  棚をスキャン"))
                        Spacer()
                        Button(current.confirmed ? "終了" : "取消", role: .destructive) { resetParcel() }
                    }
                    if mode == .fixed {
                        Text(current.confirmed ? "次の商品、または再確認する棚をスキャン" : "別の商品を読むと案内が切り替わります").font(.caption)
                    } else {
                        Text(glasses ? "再表示は離してからもう一度荷物に近づける" : "再表示は荷物を円から外し、もう一度スキャン").font(.caption)
                    }
                }
                if !current.awaitingShelf && registering == nil {
                    Text("商品JANを読むと初回に仕分け先を選べます。机の奥が1、手前が2です。")
                        .font(.caption).foregroundStyle(.secondary)
                    if !products.isEmpty {
                        Menu("登録商品の仕分け先を変更") {
                            ForEach(products.keys.sorted(), id: \.self) { code in
                                Button(code + " → " + (products[code] ?? "")) { registering = code }
                            }
                        }
                    }
                }
                Grid(horizontalSpacing: 16, verticalSpacing: 10) {
                    GridRow { ForEach(["表示先","完了","平均秒","誤照合","再表示"], id: \.self) { Text($0) } }
                    ForEach(SortMode.allCases, id: \.self) { option in
                        row(option.rawValue, sessions[option]?.metrics ?? Metrics())
                    }
                }.font(.subheadline.monospacedDigit()).padding(.vertical)
                Button("計測をリセット", role: .destructive) {
                    sessions.removeAll()
                    resetParcel()
                }.disabled(current.awaitingShelf || registering != nil)
                Text("平均は荷物の初回読取から棚の照合成功まで。記録はこの画面を閉じるまで有効です。")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding()
        }.navigationTitle("仕分け").navigationBarTitleDisplayMode(.inline)
        .onAppear {
            active = true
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
            clear()
        }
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
        guard active, registering == nil, !glasses || commands != nil else { return }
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
