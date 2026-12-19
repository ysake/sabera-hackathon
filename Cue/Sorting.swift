import Foundation

struct CloseCode {
    let code: String
    let size: Double // apparent side length relative to the short view dimension

    static func select(_ codes: [CloseCode], parcel: String?) -> String? {
        let ranked = codes.sorted { $0.size > $1.size }
        guard let first = ranked.first, first.size >= 0.30 else { return nil }
        if ranked.count > 1 && first.size < ranked[1].size * 1.25 { return nil }
        if let parcel {
            guard first.code == parcel ||
                Sorting.routes.values.contains(where: { "S" + $0 == first.code }) else { return nil }
        } else if Sorting.routes[first.code] == nil { return nil }
        return first.code
    }
}

struct Metrics {
    var count = 0, errors = 0, repeats = 0
    var seconds = 0.0
    var average: Double { count == 0 ? 0 : seconds / Double(count) }
}

struct Sorting {
    static let routes = ["P01":"B2", "P02":"A1", "P03":"C1", "P04":"A2", "P05":"C2", "P06":"B1"]
    var metrics = Metrics()
    private(set) var parcel: String?
    private var start = 0.0
    enum Event: Equatable {
        case guide(String), wrong(String), done, busy, unknown, idle
    }
    mutating func cancel() { parcel = nil }
    mutating func read(_ code: String, at now: Double) -> Event {
        if let shelf = Self.routes[code] {
            if let parcel {
                guard parcel == code else { return .busy }
                metrics.repeats += 1
            } else {
                parcel = code
                start = now
            }
            return .guide(shelf)
        }
        guard code.first == "S", Self.routes.values.contains(String(code.dropFirst())) else { return .unknown }
        guard let parcel, let target = Self.routes[parcel] else { return .idle }
        guard code == "S" + target else {
            metrics.errors += 1
            return .wrong(target)
        }
        metrics.count += 1
        metrics.seconds += now - start
        cancel()
        return .done
    }
}
