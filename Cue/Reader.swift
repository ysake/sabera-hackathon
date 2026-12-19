import SwiftUI
import VisionKit

struct Reader: UIViewControllerRepresentable {
    let mode: SortMode
    var closeMode: Bool { mode != .phone }
    let parcel: String?
    let target: String?
    let initialCode: String?
    let guide: (String, String?) -> Void
    let read: (String) -> Void
    let fail: (String) -> Void

    func makeCoordinator() -> Listener { Listener(self) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr, .code128, .ean13, .ean8])],
            qualityLevel: .balanced, recognizesMultipleItems: true,
            isGuidanceEnabled: false, isHighlightingEnabled: false)
        scanner.delegate = context.coordinator
        DispatchQueue.main.async {
            do { try scanner.startScanning() }
            catch { fail(error.localizedDescription) }
        }
        return scanner
    }
    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        if context.coordinator.owner.parcel != parcel {
            context.coordinator.resetGuide()
            context.coordinator.confirm(nil)
        }
        context.coordinator.owner = self
    }
    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Listener) {
        coordinator.pending?.cancel()
        coordinator.resetGuide()
        controller.delegate = nil
        controller.stopScanning()
    }

    @MainActor final class Listener: NSObject, DataScannerViewControllerDelegate {
        var owner: Reader
        var previous: String?
        var leftAt: TimeInterval?
        var pending: Task<Void, Never>?
        var candidate: String?
        var guideTask: Task<Void, Never>?
        var direction: String?
        func resetGuide() {
            guideTask?.cancel()
            direction = nil
        }
        func navigate(_ marks: [ShelfMark], aim: CGPoint) {
            guard let parcel = owner.parcel, let target = owner.target else { return }
            let next = ShelfMark.direction(target: target, marks: marks, aim: aim)
            guard next != direction else { return }
            resetGuide()
            direction = next
            guideTask = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .milliseconds(next == nil ? 300 : 150)) } catch { return }
                guard let self, self.owner.parcel == parcel else { return }
                self.owner.guide(parcel, next)
            }
        }
        func confirm(_ code: String?, delay: Int = 180) {
            guard code != candidate else { return }
            candidate = code
            pending?.cancel()
            guard let code else { return }
            pending = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
                guard let self, self.owner.closeMode, self.candidate == code else { return }
                self.deliver(code)
            }
        }
        init(_ owner: Reader) {
            self.owner = owner
            previous = owner.initialCode
            if previous != nil { leftAt = ProcessInfo.processInfo.systemUptime }
        }
        func inspect(_ scanner: DataScannerViewController, _ items: [RecognizedItem]) {
            let b = scanner.view.bounds
            guard min(b.width, b.height) > 0 else { return }
            if owner.closeMode {
                var marks: [ShelfMark] = []
                let codes = items.compactMap { item -> CloseCode? in
                    guard case .barcode(let bar) = item, let value = bar.payloadStringValue else { return nil }
                    let r = bar.bounds
                    let width = hypot(r.topLeft.x - r.topRight.x, r.topLeft.y - r.topRight.y)
                    let height = hypot(r.topLeft.x - r.bottomLeft.x, r.topLeft.y - r.bottomLeft.y)
                    if owner.mode == .camera && value.hasPrefix("S") {
                        let point = CGPoint(x: (r.topLeft.x + r.bottomRight.x)/2,
                                            y: (r.topLeft.y + r.bottomRight.y)/2)
                        marks.append(ShelfMark(id: String(value.dropFirst()), center: point, side: min(width, height)))
                    }
                    // A bottle's linear barcode is much wider than it is tall.
                    let extent = Sorting.isJAN(value) ? max(width, height) : min(width, height)
                    return CloseCode(code: value, size: extent / min(b.width, b.height))
                }
                let code = CloseCode.select(codes, parcel: owner.parcel, mode: owner.mode)
                if owner.mode == .camera {
                    navigate(marks, aim: CGPoint(x: b.midX, y: b.midY))
                }
                if code == nil && leftAt == nil { leftAt = ProcessInfo.processInfo.systemUptime }
                // A single large code is unambiguous. Keep a brief dwell for smaller candidates.
                let clearHit = codes.count == 1 && codes[0].size >= 0.36
                confirm(code, delay: owner.mode == .fixed ? (clearHit ? 0 : 60) : 180)
                return
            }
            let aim = CGPoint(x: b.midX, y: b.midY)
            let hits = items.compactMap { item -> (String, CGFloat)? in
                guard case .barcode(let barcode) = item, let code = barcode.payloadStringValue else { return nil }
                let r = barcode.bounds
                let distance = hypot((r.topLeft.x + r.bottomRight.x)/2 - aim.x,
                                     (r.topLeft.y + r.bottomRight.y)/2 - aim.y)
                return distance < 42 ? (code, distance) : nil
            }
            let now = ProcessInfo.processInfo.systemUptime
            guard let code = hits.min(by: { $0.1 < $1.1 })?.0 else {
                if leftAt == nil { leftAt = now }
                return
            }
            deliver(code)
        }
        func deliver(_ code: String) {
            let now = ProcessInfo.processInfo.systemUptime
            let rearmed = leftAt.map { now - $0 > 0.45 } ?? false
            leftAt = nil
            guard code != previous || rearmed else { return }
            previous = code
            owner.read(code)
        }
        func dataScanner(_ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) { inspect(scanner, allItems) }
        func dataScanner(_ scanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) { inspect(scanner, allItems) }
        func dataScanner(_ scanner: DataScannerViewController, didRemove removedItems: [RecognizedItem], allItems: [RecognizedItem]) { inspect(scanner, allItems) }
        func dataScanner(_ scanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) { owner.fail(error.localizedDescription) }
    }
}
