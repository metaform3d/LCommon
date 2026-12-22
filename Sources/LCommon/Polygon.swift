
extension Collection where Index == Int {

    public func loopClamp(_ index: Int) -> Int {
        (index + count) % count
    }

    public func loopNext(_ index: Int) -> Int {
        (index + 1) % count
    }

    public func loopPrev(_ index: Int) -> Int {
        (index + count - 1) % count
    }

    public func loopElt(_ index: Int) -> Element {
        self[index % count]
    }

    public func loopNextElt(_ index: Int) -> Element {
        self[loopNext(index)]
    }

    public func loopPrevElt(_ index: Int) -> Element {
        self[loopPrev(index)]
    }

    public func loopCorner(_ index: Int) -> Ref.Triangle {
        .init(a: loopPrev(index), b: index, c: loopNext(index))
    }
}

public struct PairLoopGenerator<Source: Sequence>: Sequence {
    public struct Iterator: IteratorProtocol {
        fileprivate var source: Source.Iterator
        fileprivate var firstElement: Source.Element?
        fileprivate var lastElement: Source.Element?
        fileprivate var more = true

        public mutating func next() -> (Source.Element, Source.Element)? {
            guard more else { return nil }
            guard let elt = source.next() else {
                more = false
                guard let firstElement, let lastElement else { return nil }
                return (lastElement, firstElement)
            }
            if firstElement == nil {
                firstElement = elt
                lastElement = source.next()
                guard let firstElement, let lastElement else { return nil }
                return (firstElement, lastElement)
            }
            let result = lastElement.map { ($0, elt) }
            lastElement = elt
            return result
        }
    }

    fileprivate let source: Source

    public func makeIterator() -> Iterator {
        Iterator(source: source.makeIterator())
    }
}

public struct CornerLoopGenerator<Source: Sequence>: Sequence {
    public struct Iterator: IteratorProtocol {
        fileprivate var source: Source.Iterator
        fileprivate var e0: Source.Element?
        fileprivate var e1: Source.Element?
        fileprivate var prev: (Source.Element, Source.Element)?

        public mutating func next() -> Triplet<Source.Element>? {
            switch (e0, e1, prev) {
            case (nil, nil, nil):
                guard
                    let a0 = source.next(),
                    let a1 = source.next(),
                    let a2 = source.next()
                else { return nil }
                e0 = a0
                e1 = a1
                prev = (a1, a2)
                return .init(a: a0, b: a1, c: a2)
            case (.some(let a0), .some, .some(let p)):
                if let elt = source.next() {
                    prev = (p.1, elt)
                    return .init(a: p.0, b: p.1, c: elt)
                }
                e0 = nil
                prev = (p.1, a0)
                return .init(a: p.0, b: p.1, c: a0)
            case (nil, .some(let a1), .some(let p)):
                e1 = nil
                return .init(a: p.0, b: p.1, c: a1)
            default:
                assert(e0 == nil && e1 == nil && prev != nil)
                return nil
            }
        }
    }

    fileprivate let source: Source

    public func makeIterator() -> Iterator {
        Iterator(source: source.makeIterator())
    }
}

extension Sequence {

    public var loopPairs: PairLoopGenerator<Self> {
        PairLoopGenerator(source: self)
    }

    public var loopPairsArray: [(Element, Element)] {
        Array(loopPairs)
    }

    public func loopPairsMap<T>(_ transform: (Element, Element) -> T) -> [T] {
        loopPairs.map { (e1, e2) in transform(e1, e2) }
    }

    public var loopCorners: CornerLoopGenerator<Self> {
        CornerLoopGenerator(source: self)
    }
}

extension Collection where Element == SIMD2<Float> {

    public func winding() -> Float {
        var sum: Float = 0
        for (a, b) in loopPairs {
            sum += a.x * b.y - a.y * b.x
        }
        return sum
    }

    public func isInsideConvex(_ x: Self.Element) -> Bool {
        var reduced: Set<FloatingPointSign> = []
        for (a, b) in loopPairs {
            let v1 = b - a
            let v2 = x - a
            reduced.insert(v1.cross(v2).sign)
        }
        return reduced.count == 1
    }

    public var average: Element {
        reduce(.zero, +) / Float(count)
    }
}

extension Collection where Element == SIMD3<Float> {

    public var average: Element {
        reduce(.zero, +) / Float(count)
    }

    public func newellNormal() -> Unit3? {
        guard count >= 3 else { return nil }
        let sum: SIMD3<Float> = loopPairs.reduce(.zero) { sum, pair in sum + pair.0.cross(pair.1) }
        return .init(sum)
    }

    public func newellPlane() -> Plane? {
        guard let norm = newellNormal() else { return nil }
        return .init(normal: norm, p0: average)
    }
}

