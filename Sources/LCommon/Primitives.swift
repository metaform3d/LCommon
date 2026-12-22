
public enum Axis2D: Int, CustomStringConvertible, Sendable {
    case x = 0
    case y = 1

    public var opposite: Axis2D {
        .init(rawValue: 1 - rawValue)!
    }

    public func comp<T: SIMDScalar>(_ vec: SIMD2<T>) -> T {
        vec[self.rawValue]
    }

    public func vector<T: SIMDScalar>(scale: T) -> SIMD2<T> {
        var result: SIMD2<T> = .zero
        result[rawValue] = scale
        return result
    }

    public var description: String {
        switch self {
        case .x: "X"
        case .y: "Y"
        }
    }
}

public extension Axis2D {

    init<T>(longAxis: SIMD2<T>) where T: BinaryFloatingPoint {
        self = longAxis.x.magnitude > longAxis.y.magnitude ? .x : .y
    }

    init<T>(shortAxis: SIMD2<T>) where T: BinaryFloatingPoint {
        self = shortAxis.x.magnitude > shortAxis.y.magnitude ? .y : .x
    }
}

public enum Axis3D: Int, CustomStringConvertible, Sendable {
    case x = 0
    case y = 1
    case z = 2

    public func comp<T: SIMDScalar>(_ vec: SIMD3<T>) -> T {
        vec[self.rawValue]
    }

    public var orthogonal: (Int, Int) {
        switch self {
        case .x: (1, 2)
        case .y: (2, 0)
        case .z: (0, 1)
        }
    }

    public func shuffle<T>(_ v0: T, _ v1: T, _ v2: T) -> (x: T, y: T, z: T) {
        switch self {
        case .x:
            return (x: v0, y: v1, z: v2)
        case .y:
            return (x: v2, y: v0, z: v1)
        case .z:
            return (x: v1, y: v2, z: v0)
        }
    }

    public func project<T: SIMDScalar>(_ vec: SIMD3<T>) -> SIMD2<T> {
        let plane = orthogonal
        return .init(vec[plane.0], vec[plane.1])
    }

    public func vector<T: SIMDScalar>(_ v0: T, _ v1: T, _ v2: T) -> SIMD3<T> {
        let tuple = shuffle(v0, v1, v2)
        return .init(x: tuple.x, y: tuple.y, z: tuple.z)
    }

    public func vector<T: SIMDScalar>(scale: T) -> SIMD3<T> {
        var result: SIMD3<T> = .zero
        result[rawValue] = scale
        return result
    }

    public func lift<T: SIMDScalar>(_ pt2: SIMD2<T>, into vec: SIMD3<T> = SIMD3<T>.zero) -> SIMD3<T> {
        vector(vec[rawValue], pt2[0], pt2[1])
    }

    public var description: String {
        switch self {
        case .x: "X"
        case .y: "Y"
        case .z: "Z"
        }
    }
}

public struct Box<Vector> where Vector: SIMD, Vector.Scalar: BinaryFloatingPoint {
    public let min: Vector
    public let max: Vector

    public init(min: Vector, max: Vector) {
        self.min = min
        self.max = max
    }

    public var size: Vector { max - min }

    public var center: Vector { (max + min) / 2 }

    public func padded(_ tol: Vector.Scalar) -> Self {
        .init(min: min - tol, max: max + tol)
    }

    public func overlaps(_ other: Self) -> Bool {
        for i in min.indices {
            if min[i] > other.max[i] || max[i] < other.min[i] {
                return false
            }
        }
        return true
    }

    public func range(_ index: Int) -> Range<Vector.Scalar> {
        min[index] ..< max[index]
    }

    public var maxMagnitude: Vector.Scalar {
        Swift.max(max.max().magnitude, min.min().magnitude)
    }

    public static var empty: Self { .init(min: .init(repeating: .infinity), max: .init(repeating: -.infinity)) }
}

public extension Box {
    init(size: Vector, center: Vector) {
        self.min = center - size / 2
        self.max = center + size / 2
    }
}

public extension Box where Vector == SIMD2<Float> {

    var isEmpty: Bool { min.x > max.x || min.y > max.y }

    var nonZero: Bool { min.x < max.x || min.y < max.y }

