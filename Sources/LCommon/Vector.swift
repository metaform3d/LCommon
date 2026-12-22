// The general vector helpers (length, dot, cross, normalized...) are in CommonCore.

extension SIMD3 where Scalar: BinaryFloatingPoint {
    public var maxAxis: Axis3D { Axis3D(rawValue: argmax)! }
    public var minAxis: Axis3D { Axis3D(rawValue: argmin)! }
}

public struct Unit2: Sendable {
    public let v: SIMD2<Float>

    public var x: Float { v.x }
    public var y: Float { v.y }

    public init(axis: Int) {
        switch axis {
        case 0:
            self.v = .init(1, 0)
        case 1:
            self.v = .init(0, 1)
        default:
            fatalError()
        }
    }

    public init(rawVector: SIMD2<Float>) {
        self.v = rawVector
    }

    public init?(_ vec: SIMD2<Float>) {
        guard let n = vec.normalized() else { return nil }
        self.v = n
    }

    public func dot(_ x: SIMD2<Float>) -> Float {
        v.dot(x)
    }

    static prefix func -(val: Unit2) -> Unit2 {
        .init(rawVector: -val.v)
    }

    public static var i: Unit2 { .init(axis: 0) }
    public static var j: Unit2 { .init(axis: 1) }
}

public struct Unit3: Sendable {
    public let v: SIMD3<Float>

    public var x: Float { v.x }
    public var y: Float { v.y }
    public var z: Float { v.z }

    public init(axis: Int) {
        switch axis {
        case 0:
            self.v = .init(1, 0, 0)
        case 1:
            self.v = .init(0, 1, 0)
        case 2:
            self.v = .init(0, 0, 1)
        default:
            fatalError()
        }
    }

    public init(rawVector: SIMD3<Float>) {
        self.v = rawVector
    }

    public init?(_ vec: SIMD3<Float>) {
        guard let n = vec.normalized() else { return nil }
        self.v = n
    }

    public func dot(_ x: SIMD3<Float>) -> Float {
        v.dot(x)
    }

    public func dot(_ x: Self) -> Float {
        v.dot(x.v)
    }

    public func cross(_ x: SIMD3<Float>) -> SIMD3<Float> {
        v.cross(x)
    }

    public func cross(_ x: Self) -> SIMD3<Float> {
        v.cross(x.v)
    }

    static prefix func -(val: Unit3) -> Unit3 {
        .init(rawVector: -val.v)
    }

    public static var i: Unit3 { .init(axis: 0) }
    public static var j: Unit3 { .init(axis: 1) }
    public static var k: Unit3 { .init(axis: 2) }
}

public func numericPrecision(_ value: Float) -> Float {
    let p = abs(value) * 1e-5
    return max(p, 1e-10)
}

extension Float {
    public func lerp(to: Self, _ t: Float) -> Self {
        self + (to - self) * t
    }

    public func closelyApproximates(_ other: Self) -> Bool {
        abs(self - other) < max(numericPrecision(self), numericPrecision(other))
    }
}

extension SIMD2 where Scalar == Float {
    public func closelyApproximates(_ other: Self) -> Bool {
        x.closelyApproximates(other.x) && y.closelyApproximates(other.y)
    }
}

extension SIMD3 where Scalar == Float {
    public func closelyApproximates(_ other: Self) -> Bool {
        x.closelyApproximates(other.x) && y.closelyApproximates(other.y) && z.closelyApproximates(other.z)
    }
}

public struct FlatSpace: Sendable {
    public let flatAxis: Axis3D
    public let ix: Int
    public let iy: Int

    public init(_ flat: Axis3D) {
        self.flatAxis = flat
        let ortho = flat.orthogonal
        self.ix = ortho.0
        self.iy = ortho.1
    }

    public init(normal: SIMD3<Float>) {
        self.init(normal.maxAxis)
    }

    public func project(_ pos: SIMD3<Float>) -> SIMD2<Float> {
        .init(x: pos[ix], y: pos[iy])
    }

    public func insideConvex(_ pt3: SIMD3<Float>, points: some Collection<SIMD3<Float>>) -> Bool {
        insideConvex(project(pt3), points: points)
    }

    public func insideConvex(_ pt2: SIMD2<Float>, points: some Collection<SIMD3<Float>>) -> Bool {
        points.lazy.map(project).isInsideConvex(pt2)
    }

