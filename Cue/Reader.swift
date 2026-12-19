import SwiftUI
import VisionKit

struct Reader: UIViewControllerRepresentable {
    let read: (String) -> Void
    let fail: (String) -> Void

    func makeCoordinator() -> Listener { Listener(self) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr, .code128, .ean13])],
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
        context.coordinator.owner = self
    }
    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Listener) {
        controller.stopScanning()
    }

    @MainActor final class Listener: NSObject, DataScannerViewControllerDelegate {
        var owner: Reader
        var previous: String?
        var leftAt: TimeInterval?
        init(_ owner: Reader) { self.owner = owner }
        func inspect(_ scanner: DataScannerViewController, _ items: [RecognizedItem]) {
            let b = scanner.view.bounds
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