    var corners: [Vector] {[
        [min.x, min.y],
        [min.x, max.y],
        [max.x, min.y],
        [max.x, max.y],
    ]}

    func expanded(for point: Vector) -> Self {
        .init(min: min.elementwiseMin(point), max: max.elementwiseMax(point))
    }

    func expanded(for box: Self) -> Self {
        .init(min: min.elementwiseMin(box.min), max: max.elementwiseMax(box.max))
    }

    init(p0: Vector, p1: Vector) {
        self.min = p0.elementwiseMin(p1)
        self.max = p0.elementwiseMax(p1)
    }

    init(fitting points: any Sequence<Vector>) {
        var box = Self.empty
        for point in points {
            box = box.expanded(for: point)
        }
        self = box
    }
}

public extension Box where Vector == SIMD3<Float> {

    var isEmpty: Bool { min.x > max.x || min.y > max.y || min.z > max.z }

    var nonZero: Bool { min.x < max.x || min.y < max.y || min.z < max.z }

    var corners: [Vector] {[
        [min.x, min.y, min.z],
        [max.x, min.y, min.z],
        [min.x, max.y, min.z],
        [max.x, max.y, min.z],
        [min.x, min.y, max.z],
        [max.x, min.y, max.z],
        [min.x, max.y, max.z],
        [max.x, max.y, max.z],
    ]}

    func expanded(for point: Vector) -> Self {
        .init(min: min.elementwiseMin(point), max: max.elementwiseMax(point))
    }

    func expanded(for box: Self) -> Self {
        .init(min: min.elementwiseMin(box.min), max: max.elementwiseMax(box.max))
    }

    init(p0: Vector, p1: Vector) {
        self.min = p0.elementwiseMin(p1)
        self.max = p0.elementwiseMax(p1)
    }

    init(fitting points: any Sequence<Vector>) {
        var box = Self.empty
        for point in points {
            box = box.expanded(for: point)
        }
        self = box
    }

    var flatSpace: FlatSpace {
        .init(size.minAxis)
    }
}

public typealias Box2 = Box<SIMD2<Float>>
public typealias Box3 = Box<SIMD3<Float>>

public enum Ref: Sendable {

    public struct Edge: Hashable, Comparable, Equatable, ExpressibleByArrayLiteral, CustomStringConvertible, Sendable {
        public let a: Int
        public let b: Int

        public init(a: Int, b: Int) {
            self.a = a 
            self.b = b
        }

        public init(arrayLiteral elements: Int...) {
            precondition(elements.count == 2)
            self.init(a: elements[0], b: elements[1])
        }

        public var canonical: Edge {
            if a < b { return self }
            return Edge(a: b, b: a)
        }

        public func hash(into hasher: inout Hasher) {
            let can = canonical
            hasher.combine(can.a)
            hasher.combine(can.b)
        }

        public static func < (lhs: Edge, rhs: Edge) -> Bool {
            let lcan = lhs.canonical
            let rcan = rhs.canonical
            if lcan.a != rcan.a {
                return lcan.a < rcan.a
            }
            return lcan.b < rcan.b
        }

        public static func == (lhs: Edge, rhs: Edge) -> Bool {
            let lcan = lhs.canonical
            let rcan = rhs.canonical
            return (lcan.a, lcan.b) == (rcan.a, rcan.b)
        }

        public func sign(_ other: Edge) -> Int {
            if a == other.a && b == other.b {
                return 1
            }
            if a == other.b && b == other.a {
                return -1
            }
            return 0
        }

        public func contains(_ p: Int) -> Bool {
            a == p || b == p
        }

        public var flipped: Self {
            .init(a: b, b: a)
        }

        public var directed: DirectedEdge {
            .init(a: a, b: b)
        }

        public static func makeLoop(_ points: some Collection<Int>) -> [Edge] {
            points.loopPairsMap(Edge.init)
        }

        public var description: String { "(\(a)-\(b))"}
    }

    public struct DirectedEdge: Hashable, Comparable, Equatable, CustomStringConvertible, Sendable {
        public let a: Int
        public let b: Int

        public init(a: Int, b: Int) {
            self.a = a 
            self.b = b
        }

        public static func < (lhs: DirectedEdge, rhs: DirectedEdge) -> Bool {
            if lhs.a != rhs.a {
                return lhs.a < rhs.a
            }
            return lhs.b < rhs.b
        }