    public func winding(points: some Collection<SIMD3<Float>>) -> Float {
        points.lazy.map(project).winding()
    }
}

public class ConvexTester {
    private struct Established {
        let crossNegative: Bool
        let a0: SIMD2<Float> // first edge
        let a1: SIMD2<Float>
        let b0: SIMD2<Float> // last edge
        let b1: SIMD2<Float>

        static func initial3(p0: SIMD3<Float>, p1: SIMD3<Float>, p2: SIMD3<Float>) -> (FlatSpace, Established) {
            let normal = (p0 - p1).cross(p2 - p1)
            let axis = FlatSpace(normal: normal)
            let state = Established.initial(p0: axis.project(p0), p1: axis.project(p1), p2: axis.project(p2))
            return (axis, state)
        }

        static func initial(p0: SIMD2<Float>, p1: SIMD2<Float>, p2: SIMD2<Float>) -> Established {
            let v0 = p1 - p0
            let v1 = p2 - p1
            let neg = v0.cross(v1) < 0
            return .init(crossNegative: neg, a0: p0, a1: p1, b0: p1, b1: p2)
        }

        func test(newPoint: SIMD2<Float>) -> Bool {
            let a = a1 - a0
            let b = b1 - b0
            let c = a0 - b1
            let bx = newPoint - b1
            let ax = a0 - newPoint
            let n1 = b.cross(bx) < 0
            let n2 = ax.cross(a) < 0
            let n3 = c.cross(ax) < 0
            return n1 == crossNegative && n2 == crossNegative && n3 == crossNegative
        }

        func adding(_ point: SIMD2<Float>, atEnd: Bool) -> State {
            guard test(newPoint: point) else { return .concave }
            if atEnd {
                return .valid(.init(crossNegative: crossNegative,
                                    a0: a0, a1: a1, b0: b1, b1: point))
            } else {
                return .valid(.init(crossNegative: crossNegative,
                                    a0: point, a1: a0, b0: b0, b1: b1))
            }
        }
    }

    private enum State {
        case empty
        case one3(SIMD3<Float>)
        case two3(SIMD3<Float>, SIMD3<Float>)
        case one2(SIMD2<Float>)
        case two2(SIMD2<Float>, SIMD2<Float>)
        case valid(Established)
        case concave
    }

    public private(set) var axis: FlatSpace?
    private var state = State.empty

    public init() {
    }

    public init(axis: FlatSpace) {
        self.axis = axis
    }

    public var isConvex: Bool {
        switch state {
        case .concave: false
        default: true
        }
    }

    @discardableResult
    public func addPoint(_ point: SIMD2<Float>, atEnd: Bool = true) -> Bool {
        switch state {
        case .empty:
            state = .one2(point)
        case .one2(let p0):
            if atEnd {
                state = .two2(p0, point)
            } else {
                state = .two2(point, p0)
            }
        case .two2(let p0, let p1):
            if atEnd {
                state = .valid(.initial(p0: p0, p1: p1, p2: point))
            } else {
                state = .valid(.initial(p0: point, p1: p0, p2: p1))
            }
        case .valid(let build):
            state = build.adding(point, atEnd: atEnd)
        case .concave:
            break
        default:
            fatalError()
        }
        return isConvex
    }

    @discardableResult
    public func addPoint(_ point: SIMD3<Float>, atEnd: Bool = true) -> Bool {
        switch state {
        case .empty:
            state = .one3(point)
        case .one3(let p0):
            if atEnd {
                state = .two3(p0, point)
            } else {
                state = .two3(point, p0)
            }
        case .two3(let p0, let p1):
            if atEnd {
                let (a, s) = Established.initial3(p0: p0, p1: p1, p2: point)
                axis = a
                state = .valid(s)
            } else {
                let (a, s) = Established.initial3(p0: point, p1: p0, p2: p1)
                axis = a
                state = .valid(s)
            }
        case .valid(let build):
            guard let axis else { fatalError() }
            state = build.adding(axis.project(point), atEnd: atEnd)
        case .concave:
            break
        default:
            fatalError()
        }
        return isConvex
    }

    internal static func test(sign: Bool, newPoint: SIMD2<Float>,
                     firstEdge: (SIMD2<Float>, SIMD2<Float>),
                     lastEdge: (SIMD2<Float>, SIMD2<Float>)) -> Bool
    {
        let est = Established(crossNegative: sign, a0: firstEdge.0, a1: firstEdge.1,
                              b0: lastEdge.0, b1: lastEdge.1)
        return est.test(newPoint: newPoint)
    }
}

