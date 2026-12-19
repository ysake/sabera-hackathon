import Foundation
import CoreGraphics

enum SortMode: String, CaseIterable {
    case phone = "iPhone"
    case fixed = "A 固定案内"
    case camera = "B カメラ誘導"

    var fixedGuidance: Bool { self != .camera }
}

// Upright demo rack: A1 B1 C1 / A2 B2 C2. Coordinates are preview points.
struct ShelfMark {
    let id: String
    let center: CGPoint
    let side: CGFloat

    static let grid: [String: CGPoint] = [
        "A1": .zero, "B1": CGPoint(x: 1,y: 0), "C1": CGPoint(x: 2,y: 0),
        "A2": CGPoint(x: 0,y: 1), "B2": CGPoint(x: 1,y: 1), "C2": CGPoint(x: 2,y: 1)
    ]

    static func fixedDirection(target: String, from shelf: String? = nil) -> String? {
        guard let goal = grid[target] else { return nil }
        let origin: CGPoint
        if let shelf {
            guard let cell = grid[shelf] else { return nil }
            origin = cell
        } else {
            origin = CGPoint(x: 1, y: 0.5)
        }
        let x = goal.x - origin.x
        let y = goal.y - origin.y
        if x == 0 && y == 0 { return nil }
        func sign(_ n: CGFloat) -> CGFloat { n == 0 ? 0 : (n > 0 ? 1 : -1) }
        return arrow(CGPoint(x: sign(x), y: sign(y)))
    }

    static func direction(target: String, marks: [ShelfMark], aim: CGPoint) -> String? {
        guard let goal = grid[target] else { return nil }
        let valid = marks.filter { grid[$0.id] != nil && $0.side > 0 }
        guard let anchor = valid.max(by: { $0.side < $1.side }),
              let base = grid[anchor.id] else { return nil }
        let delta: CGPoint
        if let hit = valid.first(where: { $0.id == target }) {
            delta = CGPoint(x: hit.center.x - aim.x, y: hit.center.y - aim.y)
            if hypot(delta.x, delta.y) < max(22, hit.side * 0.48) { return "近づける" }
        } else {
            // Measure pitch on each axis when possible. With one marker, use
            // the spacing of docs/demo.html relative to its printed QR square.
            func project(_ axis: KeyPath<CGPoint, CGFloat>, fallback: CGFloat) -> CGFloat {
                let steps = valid.compactMap { mark -> CGFloat? in
                    guard let cell = grid[mark.id] else { return nil }
                    let span = cell[keyPath: axis] - base[keyPath: axis]
                    guard span != 0 else { return nil }
                    let pitch = (mark.center[keyPath: axis] - anchor.center[keyPath: axis]) / span
                    return pitch > 0 ? pitch : nil
                }.sorted()
                let pitch = steps.isEmpty ? fallback * anchor.side : steps[steps.count / 2]
                let offset = goal[keyPath: axis] - base[keyPath: axis]
                return anchor.center[keyPath: axis] - aim[keyPath: axis] + pitch * offset
            }
            delta = CGPoint(x: project(\.x, fallback: 1.54), y: project(\.y, fallback: 2.0))
            if hypot(delta.x, delta.y) < 20 { return "少し離す" }
        }
        return arrow(delta)
    }

    private static func arrow(_ delta: CGPoint) -> String {
        let sector = Int((atan2(delta.y, delta.x) * 4 / .pi).rounded())
        return ["→ 右","↘ 右下","↓ 下","↙ 左下","← 左","↖ 左上","↑ 上","↗ 右上"][(sector + 8) % 8]
    }
}

struct CloseCode {
    let code: String
    let size: Double // apparent side length relative to the short view dimension

    static func select(_ codes: [CloseCode], parcel: String?, mode: SortMode = .camera) -> String? {
        let ranked = codes.sorted { $0.size > $1.size }
        guard let first = ranked.first, first.size >= (mode.fixedGuidance ? 0.24 : 0.30) else { return nil }
        if ranked.count > 1 && first.size < ranked[1].size * 1.25 { return nil }
        if mode.fixedGuidance && (Sorting.routes[first.code] != nil || Sorting.isJAN(first.code)) {
            return first.code
        }
        if let parcel {
            guard first.code == parcel ||
                Sorting.routes.values.contains(where: { "S" + $0 == first.code }) else { return nil }
        } else if Sorting.routes[first.code] == nil && !Sorting.isJAN(first.code) { return nil }
        return first.code
    }
}

struct Metrics {
    var count = 0, errors = 0, repeats = 0
    var seconds = 0.0
    var average: Double { count == 0 ? 0 : seconds / Double(count) }
}

struct Sorting {
    static func isJAN(_ code: String) -> Bool {
        let digits = code.utf8
        guard [8, 13].contains(digits.count), digits.allSatisfy({ (48...57).contains($0) }) else { return false }
        var sum = 0
        for (i, d) in digits.reversed().enumerated() {
            sum += Int(d - 48) * (i.isMultiple(of: 2) ? 1 : 3)
        }
        return sum % 10 == 0
    }
    private(set) var target: String?
    static let routes = ["P01":"B2", "P02":"A1", "P03":"C1", "P04":"A2", "P05":"C2", "P06":"B1"]
    var metrics = Metrics()
    private(set) var parcel: String?
    private(set) var confirmed = false
    private var counted = false
    var awaitingShelf: Bool { parcel != nil && !confirmed }
    private var start = 0.0
    enum Event: Equatable {
        case guide(String), wrong(String), done, alreadyConfirmed, busy, unknown, idle
    }
    mutating func cancel() {
        parcel = nil
        target = nil
        confirmed = false
        counted = false
    }
    mutating func read(_ code: String, at now: Double, products: [String:String] = [:], mode: SortMode = .camera) -> Event {
        let registered = Self.isJAN(code) ? products[code] : nil
        if let shelf = Self.routes[code] ?? registered, ShelfMark.grid[shelf] != nil {
            // After successful sorting, even the same JAN starts a new unit.
            if mode.fixedGuidance && (counted || parcel != code) { cancel() }
            if let parcel {
                guard parcel == code else { return .busy }
                metrics.repeats += 1
            } else {
                parcel = code
                target = shelf
                start = now
            }
            return .guide(shelf)
        }
        guard code.first == "S", Self.routes.values.contains(String(code.dropFirst())) else { return .unknown }
        guard parcel != nil, let target else { return .idle }
        guard code == "S" + target else {
            confirmed = false
            metrics.errors += 1
            return .wrong(target)
        }
        // A stationary or briefly lost shelf QR must not restart the success display.
        if confirmed { return .alreadyConfirmed }
        if !counted {
            metrics.count += 1
            metrics.seconds += now - start
            counted = true
        }
        if mode.fixedGuidance { confirmed = true } else { cancel() }
        return .done
    }
}