        public var reversed: Self {
            .init(a: b, b: a)
        }

        public var bidirectional: Edge {
            .init(a: a, b: b)
        }

        public var description: String { "[\(a)-\(b)>"}
    }

    public struct Triangle: Hashable, Comparable, Equatable, CustomStringConvertible, Triangular, Sendable {
        public let a: Int
        public let b: Int
        public let c: Int

        public init(a: Int, b: Int, c:Int) {
            self.a = a 
            self.b = b
            self.c = c
        }

        public var canonical: Triangle {
            if a < b && a < c {
                return self
            }
            if b < a && b < c {
                return .init(a: b, b: c, c: a)
            }
            assert(c < a && c < b)
            return .init(a: c, b: a, c: b)
        }

        public func hash(into hasher: inout Hasher) {
            let can = canonical
            hasher.combine(can.a)
            hasher.combine(can.b)
            hasher.combine(can.c)
        }

        public static func < (lhs: Triangle, rhs: Triangle) -> Bool {
            let lcan = lhs.canonical
            let rcan = rhs.canonical
            if lcan.a != rcan.a {
                return lcan.a < rcan.a
            }
            if lcan.b != rcan.b {
                return lcan.b < rcan.b
            }
            return lcan.c < rcan.c
        }

        public static func == (lhs: Triangle, rhs: Triangle) -> Bool {
            let lcan = lhs.canonical
            let rcan = rhs.canonical
            return (lcan.a, lcan.b, lcan.c) == (rcan.a, rcan.b, rcan.c)
        }

        public func edge(_ index: Int) -> Edge {
            switch index {
            case 0: .init(a: a, b: b)
            case 1: .init(a: b, b: c)
            case 2: .init(a: c, b: a)
            default: fatalError()
            }
        }

        public func thirdPoint(_ i0: Int, _ i1: Int) -> Int? {
            if i0 == a && i1 == b { return c }
            if i0 == b && i1 == c { return a }
            if i0 == c && i1 == a { return b }
            return nil
        }

        public var flipped: Self {
            .init(a: c, b: b, c: a)
        }

        public var description: String { "(\(a),\(b),\(c))"}

        public var edges: some Sequence<Edge> {
            IndexBasedSequence { index in
                guard index < 3 else { return nil }
                return self.edge(index)
            }
        }

        public var directedEdges: some Sequence<DirectedEdge> {
            IndexBasedSequence { index in
                guard index < 3 else { return nil }
                return self.edge(index).directed
            }
        }

        public struct ArrayIterator: IteratorProtocol {
            public let triangles: [Int]
            public var offset = 0

            public mutating func next() -> Triangle? {
                guard offset < triangles.count else { return nil }
                defer { offset += 3 }
                return .init(
                    a: triangles[offset + 0],
                    b: triangles[offset + 1],
                    c: triangles[offset + 2]
                )
            }
        }
    }
}

extension Array where Element == Ref.Triangle {

    /// Computes the Voronoi tessellation from any Delaunay triangulation (2D or 3D).
    /// - Returns: An array where `result[i]` contains the CCW-ordered array of triangle
    ///   indices that form the Voronoi cell for vertex `i`. Handles open boundaries.
    public func delaunayToVoronoi() -> [[Int]] {
        var edgeToTriangle = [Ref.DirectedEdge: Int]()
        var vertexToOutgoing = [Int: [Int]]()
        var maxVertex = -1

        for (tIdx, t) in self.enumerated() {
            for edge in t.directedEdges {
                assert(edgeToTriangle[edge] == nil)
                edgeToTriangle[edge] = tIdx
                vertexToOutgoing[edge.a, default: []].append(edge.b)
                maxVertex = Swift.max(maxVertex, edge.a, edge.b)
            }
        }

        guard maxVertex >= 0 else { return [] }
        var voronoiCells = [[Int]](repeating: [], count: maxVertex + 1)

        for v in 0...maxVertex {
            guard let outgoing = vertexToOutgoing[v], !outgoing.isEmpty else { continue }

            // Find the start of the fan.
            // If `v` is on the boundary, there will be an outgoing edge (v, u)
            // where the incoming edge (u, v) is NOT part of any triangle.
            var startU = outgoing[0]
            for u in outgoing {
                if edgeToTriangle[Ref.DirectedEdge(a: u, b: v)] == nil {
                    startU = u
                    break
                }
            }

            var cell = [Int]()
            var currentU = startU

            // Walk counter-clockwise around `v`
            while true {
                let edge = Ref.DirectedEdge(a: v, b: currentU)
                guard let tIdx = edgeToTriangle[edge] else {
                    // We reached a boundary (open edge), so the fan is complete
                    break
                }

                assert(!cell.contains(tIdx))
                cell.append(tIdx)

                let t = self[tIdx]
                guard let w = t.thirdPoint(v, currentU) else { break }

                currentU = w

                // If we looped all the way around back to the start, it's a closed cell
                if currentU == startU { break }
            }

            voronoiCells[v] = cell
        }

        return voronoiCells
    }
}

