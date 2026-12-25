/**
 * Plain-text output helpers for debugging and reports, without Foundation: fixed-decimal numbers,
 * aligned columns, text histograms and tree diagrams.
 */

// MARK: - Numbers

extension BinaryFloatingPoint {
    /// Fixed-point text with exactly `decimals` digits after the point: `3.14159.formatted(decimals: 2) == "3.14"`.
    public func formatted(decimals: Int) -> String {
        precondition(decimals >= 0, "decimals can't be negative")
        let value = Double(self)
        guard value.isFinite else { return "\(value)" }
        var scale = 1.0
        for _ in 0 ..< decimals { scale *= 10 }
        let scaled = (abs(value) * scale).rounded()
        // past this Int64 can't hold it exactly
        guard scaled < 9e15 else { return "\(value)" }
        let n = Int64(scaled)
        let unit = Int64(scale)
        var text = (value < 0 && n != 0 ? "-" : "") + String(n / unit)
        if decimals > 0 {
            let fraction = String(n % unit)
            text += "." + String(repeating: "0", count: decimals - fraction.count) + fraction
        }
        return text
    }

    /// The fewest decimals, up to `max`, that show this value without losing digits at `max` decimals.
    public func decimalsNeeded(max: Int = 6) -> Int {
        let value = Double(self)
        guard value.isFinite else { return 0 }
        var scale = 1.0
        for _ in 0 ..< max { scale *= 10 }
        let scaled = (abs(value) * scale).rounded()
        guard scaled < 9e15 else { return 0 }
        var n = Int64(scaled)
        var decimals = max
        while decimals > 0 && n % 10 == 0 {
            n /= 10
            decimals -= 1
        }
        return decimals
    }
}

/// Numbers as text with a shared number of decimals, right-aligned so the points line up. With no
/// `decimals`, uses the fewest that show every value (up to `maxDecimals`).
public func alignedNumbers<T: BinaryFloatingPoint>(_ values: [T], decimals: Int? = nil, maxDecimals: Int = 6) -> [String] {
    let d = decimals ?? values.map { $0.decimalsNeeded(max: maxDecimals) }.max() ?? 0
    return values.map { $0.formatted(decimals: d) }.aligned()
}

// MARK: - Columns

extension String {
    /// Padded with spaces to at least `length` characters, in front (right-aligned) or behind.
    public func padded(to length: Int, leading: Bool = true) -> String {
        let pad = String(repeating: " ", count: Swift.max(0, length - count))
        return leading ? pad + self : self + pad
    }
}

extension Array where Element == String {
    /// Every string padded to the longest, right-aligned by default.
    public func aligned(right: Bool = true) -> [String] {
        let width = map(\.count).max() ?? 0
        return map { $0.padded(to: width, leading: right) }
    }

    /// Columns of lines placed side by side. Each column is padded to its widest line, and shorter
    /// columns are filled out with blank lines.
    public static func sideBySide(_ columns: [[String]], separator: String = " ") -> [String] {
        let height = columns.map(\.count).max() ?? 0
        let padded = columns.map { column in
            (column + Array(repeating: "", count: height - column.count)).aligned(right: false)
        }
        return (0 ..< height).map { row in
            padded.map { $0[row] }.joined(separator: separator)
        }
    }
}

// MARK: - Histogram

/**
 * Counts of samples by bin, printed as rows of bars. Integer samples each get their own bin; real
 * samples go in bins of `binWidth` centred on its multiples. Bins between the lowest and highest are
 * printed even when empty, so gaps show.
 *
 *     let h = Histogram.distribution(of: samples)
 *     print(h)
 *     // -1.0: ***** 5
 *     // -0.5: ************ 12
 *     //  0.0: ...
 */
public struct Histogram: Sendable, CustomStringConvertible {
    /// Sample count for each bin index.
    public private(set) var counts: [Int: Int] = [:]
    /// Width of each bin, or nil for one bin per integer.
    public let binWidth: Double?
    /// The longest bar, in characters. Longer bars are scaled down to fit.
    public var barWidth = 60

    /// One bin per integer.
    public init() {
        binWidth = nil
    }

    public init(binWidth: Double) {
        precondition(binWidth > 0, "binWidth must be positive")
        self.binWidth = binWidth
    }

