import Testing
@testable import LCommon

@Suite struct MathUtilitiesTests {
    @Test func clamping() {
        #expect(5.clamped(to: 0 ... 3) == 3)
        #expect((-1).clamped(to: 0 ... 3) == 0)
        #expect(2.5.clamped(to: 0 ... 3) == 2.5)
        #expect("m".clamped(to: "a" ... "f") == "f")
    }

    @Test func wrappingFloats() {
        #expect(370.0.wrapped(into: 0 ..< 360) == 10)
        #expect((-10.0).wrapped(into: 0 ..< 360) == 350)
        #expect(720.0.wrapped(into: 0 ..< 360) == 0)
        #expect(5.0.wrapped(into: -1 ..< 1) == -1)
        #expect(0.5.wrapped(into: 0 ..< 1) == 0.5)
        // a tiny negative would round up to the excluded upper bound
        let w = (-1e-20).wrapped(into: 0.0 ..< 1)
        #expect(w >= 0 && w < 1)
    }

    @Test func wrappingIntegers() {
        #expect((-1).wrapped(into: 0 ..< 10) == 9)
        #expect(23.wrapped(into: 0 ..< 10) == 3)
        #expect((-10).wrapped(into: 0 ..< 10) == 0)
        #expect(0.wrapped(into: 5 ..< 8) == 6)
        #expect(UInt8(200).wrapped(into: 0 ..< 7) == 4)
    }

    @Test func blending() {
        #expect(blend(2.0, 4.0, 0.25) == 2.5)
        #expect(blend(Float(1), 3, 1) == 3)
        #expect(blend(Vec2(0, 10), Vec2(10, 20), 0.5) == Vec2(5, 15))
    }

    @Test(arguments: [1, 2, 3, 10, 101, 1000])
    func nthSmallestMatchesSort(count: Int) {
        let random = Random(seed: UInt64(count))
        // few distinct values so there are plenty of duplicates
        let values = (0 ..< count).map { _ in random.integer(count / 3 + 1) }
        let sorted = values.sorted()
        for n in Set([0, count / 2, count - 1, random.integer(count)]) {
            #expect(values.nthSmallest(n) == sorted[n])
        }
        #expect(values.nthSmallest(count) == nil)
        #expect(values.nthSmallest(-1) == nil)
    }

    @Test func nthSmallestAwkwardInputs() {
        let ascending = Array(0 ..< 5000)
        #expect(ascending.nthSmallest(1234) == 1234)
        #expect(ascending.reversed().nthSmallest(1234) == 1234)
        #expect(Array(repeating: 7, count: 1000).nthSmallest(500) == 7)
        // organ pipe: up then down
        let pipe = Array(0 ..< 2000) + Array((0 ..< 2000).reversed())
        #expect(pipe.nthSmallest(2001) == 1000)
        // custom ordering
        #expect(["ccc", "a", "bb"].nthSmallest(0) { $0.count > $1.count } == "ccc")
    }

    @Test func quantiles() {
        let values = Array(0 ... 100)
        #expect(values.quantile(0) == 0)
        #expect(values.quantile(1) == 100)
        #expect(values.quantile(0.8) == 80)
        #expect([Int]().quantile(0.5) == nil)
    }

    @Test func medians() {
        #expect([3.0, 1, 2].median() == 2)
        #expect([4.0, 1, 3, 2].median() == 2.5)
        #expect([5.0].median() == 5)
        #expect([Double]().median() == nil)
        let random = Random(seed: 6)
        let values = (0 ..< 1000).map { _ in Double(random.centered()) }
        let sorted = values.sorted()
        #expect(values.median() == (sorted[499] + sorted[500]) / 2)
    }
}

@Suite struct TextFormattingTests {
    @Test func fixedDecimals() {
        #expect(3.14159.formatted(decimals: 2) == "3.14")
        #expect(2.5.formatted(decimals: 0) == "3")
        #expect((-1.005).formatted(decimals: 1) == "-1.0")
        #expect((-0.001).formatted(decimals: 2) == "0.00")
        #expect(0.05.formatted(decimals: 3) == "0.050")
        #expect(Float(12).formatted(decimals: 1) == "12.0")
        #expect(Double.infinity.formatted(decimals: 2) == "inf")
    }

    @Test func decimals() {
        #expect(3.0.decimalsNeeded() == 0)
        #expect(0.25.decimalsNeeded() == 2)
        #expect(0.1.decimalsNeeded() == 1)
        #expect((1.0 / 3).decimalsNeeded(max: 4) == 4)
    }

    @Test func columns() {
        #expect(alignedNumbers([1, 2.5, -10]) == ["  1.0", "  2.5", "-10.0"])
        #expect(alignedNumbers([1.0, 2], decimals: 2) == ["1.00", "2.00"])
        #expect("ab".padded(to: 4) == "  ab")
        #expect("ab".padded(to: 4, leading: false) == "ab  ")
        #expect("abcdef".padded(to: 4) == "abcdef")
        #expect(["a", "bbb"].aligned(right: false) == ["a  ", "bbb"])
        #expect([String].sideBySide([["a", "bb"], ["1", "2", "3"]], separator: "|") == ["a |1", "bb|2", "  |3"])
    }

    @Test func integerHistogram() {
        let h = Histogram([1, 1, 3, -1])
        #expect(h.total == 4)
        #expect(h.lines == ["-1: * 1", " 0:", " 1: ** 2", " 2:", " 3: * 1"])
    }

    @Test func barsScaleToWidth() {
        var h = Histogram()
        for _ in 0 ..< 200 { h.add(0) }
        h.add(1)
        h.barWidth = 20
        #expect(h.lines == ["0: \(String(repeating: "*", count: 20)) 200", "1: * 1"])
    }

    @Test func distributionPicksRoundBins() {
        let random = Random(seed: 3)
        let samples = (0 ..< 1000).map { _ in random.uniform() }
        let h = Histogram.distribution(of: samples, bins: 10)
        #expect(h.binWidth == 0.1)
        #expect(h.total == 1000)
        #expect(h.lines.first!.hasPrefix("0.0: "))
        #expect(h.lines.last!.hasPrefix("1.0: "))

        let wide = Histogram.distribution(of: [0.0, 3000], bins: 25)
        #expect(wide.binWidth == 100)
        let single = Histogram.distribution(of: [2.0, 2, 2])
        #expect(single.lines.count == 1)
        #expect(Histogram.distribution(of: [Double]()).lines.isEmpty)
    }

    struct Node: TreeDescribable {
        var name: String
        var kids: [Node] = []
        var treeLabel: String { name }
        var treeChildren: [any TreeDescribable] { kids }
    }

    @Test func trees() {
        let tree = Node(name: "root", kids: [
            Node(name: "bob", kids: [Node(name: "bobsub1"), Node(name: "bobsub2")]),
            Node(name: "ted", kids: [Node(name: "tedsub1")]),
        ])
        #expect(tree.treeDescription == """
            root
            +-- bob
            |   +-- bobsub1
            |   +-- bobsub2
            +-- ted
                +-- tedsub1
            """)
        // the closure form works on any structure
        #expect(treeDescription(
            3, 
            label: { "n\($0)" }, 
            children: { $0 > 1 ? [$0 - 1] : [] }
        ) == "n3\n+-- n2\n    +-- n1")
    }
}