extension Collection where Element == SIMD2<Float>, Index == Int {

    public func decomposeConvexSubloops(clockwise: Bool? = nil) -> [[Int]] {
        let cw = clockwise ?? (winding() < 0)
        func verifyTriangle(a: Int, b: Int, c: Int) -> Bool {
            let triangle = [self[a], self[b], self[c]]
            let localCW = triangle.winding() < 0
            guard cw == localCW else { return false }
            let testPoints = (0 ..< count).lazy.filter({ $0 != a && $0 != b && $0 != c }).map { self[$0] }
            return testPoints.allSatisfy { !triangle.isInsideConvex($0) }
        }

        var fullLoop = Array(0 ..< count)
        var result: [[Int]] = []
        while true {
            guard fullLoop.count > 3 else {
                if fullLoop.count == 3 {
                    result.append(fullLoop)
                }
                break
            }

            var partialLoop: [Int] = []
            func verifyPartialTriangle(a: Int, b: Int, c: Int) -> Bool {
                verifyTriangle(a: fullLoop[a], b: fullLoop[b], c: fullLoop[c])
            }
            for b in 0 ..< fullLoop.count {
                let a = fullLoop.loopPrev(b)
                let c = fullLoop.loopNext(b)
                if verifyPartialTriangle(a: a, b: b, c: c) {
                    partialLoop = [a, b, c]
                    break
                }
            }

            guard partialLoop.count == 3 else { fatalError("No possible starting corner") }
            func isConvex(_ newPoint: Int) -> Bool {
                let n = partialLoop.count
                let a0 = fullLoop[partialLoop[0]]
                let a1 = fullLoop[partialLoop[1]]
                let b0 = fullLoop[partialLoop[n - 2]]
                let b1 = fullLoop[partialLoop[n - 1]]
                return ConvexTester.test(sign: cw, newPoint: self[fullLoop[newPoint]],
                                         firstEdge: (self[a0], self[a1]), lastEdge: (self[b0], self[b1]))
            }

            while true {
                let n = partialLoop.count
                if n < fullLoop.count {
                    let first = partialLoop[0]
                    let last = partialLoop[n - 1]
                    let forward = fullLoop.loopNext(last)
                    if isConvex(forward) && verifyPartialTriangle(a: first, b: last, c: forward) {
                        partialLoop.append(forward)
                        continue
                    }
                    let backward = fullLoop.loopPrev(first)
                    if isConvex(backward) && verifyPartialTriangle(a: backward, b: first, c: last) {
                        partialLoop.insert(backward, at: 0)
                        continue
                    }
                }
                result.append(partialLoop.map { fullLoop[$0] })
                let removal = partialLoop[1 ..< n - 1]
                for i in removal.sorted().reversed() {
                    fullLoop.remove(at: i)
                }
                break
            }
        }
        return result
    }
}

// MARK: Straight Skeleton Fragments

public protocol PolygonVector: SIMD where Scalar == Float {
    var length: Scalar { get }
    func dot(_ other: Self) -> Scalar
}

// `length` and `dot` come from the SIMD2/SIMD3 extensions in Vector.swift.
extension SIMD2: PolygonVector where Scalar == Float {}
extension SIMD3: PolygonVector where Scalar == Float {}

public struct InsetCorner<Vec: PolygonVector> {
    public let pos: Vec
    public let v: Vec

    public init(pos: Vec, v: Vec) {
        self.pos = pos
        self.v = v
    }
}

extension Collection where Index == Int {

    /// Computes minimum offset before a corner vertex collapses
    public func firstCollapseOffset<Vec: PolygonVector>() -> Float?
        where Element == InsetCorner<Vec>
    {
        guard count > 2 else { return nil }
        var minOffset: Float = .infinity

        for (a, b) in loopPairs {
            let edge = b.pos - a.pos
            let len = edge.length
            guard len > 0 else { continue }

            let edgeDir = edge / len
            let deltaL = (b.v - a.v).dot(edgeDir)
            if deltaL < -1e-5 {
                let collapseOffset = -len / deltaL
                if collapseOffset < minOffset {
                    minOffset = collapseOffset
                }
            }
        }
        return minOffset == .infinity ? nil : minOffset
    }

