import Foundation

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