public struct Edge2: Sendable {
    public let a: SIMD2<Float>
    public let b: SIMD2<Float>

    public init(a: SIMD2<Float>, b: SIMD2<Float>) {
        self.a = a
        self.b = b
    }
}

public struct Edge3: Sendable {
    public let a: SIMD3<Float>
    public let b: SIMD3<Float>

    public init(a: SIMD3<Float>, b: SIMD3<Float>) {
        self.a = a
        self.b = b
    }
}

public struct Triangle2: Triangular, Sendable {
    public let a: SIMD2<Float>
    public let b: SIMD2<Float>
    public let c: SIMD2<Float>

    public init(a: SIMD2<Float>, b: SIMD2<Float>, c: SIMD2<Float>) {
        self.a = a
        self.b = b
        self.c = c
    }
}

public struct Triangle3: Triangular, Sendable {
    public let a: SIMD3<Float>
    public let b: SIMD3<Float>
    public let c: SIMD3<Float>

    public init(a: SIMD3<Float>, b: SIMD3<Float>, c: SIMD3<Float>) {
        self.a = a
        self.b = b
        self.c = c
    }

    public var normal: Unit3? {
        .init((b - a).cross(c - a))
    }
    
    public var circumcenter: SIMD3<Float> {
        let e1 = b - a
        let e2 = c - a

        let n = e1.cross(e2)
        let nLenSq = n.lengthSquared

        guard nLenSq > 0.000001 else {
            return (a + b + c) / 3.0 // Fallback to centroid
        }

        let e1LenSq = e1.lengthSquared
        let e2LenSq = e2.lengthSquared
        let inner = (e2LenSq * e1) - (e1LenSq * e2)
        let toCenter = n.cross(inner) / (2.0 * nLenSq)
        return a + toCenter
    }
}

extension Triangle2 {

    public init<C>(
        ref: Ref.Triangle,
        points: C
    ) where C: Collection, C.Element == SIMD2<Float>, C.Index == Int {
        self.init(a: points[ref.a], b: points[ref.b], c: points[ref.c])
    }
}

extension Triangle3 {

    public init<C>(
        ref: Ref.Triangle,
        points: C
    ) where C: Collection, C.Element == SIMD3<Float>, C.Index == Int {
        self.init(a: points[ref.a], b: points[ref.b], c: points[ref.c])
    }
}

public struct Plane: Sendable {
    public let normal: Unit3
    public let distance: Float

    public init(normal: Unit3, distance: Float) {
        self.normal = normal
        self.distance = distance
    }

    public init(normal: Unit3, p0: SIMD3<Float>) {
        self.normal = normal
        self.distance = -normal.dot(p0)
    }

    public init?(a: SIMD3<Float>, b: SIMD3<Float>, c: SIMD3<Float>) {
        guard let norm = Unit3((b - a).cross(c - a)) else { return nil }
        self.init(normal: norm, p0: a)
    }

    public func distance(to point: SIMD3<Float>) -> Float {
        normal.dot(point) + distance
    }

    public struct PointPreflight: Sendable {
        public let position: SIMD3<Float>
        public let distance: Float
        public let side: Trinary
    }

    public func preflight(pos: SIMD3<Float>, tolerance: Float) -> PointPreflight {
        let dist = distance(to: pos)
        return .init(
            position: pos,
            distance: dist,
            side: .init(sign: dist, tolerance: tolerance)
        )
    }