    public init<S: Sequence>(_ samples: S) where S.Element: BinaryInteger {
        self.init()
        for s in samples { add(Int(s)) }
    }

    /**
     * A histogram of `data` with bins of a round width (1, 2 or 5 times a power of ten) chosen to give
     * about `bins` of them across its range.
     */
    public static func distribution<S: Sequence>(of data: S, bins: Int = 25) -> Histogram where S.Element: BinaryFloatingPoint {
        let values = data.map { Double($0) }
        guard let lo = values.min(), let hi = values.max() else { return Histogram(binWidth: 1) }
        let range = hi > lo ? hi - lo : Swift.max(abs(lo), 1)
        var h = Histogram(binWidth: niceWidth(range: range, bins: bins))
        h.add(contentsOf: values)
        return h
    }

    /// 1, 2 or 5 times a power of ten, giving the bin count nearest to `bins`.
    private static func niceWidth(range: Double, bins: Int) -> Double {
        let target = range / Double(Swift.max(bins, 1))
        // largest power of ten not above the target width
        let p = maths.pow(10, maths.floor(maths.log10(target)))
        return [p, 2 * p, 5 * p, 10 * p].min { abs(range / $0 - Double(bins)) < abs(range / $1 - Double(bins)) }!
    }

    public mutating func add(_ sample: Int) {
        if binWidth != nil {
            add(Double(sample))
        } else {
            counts[sample, default: 0] += 1
        }
    }

    public mutating func add<T: BinaryFloatingPoint>(_ sample: T) {
        let bin = Int((Double(sample) / (binWidth ?? 1)).rounded())
        counts[bin, default: 0] += 1
    }

    public mutating func add<S: Sequence>(contentsOf samples: S) where S.Element: BinaryFloatingPoint {
        for s in samples { add(s) }
    }

    public var total: Int { counts.values.reduce(0, +) }

    /// The centre value of each bin, from lowest to highest, with its count.
    public var bins: [(value: Double, count: Int)] {
        guard let lo = counts.keys.min(), let hi = counts.keys.max() else { return [] }
        return (lo ... hi).map { (value: Double($0) * (binWidth ?? 1), count: counts[$0] ?? 0) }
    }

    public var lines: [String] {
        let rows = bins
        guard !rows.isEmpty else { return [] }
        let labels: [String]
        if let binWidth {
            labels = alignedNumbers(rows.map(\.value), decimals: binWidth.decimalsNeeded())
        } else {
            labels = rows.map { String(Int($0.value)) }.aligned()
        }
        let maxCount = rows.map(\.count).max() ?? 0
        let scale = maxCount > barWidth ? Double(barWidth) / Double(maxCount) : 1
        return zip(labels, rows).map { label, row in
            guard row.count > 0 else { return label + ":" }
            let stars = Swift.max(1, Int(Double(row.count) * scale))
            return label + ": " + String(repeating: "*", count: stars) + " \(row.count)"
        }
    }

    public var description: String { lines.joined(separator: "\n") }
}

// MARK: - Trees

/// Something that can print itself as a tree diagram with `treeDescription`.
public protocol TreeDescribable {
    var treeLabel: String { get }
    var treeChildren: [any TreeDescribable] { get }
}

extension TreeDescribable {
    public var treeDescription: String {
        LCommon.treeDescription(self as any TreeDescribable, label: \.treeLabel, children: \.treeChildren)
    }
}

/**
 * A tree diagram of any structure, given how to label a node and find its children:
 *
 *     root
 *     +-- bob
 *     |   +-- bobsub1
 *     |   +-- bobsub2
 *     +-- ted
 *         +-- tedsub1
 */
public func treeDescription<T>(_ root: T, label: (T) -> String, children: (T) -> [T]) -> String {
    var lines: [String] = []
    func walk(_ node: T, _ first: String, _ rest: String) {
        lines.append(first + label(node))
        let kids = children(node)
        for (i, child) in kids.enumerated() {
            walk(child, rest + "+-- ", rest + (i == kids.count - 1 ? "    " : "|   "))
        }
    }
    walk(root, "", "")
    return lines.joined(separator: "\n")
}