    /// Computes the minimum offset before a vertex crashes into a non-adjacent edge (Split Event).
    public func firstSplitOffset<Vec: PolygonVector>() -> Float?
        where Element == InsetCorner<Vec>
    {
        let n = count
        guard n > 3 else { return nil }

        var minSplitOffset: Float = .infinity

        for i in 0..<n {
            let P = self[i] // The moving vertex

            for j in 0..<n {
                let jNext = (j + 1) % n
                if i == j || i == jNext { continue }

                let A = self[j]
                let B = self[jNext]

                let e0 = B.pos - A.pos
                let e0_dot_e0 = e0.dot(e0)
                guard e0_dot_e0 > 1e-8 else { continue }

                let w0 = P.pos - A.pos
                let deltaV = P.v - A.v

                let w_perp = w0 - e0 * (w0.dot(e0) / e0_dot_e0)
                let v_perp = deltaV - e0 * (deltaV.dot(e0) / e0_dot_e0)

                let v_perp_sq = v_perp.dot(v_perp)
                guard v_perp_sq > 1e-8 else { continue }

                let t = -w_perp.dot(v_perp) / v_perp_sq

                if t > 1e-5 && t < minSplitOffset {

                    let p_t = P.pos + P.v * t
                    let a_t = A.pos + A.v * t
                    let b_t = B.pos + B.v * t

                    let e_t = b_t - a_t
                    let w_t = p_t - a_t

                    let e_t_sq = e_t.dot(e_t)
                    guard e_t_sq > 1e-8 else { continue }

                    let u = w_t.dot(e_t) / e_t_sq
                    let closestPoint = a_t + e_t * u
                    let distVec = p_t - closestPoint

                    if distVec.dot(distVec) < 1e-4 {
                        if u > 1e-4 && u < (1.0 - 1e-4) {
                            minSplitOffset = t
                        }
                    }
                }
            }
        }

        return minSplitOffset == .infinity ? nil : minSplitOffset
    }

    public func insetPolygon<Vec: PolygonVector>(_ offset: Float) -> [Vec]
        where Element == InsetCorner<Vec>
    {
        map { $0.pos + $0.v * offset }
    }
}

extension Collection where Element == SIMD2<Float> {

    public func insetCorners() -> [InsetCorner<SIMD2<Float>>] {
        guard count > 2 else { return [] }

        var result: [InsetCorner<SIMD2<Float>>] = []
        result.reserveCapacity(count)
        let isCCW = winding() > 0

        for corner in loopCorners {
            let e1 = corner.b - corner.a
            let e2 = corner.c - corner.b

            let len1 = e1.length
            let len2 = e2.length
            guard len1 > 0, len2 > 0 else {
                result.append(.init(pos: corner.b, v: .zero))
                continue
            }

            let n1: SIMD2<Float>
            let n2: SIMD2<Float>
            if isCCW {
                n1 = SIMD2<Float>(-e1.y, e1.x) / len1
                n2 = SIMD2<Float>(-e2.y, e2.x) / len2
            } else {
                n1 = SIMD2<Float>(e1.y, -e1.x) / len1
                n2 = SIMD2<Float>(e2.y, -e2.x) / len2
            }

            let dot = n1.dot(n2)
            let v = (n1 + n2) / Swift.max(1.0 + dot, 1e-5)
            result.append(.init(pos: corner.b, v: v))
        }
        result.insert(result.removeLast(), at: 0)  // loopCorners starts at vertex 1; realign to vertex 0
        return result
    }

    public func simpleInset(offset: Float) -> [SIMD2<Float>] {
        let corners = insetCorners()
        return corners.insetPolygon(offset)
    }
}

extension Collection where Element == SIMD3<Float> {

    public func insetCorners(customNormal: Unit3? = nil) -> [InsetCorner<SIMD3<Float>>] {
        guard count > 2, let windingUnit = newellNormal() else { return [] }

        var up = windingUnit.v
        if let custom = customNormal {
            up = custom.dot(windingUnit) < 0 ? -custom.v : custom.v
        }

        var result: [InsetCorner<SIMD3<Float>>] = []
        result.reserveCapacity(count)
        for corner in loopCorners {
            let e1 = corner.b - corner.a
            let e2 = corner.c - corner.b

            let len1 = e1.length
            let len2 = e2.length
            guard len1 > 0, len2 > 0 else {
                result.append(.init(pos: corner.b, v: .zero))
                continue
            }

            let n1 = up.cross(e1 / len1)
            let n2 = up.cross(e2 / len2)
            let dot = n1.dot(n2)
            let v = (n1 + n2) / Swift.max(1.0 + dot, 1e-5)
            result.append(.init(pos: corner.b, v: v))
        }
        result.insert(result.removeLast(), at: 0)  // loopCorners starts at vertex 1; realign to vertex 0
        return result
    }

    public func simpleInset(offset: Float) -> [SIMD3<Float>] {
        let corners = insetCorners()
        return corners.insetPolygon(offset)
    }
}

extension PairLoopGenerator: Sendable where Source: Sendable {}

extension CornerLoopGenerator: Sendable where Source: Sendable {}

extension InsetCorner: Sendable where Vec: Sendable {}