    public func intersectEdge(p0: PointPreflight, p1: PointPreflight) -> SIMD3<Float>? {
        guard p0.side != p1.side else { return nil }
        if p0.side == .none { return p0.position }
        if p1.side == .none { return p1.position }
        let f = p0.distance / (p0.distance - p1.distance)
        return p0.position.lerp(to: p1.position, f)
    }

    public struct EdgeRange: CustomStringConvertible, Sendable {
        public let exact: Float
        public let radius: Float
        public let near0: Bool
        public let near1: Bool

        public var description: String {
            switch (near0, near1) {
            case (true, true):
                "both"
            case (true, false):
                "start(+/-\(radius))"
            case (false, true):
                "end(+/-\(radius))"
            case (false, false):
                "\(exact)(+/-\(radius))"
            }
        }
    }

    public func intersectEdge(p0: SIMD3<Float>, p1: SIMD3<Float>, tol: Float) -> EdgeRange? {
        let dist0 = distance(to: p0)
        let dist1 = distance(to: p1)
        let near0 = abs(dist0) < tol
        let near1 = abs(dist1) < tol
        if near0 && near1 {
            return .init(exact: -1, radius: 0.5, near0: true, near1: true)
        }

        let vector = p1 - p0
        let length = vector.length
        guard length > tol else { return nil }
        let cos = normal.dot(vector) / length
        let radius = tol / abs(cos)
        func endpoint(_ val: Float, adist: Float, is0: Bool) -> EdgeRange {
            .init(exact: val, radius: radius * adist / tol, near0: is0, near1: !is0)
        }
        if near0 {
            return endpoint(0, adist: abs(dist0), is0: true)
        }
        if near1 {
            return endpoint(1, adist: abs(dist1), is0: false)
        }
        guard dist0.sign != dist1.sign else { return nil }

        let f0 = dist0 / (dist0 - dist1)
        return .init(exact: f0, radius: radius, near0: false, near1: false)
    }

    public init?(fitting points: [SIMD3<Float>]) {
        guard !points.isEmpty else { return nil }

        let centroid = points.average
        var xx: Float = 0, xy: Float = 0, xz: Float = 0
        var yy: Float = 0, yz: Float = 0, zz: Float = 0
        for p in points {
            let d = p - centroid
            xx += d.x * d.x
            xy += d.x * d.y
            xz += d.x * d.z
            yy += d.y * d.y
            yz += d.y * d.z
            zz += d.z * d.z
        }

        let detX = yy * zz - yz * yz
        let detY = xx * zz - xz * xz
        let detZ = xx * yy - xy * xy
        let dirX = SIMD3<Float>(detX, xz * yz - xy * zz, xy * yz - xz * yy)
        let dirY = SIMD3<Float>(xz * yz - xy * zz, detY, xy * xz - yz * xx)
        let dirZ = SIMD3<Float>(xy * yz - xz * yy, xy * xz - yz * xx, detZ)

        let options = [(dirX, dirX.length), (dirY, dirY.length), (dirZ, dirZ.length)]
        guard let best = options.findBest(quality: \.1), let norm = Unit3(best.0) else { return nil }

        // sign of the normal is arbitrary
        self.init(normal: norm, p0: centroid)
    }
}

public struct HalfPlane: Sendable {
    public let normal: SIMD2<Float>
    public let bias: Float

    public init?(p0: SIMD2<Float>, p1: SIMD2<Float>) {
        let vec = p0 - p1
        guard let unit = vec.normalized() else { return nil }
        self.normal = unit.counterclockwise90
        self.bias = p0.dot(normal)
    }

    public func sign(_ p: SIMD2<Float>) -> Int {
        let b = p.dot(normal)
        if b.closelyApproximates(bias) {
            return 0
        }
        return b < bias ? -1 : 1
    }
}

extension Ref.Edge {

