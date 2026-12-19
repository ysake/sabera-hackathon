import Foundation
import CoreGraphics

var s = Sorting()
assert(s.read("SA1", at: 0) == .idle)
assert(s.read("P01", at: 1) == .guide("B2"))
assert(s.read("P02", at: 2) == .busy)
assert(s.read("SA1", at: 3) == .wrong("B2"))
assert(s.read("P01", at: 4) == .guide("B2"))
assert(s.read("SB2", at: 5) == .done)
assert(s.read("SB2", at: 6) == .idle)
assert(s.metrics.count == 1 && s.metrics.average == 4 && s.metrics.errors == 1 && s.metrics.repeats == 1)
for (id, shelf) in Sorting.routes {
    assert(s.read(id, at: 7) == .guide(shelf))
    assert(s.read("S" + shelf, at: 8) == .done)
}
assert(s.metrics.count == 7)
print("Sorting OK")
let p = CloseCode(code: "P01", size: 0.4)
let shelf = CloseCode(code: "SA1", size: 0.38)
assert(CloseCode.select([p], parcel: nil) == "P01")
assert(CloseCode.select([p, shelf], parcel: nil) == nil)
assert(CloseCode.select([shelf], parcel: nil) == nil)
assert(CloseCode.select([p], parcel: "P02") == nil)
assert(CloseCode.select([shelf], parcel: "P01") == "SA1")
assert(CloseCode.select([CloseCode(code: "P01", size: 0.2)], parcel: nil) == nil)
print("CloseCode OK")

let aim = CGPoint(x: 100, y: 100)
let a2 = ShelfMark(id: "A2", center: aim, side: 40)
let c2 = ShelfMark(id: "C2", center: aim, side: 40)
func check(_ marks: [ShelfMark], _ expected: String?) {
    let actual = ShelfMark.direction(target: "C1", marks: marks, aim: aim)
    assert(actual == expected, "unexpected direction: \(String(describing: actual))")
}
check([], nil)
check([a2], "↗ 右上")
check([c2], "↑ 上")
check([ShelfMark(id: "C1", center: aim, side: 40)], "近づける")
check([a2, ShelfMark(id: "C1", center: CGPoint(x: 40,y: 100), side: 30)], "← 左")
check([a2, ShelfMark(id: "B2", center: CGPoint(x: 160,y: 100), side: 35)], "↗ 右上")
check([ShelfMark(id: "D3", center: aim, side: 20)], nil)
for (id, position) in ShelfMark.grid {
    let mark = ShelfMark(id: id, center: aim, side: 40)
    for (target, goal) in ShelfMark.grid where goal != position {
        let result = ShelfMark.direction(target: target, marks: [mark], aim: aim)!
        if goal.x != position.x { assert(result.contains(goal.x > position.x ? "右" : "左")) }
        if goal.y != position.y { assert(result.contains(goal.y > position.y ? "下" : "上")) }
    }
}
print("Shelf guidance OK")
for (id, expected) in ["A1":"↖ 左上","B1":"↑ 上","C1":"↗ 右上","A2":"↙ 左下","B2":"↓ 下","C2":"↘ 右下"] {
    assert(ShelfMark.fixedDirection(target: id) == expected)
}
assert(ShelfMark.fixedDirection(target: "C1", from: "C2") == "↑ 上")
assert(ShelfMark.fixedDirection(target: "C1", from: "B1") == "→ 右")
assert(ShelfMark.fixedDirection(target: "C1", from: "A2") == "↗ 右上")
var sessions: [SortMode: Sorting] = [:]
assert(sessions[.fixed, default: Sorting()].read("P03", at: 0) == .guide("C1"))
assert(sessions[.fixed, default: Sorting()].read("SC1", at: 2) == .done)
assert(sessions[.fixed]?.metrics.count == 1 && sessions[.camera] == nil)
print("Fixed directions and mode separation OK")
let jan = "4901234567894"
assert(Sorting.isJAN(jan))
assert(Sorting.isJAN("96385074"))
assert(!Sorting.isJAN("4901234567890"))
let bottle = CloseCode(code: jan, size: 0.41)
assert(CloseCode.select([bottle], parcel: nil) == jan)
var tea = Sorting()
assert(tea.read(jan, at: 0) == .unknown)
assert(tea.read(jan, at: 1, products: [jan:"C1"]) == .guide("C1"))
assert(tea.target == "C1")
assert(tea.read("SB2", at: 2) == .wrong("C1"))
assert(tea.read("SC1", at: 3) == .done)
assert(tea.target == nil && tea.metrics.count == 1)
print("JAN OK")

// Fixed mode allows interrupts and retains the last successful parcel for corrections.
var fixed = Sorting()
let products = [jan: "C1"]
func fixedScan(_ code: String, _ time: Double, _ expected: Sorting.Event) {
    let result = fixed.read(code, at: time, products: products, mode: .fixed)
    assert(result == expected, "unexpected \(code) result: \(result)")
}
fixedScan("P01", 0, .guide("B2"))
fixedScan("P02", 1, .guide("A1"))
fixedScan(jan, 2, .guide("C1"))
fixedScan(jan, 3, .guide("C1"))
fixedScan("SC1", 5, .done)
assert(fixed.confirmed && fixed.parcel == jan && fixed.metrics.average == 3)
fixedScan("SC1", 5.5, .alreadyConfirmed)
fixedScan("SC1", 6, .alreadyConfirmed)
assert(fixed.confirmed && fixed.target == "C1")
fixedScan("SC2", 7, .wrong("C1"))
assert(fixed.awaitingShelf && fixed.target == "C1")
fixedScan("SC1", 8, .done)
fixedScan("SC1", 8.5, .alreadyConfirmed)
assert(fixed.metrics.count == 1 && fixed.metrics.seconds == 3 && fixed.metrics.errors == 1)
fixedScan(jan, 9, .guide("C1"))
fixedScan("SC1", 11, .done)
assert(fixed.metrics.count == 2 && fixed.metrics.average == 2.5)
fixed.cancel()
fixedScan("SC2", 12, .idle)
let small = CloseCode(code: jan, size: 0.25)
assert(CloseCode.select([small], parcel: "P02", mode: .fixed) == jan)
assert(CloseCode.select([small], parcel: "P02", mode: .camera) == nil)
assert(CloseCode.select([p, shelf], parcel: "P02", mode: .fixed) == nil)
assert(CloseCode.select([shelf], parcel: nil, mode: .fixed) == nil)
print("Fixed mode interrupts, correction and counting OK")

for mode in [SortMode.phone, .fixed] {
    var run = Sorting()
    assert(CloseCode.select([small], parcel: nil, mode: mode) == jan)
    assert(run.read("P01", at: 1, mode: mode) == .guide("B2"))
    assert(run.read("P03", at: 2, mode: mode) == .guide("C1"))
    assert(run.read("SC1", at: 3, mode: mode) == .done)
    assert(run.read("SC1", at: 4, mode: mode) == .alreadyConfirmed)
    assert(run.read("SC2", at: 5, mode: mode) == .wrong("C1"))
    assert(run.read("SC1", at: 6, mode: mode) == .done)
    assert(run.metrics.count == 1 && run.metrics.average == 1 && run.metrics.errors == 1)
}
print("Phone / A parity OK")
