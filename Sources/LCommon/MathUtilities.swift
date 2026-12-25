// MARK: - Ranges

extension Comparable {
    /// This value limited to `range`.
    public func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

extension BinaryFloatingPoint {
    /// This value shifted by a whole number of range widths to land in `range`, like an angle wrapped
    /// into `0 ..< 2π`.
    public func wrapped(into range: Range<Self>) -> Self {
        let width = range.upperBound - range.lowerBound
        precondition(width > 0, "can't wrap into an empty range")
        let r = self - ((self - range.lowerBound) / width).rounded(.down) * width
        // rounding can land exactly on the excluded upper bound, or just below the lower
        return r >= range.upperBound || r < range.lowerBound ? range.lowerBound : r
    }
}

extension BinaryInteger {
    /// This value shifted by a whole number of range widths to land in `range`. Unlike `%`, negative
    /// values wrap to the top of the range: `-1.wrapped(into: 0 ..< 10) == 9`.
    public func wrapped(into range: Range<Self>) -> Self {
        let width = range.upperBound - range.lowerBound
        precondition(width > 0, "can't wrap into an empty range")
        let m = (self - range.lowerBound) % width
        return range.lowerBound + (m < 0 ? m + width : m)
    }
}

/// Linear interpolation: `a` at `t = 0`, `b` at `t = 1`.
public func blend<T: FloatingPoint>(_ a: T, _ b: T, _ t: T) -> T {
    a + (b - a) * t
}

/// Linear interpolation between vectors: `a` at `t = 0`, `b` at `t = 1`.
public func blend<V: SIMD>(_ a: V, _ b: V, _ t: V.Scalar) -> V where V.Scalar: FloatingPoint {
    a + (b - a) * t
}

// MARK: - Selection

/**
 * Quickselect: reorder `a` so that `a[k]` holds the element that would be there if `a` were sorted,
 * with everything before it no greater and everything after it no smaller. Average O(n). Falls back
 * to sorting what's left if partitioning goes badly, so the worst case is O(n log n).
 */
private func select<E>(_ a: inout [E], _ k: Int, by less: (E, E) throws -> Bool) rethrows -> E {
    var lo = 0, hi = a.count - 1
    var budget = 2 * (Int.bitWidth - a.count.leadingZeroBitCount) + 4
    while lo < hi {
        if budget == 0 {
            try a[lo ... hi].sort(by: less)
            return a[k]
        }
        budget -= 1
        // median of three as pivot, which also handles already-sorted input well
        let mid = lo + (hi - lo) / 2
        if try less(a[mid], a[lo]) { a.swapAt(mid, lo) }
        if try less(a[hi], a[lo]) { a.swapAt(hi, lo) }
        if try less(a[hi], a[mid]) { a.swapAt(hi, mid) }
        let pivot = a[mid]
        var i = lo, j = hi
        while i <= j {
            while try less(a[i], pivot) { i += 1 }
            while try less(pivot, a[j]) { j -= 1 }
            if i <= j {
                a.swapAt(i, j)
                i += 1
                j -= 1
            }
        }
        // now a[lo...j] <= pivot, a[i...hi] >= pivot, and anything between equals pivot
        if k <= j {
            hi = j
        } else if k >= i {
            lo = i
        } else {
            return a[k]
        }
    }
    return a[k]
}

extension Collection {
    /// The element at zero-based position `n` in sorted order, found in average O(n) without sorting.
    /// Nil if `n` is out of range.
    public func nthSmallest(_ n: Int, by areInIncreasingOrder: (Element, Element) throws -> Bool) rethrows -> Element? {
        guard n >= 0 && n < count else { return nil }
        var a = Array(self)
        return try select(&a, n, by: areInIncreasingOrder)
    }
}

extension Collection where Element: Comparable {
    /// The element at zero-based position `n` in sorted order, found in average O(n) without sorting.
    /// Nil if `n` is out of range.
    public func nthSmallest(_ n: Int) -> Element? {
        nthSmallest(n, by: <)
    }

    /// The element nearest to fraction `q` of the way through the sorted order: 0 is the minimum, 1 the
    /// maximum, and 0.8 the value that 80% of the elements are no greater than. Nil if empty.
    public func quantile(_ q: Double) -> Element? {
        precondition(q >= 0 && q <= 1, "quantile must be in 0...1")
        guard !isEmpty else { return nil }
        return nthSmallest(Int((Double(count - 1) * q).rounded()))
    }
}

extension Collection where Element: FloatingPoint {
    /// The middle value, or the mean of the two middle values for an even count. Nil if empty.
    /// NaNs give an unspecified result.
    public func median() -> Element? {
        guard !isEmpty else { return nil }
        var a = Array(self)
        let half = a.count / 2
        let upper = select(&a, half, by: <)
        if a.count % 2 == 1 { return upper }
        // select leaves everything before `half` no greater, so the lower middle is their maximum
        return (a[0 ..< half].max()! + upper) / 2
    }
}