public class PointMerge {
    public enum Method: Sendable {
        case none
        case inferredPrecision
    }
    public let original: [SIMD3<Float>]
    public let minPos: SIMD3<Float>
    public let maxPos: SIMD3<Float>
    public let scale: Float

    public init(original: [SIMD3<Float>], method: Method) {
        self.original = original
        var lo = SIMD3<Float>(repeating: .infinity)
        var hi = SIMD3<Float>(repeating: -.infinity)
        for pos in original {
            lo = lo.elementwiseMin(pos)
            hi = hi.elementwiseMax(pos)
        }
        self.minPos = lo
        self.maxPos = hi
        self.scale = numericPrecision((hi - lo).maxReduce) * 1.5

        mergeDuplicates(method != .none)
    }

    private var cells: [SIMD3<Int>: [Int]] = [:]
    private var uniquePositions: [SIMD3<Float>] = []
    private var originalToUnique: [Int: Int] = [:]

    private func noMerging() {
        uniquePositions = original
        for i in 0 ..< original.count {
            originalToUnique[i] = i
        }
    }

    private func populateCells() {
        for (index, pos) in original.enumerated() {
            let key = pos.quantize(at: scale)
            cells[key, default: []].append(index)
        }
    }

    private func nearby(_ base: SIMD3<Int>) -> [Int] {
        var result: [Int] = []
        for x in (base.x - 1)...(base.x + 1) {
            for y in (base.y - 1)...(base.y + 1) {
                for z in (base.z - 1)...(base.z + 1) {
                    if let list = cells[[x, y, z]] {
                        result.append(contentsOf: list)
                    }
                }
            }
        }
        return result
    }

    private var aliases: Set<Ref.Edge>  = []

    private func generateAliases() {
        for base in cells.keys {
            guard let local = cells[base] else { fatalError() }
            let region = nearby(base)
            for idx in local {
                let idxPos = original[idx]
                for iother in region where iother != idx {
                    if idxPos.closelyApproximates(original[iother]) {
                        aliases.insert(.init(a: idx, b: iother))
                    }
                }
            }
        }
    }

    private func computeMerge() {
        guard !aliases.isEmpty else {
            noMerging()
            return
        }

        // takes us from point index to all indices that it might merge to
        var mergeMap: [Int: Set<Int>] = [:]
        for alias in aliases {
            assert(alias.a != alias.b)
            mergeMap[alias.a, default: []].insert(alias.b)
            mergeMap[alias.b, default: []].insert(alias.a)
        }
        var lastSize = 0
        while true {
            for idx in mergeMap.keys {
                let expand = mergeMap[idx]!.flatMap { mergeMap[$0] ?? [] }
                mergeMap[idx] = Set(expand).subtracting([idx])
            }
            let newSize = mergeMap.values.reduce(0) { $0 + $1.count }
            if newSize == lastSize { break }
            lastSize = newSize
        }

        // going in order, replace each point with the smallest index point that's close enough
        for idx in 0 ..< original.count {
            var replace: Int?
            if let mergeTo = mergeMap[idx] {
                let pos = original[idx]
                replace = mergeTo.sorted().first(where: { pos.closelyApproximates(original[$0]) })
            }
            if let replace, replace < uniquePositions.count {
                originalToUnique[idx] = replace
            } else {
                originalToUnique[idx] = uniquePositions.count
                uniquePositions.append(original[idx])
            }
        }
    }

    private func mergeDuplicates(_ forReal: Bool) {
        if !forReal {
            noMerging()
            return
        }
        populateCells()
        generateAliases()
        computeMerge()
    }

    public struct MergeResults: Sendable {
        public let uniquePositions: [SIMD3<Float>]
        public let originalToUnique: [Int: Int]
    }

    public var result: MergeResults {
        .init(uniquePositions: uniquePositions, originalToUnique: originalToUnique)
    }
}

extension Array where Element == SIMD3<Float> {

    public func mergeRedundant(_ method: PointMerge.Method) -> PointMerge.MergeResults {
        let merge = PointMerge(original: self, method: method)
        return merge.result
    }
}

extension Optional {

    public var unwrapedString: String {
        map { "\($0)" } ?? "nil"
    }
}