    public static func findAllChains(edges: Set<Ref.Edge>, startHint: Int? = nil) -> [[Int]] {
        var connection: [Int: Set<Int>] = [:]
        for edge in edges {
            connection[edge.a, default: []].insert(edge.b)
            connection[edge.b, default: []].insert(edge.a)
        }

        func allChains(start: Int, pool: Set<Int>) -> [[Int]] {
            guard let connected = connection[start] else { fatalError("\(start) invalid point") }
            let next = pool.intersection(connected)
            guard !next.isEmpty else { return [[start]] }
            let subPool = pool.subtracting([start])
            let subChains = next.flatMap { allChains(start: $0, pool: subPool) }
            return subChains.map { sub in
                var res = sub
                res.append(start)
                return res
            }
        }

        var hint = startHint
        func nextStart() -> Int? {
            if let res = hint {
                hint = nil
                return res
            }
            return pool.first
        }

        var pool = Set(connection.keys)
        var result: [[Int]] = []
        while let p0 = nextStart() {
            for chain in allChains(start: p0, pool: pool) {
                result.append(chain)
            }
            pool.remove(p0)
            for var burn in connection[p0] ?? [] {
                guard pool.contains(burn) else { continue }
                while let pN = connection[burn].map({ pool.intersection($0) }), pN.count == 1 {
                    pool.remove(burn)
                    burn = pN.first!
                }
            }
        }
        return result
    }
}

public struct Contour: Sendable {
    public let point: [Int: SIMD2<Float>]
    public let directionalEdge: [Int: [Int]]
    public let cw: Bool

    public init(point: [Int: SIMD2<Float>], directionalEdge: [Int: [Int]], clockwise: Bool) {
        self.point = point
        self.directionalEdge = directionalEdge
        self.cw = clockwise
    }

    public init(polygon: [Int], cuts: [Ref.Edge], pos: (Int) -> SIMD3<Float>) {
        let points3 = polygon.map(pos)
        let axis = Box3(fitting: points3).flatSpace
        var indices = polygon
        for idx in cuts.flatMap({ [$0.a, $0.b] }) {
            if !indices.contains(idx) {
                indices.append(idx)
            }
        }
        let points: [Int: SIMD2<Float>] =
            .init(uniqueKeysWithValues: indices.map { ($0, axis.project(pos($0))) })

        var dEdge: [Int: [Int]] = [:]
        func addEdge(_ a: Int, _ b: Int) {
            var list = dEdge[a, default: []]
            assert(!list.contains(b))
            list.append(b)
            dEdge[a] = list
        }
        for (a, b) in polygon.loopPairs {
            addEdge(a, b)
        }
        for cut in cuts {
            addEdge(cut.a, cut.b)
            addEdge(cut.b, cut.a)
        }
        let cw = axis.winding(points: points3) < 0
        self.init(point: points, directionalEdge: dEdge, clockwise: cw)
    }

    public func pos(_ i: Int) -> SIMD2<Float> {
        point[i]!
    }

    public func spin() -> [[Int]] {
        var result: [[Int]] = []
        var edges = directionalEdge
        let sign: Float = cw ? 1 : -1
        while true {
            guard let start = edges.first(where: { $0.value.count == 1 }) else { break }
            var i0 = start.key
            var i1 = start.value[0]
            var loop = [i0, i1]
            edges[i0] = []
            while true {
                let p0 = pos(i0)
                let p1 = pos(i1)
                let vec0 = (p1 - p0).normalized()!
                var find = BestOfMany<Int, Float>()
                for iNext in edges[i1]! {
                    guard iNext != i0 else { continue }
                    let vec1 = (pos(iNext) - p1).normalized()!
                    let sin = vec0.cross(vec1)
                    let cos = vec0.dot(vec1)
                    find.add(iNext, cost: sign * maths.atan2(sin, cos))
                }
                guard let i2 = find.best else { fatalError() }
                edges[i1]?.removeAll(where: { $0 == i2 })
                if i2 == loop[0] {
                    break
                }

                loop.append(i2)
                i0 = i1
                i1 = i2
            }
            result.append(loop)
        }
        return result
    }

    public func makeConvex(list: [Int]) -> [[Int]] {
        guard list.count > 3 else { return [list] }
        let figure = list.map(pos)
        let indirect = figure.decomposeConvexSubloops(clockwise: cw)
        return indirect.map { sublist in sublist.map { list[$0] }}
    }

    public func spinConvex() -> [[Int]] {
        let loops = spin()
        return loops.flatMap(makeConvex)
    }
}

extension Box: Sendable where Vector: Sendable {}
