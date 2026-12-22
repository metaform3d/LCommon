
public enum BufferType: CaseIterable, Sendable {
    case position
    case normal
    case texture

    public var dimension: Int {
        switch self {
        case .texture: return 2
        default: return 3
        }
    }
}

public protocol MeshAttributeElement {
    func lerp(to: Self, _ t: Float) -> Self
    func closelyApproximates(_ other: Self) -> Bool
    static var zero: Self { get }
}

extension Float: MeshAttributeElement { }
extension SIMD2: MeshAttributeElement where SIMD2.Scalar == Float { }
extension SIMD3: MeshAttributeElement where SIMD3.Scalar == Float { }

public protocol MeshGeometryProviding {
    var pointCount: Int { get }
    func getBuffer<E: MeshAttributeElement>(type: BufferType, _ elementType: E.Type) -> [E]?
    func enumeratePolygons(topology: Bool, _ closure: (any Collection<Int>) -> Void)
}

public protocol BufferScheme {
    associatedtype Element: MeshAttributeElement
    static var type: BufferType { get }
}

extension BufferType {
    public struct Position: BufferScheme, Sendable {
        public init() {}
        public typealias Element = SIMD3<Float>
        public static var type: BufferType { .position }
    }
    public struct Normal: BufferScheme, Sendable {
        public init() {}
        public typealias Element = SIMD3<Float>
        public static var type: BufferType { .normal }
    }
    public struct Texture: BufferScheme, Sendable {
        public init() {}
        public typealias Element = SIMD2<Float>
        public static var type: BufferType { .texture }
    }
}

extension BufferScheme where Self == BufferType.Position {
    public static var position: BufferType.Position { BufferType.Position() }
}
extension BufferScheme where Self == BufferType.Normal {
    public static var normal: BufferType.Normal { BufferType.Normal() }
}
extension BufferScheme where Self == BufferType.Texture {
    public static var texture: BufferType.Texture { BufferType.Texture() }
}

extension MeshGeometryProviding {

    public func enumeratePolygons(_ closure: (any Collection<Int>) -> Void) {
        enumeratePolygons(topology: false, closure)
    }

    public func buffer<S: BufferScheme>(_: S) -> [S.Element]? {
        getBuffer(type: S.type, S.Element.self)
    }

    public var bounds: Box3 {
        guard let pnt = buffer(.position) else { fatalError() }
        return .init(fitting: pnt)
    }
}

public struct EmptyMesh: MeshGeometryProviding, Sendable {
    public let pointCount = 0

    public init() {}

    public func getBuffer<E>(type: BufferType, _ elementType: E.Type) -> [E]? where E : MeshAttributeElement {
        type == .position ? [] : nil
    }

    public func enumeratePolygons(topology: Bool, _ closure: (any Collection<Int>) -> Void) {
    }
}

extension MeshGeometryProviding {

    public var dbMeshInfo: String {
        guard let pnt = buffer(.position) else { return "invalid" }
        var count = 0
        enumeratePolygons { _ in count += 1 }
        let bounds = Box3(fitting: pnt)
        return """
            points: \(pnt.count)
            polygons: \(count)
            min: \(bounds.min)
            max: \(bounds.max)
            """
    }
}

public struct RemapPointsMesh: MeshGeometryProviding {
    public let source: MeshGeometryProviding
    public let remap: ([SIMD3<Float>]) -> [SIMD3<Float>]

    public init(source: MeshGeometryProviding, remap: @escaping ([SIMD3<Float>]) -> [SIMD3<Float>]) {
        self.source = source
        self.remap = remap
    }

    public var pointCount: Int { return source.pointCount }

    public func getBuffer<E: MeshAttributeElement>(type: BufferType, _ elementType: E.Type) -> [E]? {
        switch type {
        case .position:
            guard let buf = source.getBuffer(type: type, SIMD3<Float>.self) else { return nil }
            return remap(buf) as? [E]
        default:
            return source.getBuffer(type: type, E.self)
        }
    }

    public func enumeratePolygons(topology: Bool, _ closure: (any Collection<Int>) -> Void) {
        source.enumeratePolygons(topology: topology, closure)
    }
}

extension MeshGeometryProviding {
    public func translated(by offset: SIMD3<Float>) -> some MeshGeometryProviding {
        RemapPointsMesh(source: self) { array in
            array.map { $0 + offset }
        }
    }

    public func rotated(by quat: Quat) -> some MeshGeometryProviding {
        RemapPointsMesh(source: self) { array in
            array.map { quat.act($0) }
        }
    }

    public func scaled(by scale: Float) -> some MeshGeometryProviding {
        RemapPointsMesh(source: self) { array in
            array.map { $0 * scale }
        }
    }

    public func scaled(by scale: SIMD3<Float>) -> some MeshGeometryProviding {
        RemapPointsMesh(source: self) { array in
            array.map { $0 * scale }
        }
    }
}

public struct CombinedMeshes: MeshGeometryProviding {
    public let meshes: [MeshGeometryProviding]

    public init(meshes: [MeshGeometryProviding]) {
        self.meshes = meshes
    }

    public var pointCount: Int { meshes.reduce(0) { $0 + $1.pointCount } }

    public func getBuffer<E>(type: BufferType, _ elementType: E.Type) -> [E]? where E : MeshAttributeElement {
        var result: [E] = []
        for mesh in meshes {
            guard let buffer = mesh.getBuffer(type: type, elementType) else { return nil }
            result.append(contentsOf: buffer)
        }
        return result
    }
    
    public func enumeratePolygons(topology: Bool, _ closure: (any Collection<Int>) -> Void) {
        var base = 0
        for mesh in meshes {
            mesh.enumeratePolygons(topology: topology) { poly in
                closure(poly.map { $0 + base })
            }
            base += mesh.pointCount
        }
    }
}

extension Array where Element == any MeshGeometryProviding {

    public func combined() -> any MeshGeometryProviding {
        CombinedMeshes(meshes: self)
    }
}

public struct GeneralStoredMesh: MeshGeometryProviding, Sendable {
    public var points: [SIMD3<Float>]
    public var polyCounts: [Int]
    public var polygons: [Int]
    public var topologyPolygons: [Int]?
    public var textureUVs: [SIMD2<Float>]?
    public var normals: [SIMD3<Float>]?

    public init(
        points: [SIMD3<Float>],
        polyCounts: [Int],
        polygons: [Int],
        topologyPolygons: [Int]? = nil,
        textureUVs: [SIMD2<Float>]? = nil,
        normals: [SIMD3<Float>]? = nil
    ) {
        self.points = points
        self.polyCounts = polyCounts
        self.polygons = polygons
        self.topologyPolygons = topologyPolygons
        self.textureUVs = textureUVs
        self.normals = normals
    }

    public var pointCount: Int { return points.count }

    public func getBuffer<E>(type: BufferType, _ elementType: E.Type) -> [E]? where E : MeshAttributeElement {
        switch type {
        case .position:
            return points as? [E]
        case .normal:
            return normals as? [E]
        case .texture:
            return textureUVs as? [E]
        }
    }

    public func enumeratePolygons(topology: Bool, _ closure: (any Collection<Int>) -> Void) {
        let polys = topology ? (topologyPolygons ?? polygons) : polygons
        var base = 0
        for count in polyCounts {
            let next = base + count
            closure(polys[base ..< next])
            base = next
        }
    }
}

public struct QuadMesh: MeshGeometryProviding, Sendable {
    public var points: [SIMD3<Float>]
    public var textureUVs: [SIMD2<Float>]?
    public var quads: [Int]

    public init(points: [SIMD3<Float>], textureUVs: [SIMD2<Float>]? = nil, quads: [Int]) {
        self.points = points
        self.textureUVs = textureUVs
        self.quads = quads
    }
    
    public var pointCount: Int { return points.count }
    
    public func getBuffer<E: MeshAttributeElement>(type: BufferType, _ elementType: E.Type) -> [E]? {
        if case .texture = type, let uvs = textureUVs {
            return uvs as? [E]
        }
        guard case .position = type else { return nil }
        return points as? [E]
    }
    
    public func enumeratePolygons(topology: Bool, _ closure: (any Collection<Int>) -> Void) {
        for i in stride(from: 0, to: quads.count, by: 4) {
            closure(quads[i ..< i + 4])
        }
    }
}

extension QuadMesh {

    public init() {
        self.points = []
        self.textureUVs = nil
        self.quads = []
    }

    public mutating func append(_ other: QuadMesh) {
        if points.isEmpty && textureUVs == nil && other.textureUVs != nil {
            textureUVs = []
        }
        quads.append(contentsOf: other.quads.map { $0 + points.count })
        points.append(contentsOf: other.points)
        if let theseUVs = textureUVs, let otherUVs = other.textureUVs {
            textureUVs = theseUVs + otherUVs
            assert(points.count == textureUVs?.count)
        } else {
            assert(textureUVs == other.textureUVs)
        }
    }
    
    public init(rowStep: SIMD3<Float>, colStep: SIMD3<Float>, rows: Int, cols: Int, base: SIMD3<Float> = SIMD3<Float>(), flip: Bool = false, uvs: Bool = false)
    {
        var points: [SIMD3<Float>] = []
        for ix in 0 ... rows {
            for iy in 0 ... cols {
                let pos = rowStep * Float(ix) + colStep * Float(iy)
                points.append(pos + base)
            }
        }

        var quads: [Int] = []
        for row in 0 ..< rows {
            let b0 = (cols + 1) * row
            let b1 = (cols + 1) * (row + 1)
            for elt in 0 ..< cols {
                if flip {
                    quads.append(b0 + elt)
                    quads.append(b1 + elt)
                    quads.append(b1 + elt + 1)
                    quads.append(b0 + elt + 1)
                } else {
                    quads.append(b0 + elt)
                    quads.append(b0 + elt + 1)
                    quads.append(b1 + elt + 1)
                    quads.append(b1 + elt)
                }
            }
        }
        self.points = points
        self.quads = quads
        
        if uvs {
            var grid: [SIMD2<Float>] = []
            for ix in 0 ... rows {
                for iy in 0 ... cols {
                    grid.append(.init(x: Float(ix) / Float(rows), y: Float(iy) / Float(cols)))
                }
            }
            self.textureUVs = grid
        }
    }
    
    public static func boxThing(approximateTriangles: Int, uvs: Bool) -> QuadMesh {
        let divs = Random().boxSides(triangleCount: approximateTriangles)
        let maxd = max(divs.x, divs.y, divs.z)
        let length = 1 / Float(maxd)
        let size = SIMD3<Float>(divs) * length
        let dx = SIMD3<Float>(length, 0, 0)
        let dy = SIMD3<Float>(0, length, 0)
        let dz = SIMD3<Float>(0, 0, length)

        var res = QuadMesh()
        res.append(QuadMesh(rowStep: dx, colStep: dy, rows: divs.x, cols: divs.y, base: -size / 2, uvs: uvs))
        res.append(QuadMesh(rowStep: dy, colStep: dz, rows: divs.y, cols: divs.z, base: -size / 2, uvs: uvs))
        res.append(QuadMesh(rowStep: dz, colStep: dx, rows: divs.z, cols: divs.x, base: -size / 2, uvs: uvs))
        res.append(QuadMesh(rowStep: -dx, colStep: -dy, rows: divs.x, cols: divs.y, base: size / 2, flip: true, uvs: uvs))
        res.append(QuadMesh(rowStep: -dy, colStep: -dz, rows: divs.y, cols: divs.z, base: size / 2, flip: true, uvs: uvs))
        res.append(QuadMesh(rowStep: -dz, colStep: -dx, rows: divs.z, cols: divs.x, base: size / 2, flip: true, uvs: uvs))
        return res
    }

    public static func sweep(row: [SIMD3<Float>], by vector: SIMD3<Float>, count: Int) -> QuadMesh {
        guard count > 0 else { return .init() }
        var quads: [Int] = []
        var points = row
        var base = row
        let n = row.count
        for _ in 1 ... count {
            let next = base.map { $0 + vector }
            let i0 = points.count - n
            for i in i0 ..< i0 + n - 1 {
                quads.append(contentsOf: [i, i + n, i + n + 1, i + 1])
            }
            points.append(contentsOf: next)
            base = next
        }
        return .init(points: points, quads: quads)
    }

    public static func loft(
        on axis: Axis3D,
        along range: ClosedRange<Float> = 0 ... 1,
        steps: Int,
        _ loop: (Float) -> [SIMD2<Float>]
    ) -> QuadMesh {
        var quads: [Int] = []
        var points: [SIMD3<Float>] = []
        var row0 = -1
        var count = -1
        for i in 0 ... steps {
            let f = Float(i) / Float(steps)
            let row1 = points.count
            let offset = axis.vector(scale: range.lowerBound.lerp(to: range.upperBound, f))
            points.append(contentsOf: loop(f).map { axis.lift($0, into: offset)})
            if i == 0 {
                count = points.count
            } else {
                for (a, b) in (0 ..< count).loopPairs {
                    quads.append(row0 + a)
                    quads.append(row1 + a)
                    quads.append(row1 + b)
                    quads.append(row0 + b)
                }
            }
            row0 = row1
        }
        return .init(points: points, quads: quads)
    }

    public static var unitCube: QuadMesh {
        let point: [SIMD3<Float>] = [
            .init(0, 0, 0),
            .init(0, 0, 1),
            .init(0, 1, 0),
            .init(0, 1, 1),
            .init(1, 0, 0),
            .init(1, 0, 1),
            .init(1, 1, 0),
            .init(1, 1, 1)
        ]
        let quad: [Int] = [
            0, 1, 3, 2,
            4, 6, 7, 5,
            0, 2, 6, 4,
            1, 5, 7, 3,
            0, 4, 5, 1,
            2, 3, 7, 6
        ]
        return QuadMesh(points: point.map { $0 - 0.5 }, quads: quad)
    }

    public static func unitRect(on axis: Axis3D, divisions: SIMD2<Int> = [1, 1]) -> QuadMesh {
        let base: SIMD3<Float> = axis.lift([-0.5, -0.5])
        let dx = axis.lift([1 / Float(divisions[0]), 0])
        let dy = axis.lift([0, 1 / Float(divisions[1])])
        return .init(rowStep: dx, colStep: dy, rows: divisions[0], cols: divisions[1], base: base)
    }
}

public struct TriMesh: MeshGeometryProviding, Sendable {
    public let points: [SIMD3<Float>]
    public let textureUVs: [SIMD2<Float>]?
    public let triangles: [Int]

    public init(points: [SIMD3<Float>], textureUVs: [SIMD2<Float>]? = nil, triangles: [Int]) {
        self.points = points
        self.textureUVs = textureUVs
        self.triangles = triangles
    }

    public var pointCount: Int { return points.count }

    public func getBuffer<E: MeshAttributeElement>(type: BufferType, _ elementType: E.Type) -> [E]? {
        if case .texture = type, let uvs = textureUVs {
            return uvs as? [E]
        }
        guard case .position = type else { return nil }
        return points as? [E]
    }

    public func enumeratePolygons(topology: Bool, _ closure: (any Collection<Int>) -> Void) {
        for i in stride(from: 0, to: triangles.count, by: 3) {
            closure(triangles[i ..< i + 3])
        }
    }
}

extension TriMesh {

    public init(tri: [Ref.Triangle], ivert: some IVectorTable<SIMD3<Int32>>, scale: IntConversion) {
        self.init(
            points: (0 ..< ivert.count).map { scale.float3(ivert[$0]) },
            textureUVs: nil,
            triangles: tri.flatMap(\.vertices)
        )
    }
}

extension TriMesh {
    public struct Point: Sendable {
        public let mesh: TriMesh
        public let index: Int

        public var position: SIMD3<Float> {
            return mesh.points[index]
        }

        public var uv: SIMD2<Float>? {
            return mesh.textureUVs?[index]
        }
    }

    public struct PointIterator: IteratorProtocol {
        public typealias Element = Point
        public let mesh: TriMesh
        public var index = 0

        public init(mesh: TriMesh) {
            self.mesh = mesh
        }

        public mutating func next() -> Point? {
            guard index < mesh.pointCount else { return nil }
            let point = Point(mesh: mesh, index: index)
            index += 1
            return point
        }
    }

    public var pointRef: SpawnerSequence<PointIterator> {
        SpawnerSequence {
            PointIterator(mesh: self)
        }
    }
}

extension TriMesh {
    public struct VertexIterator: IteratorProtocol {
        public let mesh: TriMesh
        public let offset: Int
        public var index = 0

        public init(mesh: TriMesh, offset: Int) {
            self.mesh = mesh
            self.offset = offset
        }

        public mutating func next() -> Point? {
            guard index < 3 else { return nil }
            let point = Point(mesh: mesh, index: mesh.triangles[offset + index])
            index += 1
            return point
        }
    }

    public struct TriangleRef: Sendable {
        public let mesh: TriMesh
        public var offset: Int

        public var geometricNormal: SIMD3<Float>? {
            let p0 = mesh.points[mesh.triangles[offset + 0]]
            let p1 = mesh.points[mesh.triangles[offset + 1]]
            let p2 = mesh.points[mesh.triangles[offset + 2]]
            return (p1 - p0).cross(p2 - p0).normalized()
        }

        public var vertices: SpawnerSequence<VertexIterator> {
            SpawnerSequence {
                VertexIterator(mesh: mesh, offset: offset)
            }
        }
    }

    public struct TriangleIterator: IteratorProtocol {
        public let mesh: TriMesh
        public var offset = 0

        public init(mesh: TriMesh) {
            self.mesh = mesh
        }

        public mutating func next() -> TriangleRef? {
            guard offset < mesh.triangles.count else { return nil }
            let tri = TriangleRef(mesh: mesh, offset: offset)
            offset += 3
            return tri
        }
    }

    public var triangleRef: SpawnerSequence<TriangleIterator> {
        SpawnerSequence {
            TriangleIterator(mesh: self)
        }
    }
}

extension Array where Element == Int {

    public mutating func unspoolTriangles<C: Collection<Int>>(indices: C) {
        var a: Int?
        var b: Int?
        for k in indices {
            if let a {
                if let b {
                    append(contentsOf: [a, b, k])
                }
                b = k
            } else {
                a = k
            }
        }
    }
}

extension TriMesh {

    public init(from other: some MeshGeometryProviding) {
        guard let pnt = other.buffer(.position) else { fatalError() }
        self.points = pnt
        self.textureUVs = other.buffer(.texture)
        var tris: [Int] = []
        other.enumeratePolygons { indices in
            tris.unspoolTriangles(indices: indices)
        }
        self.triangles = tris
    }

    public init(quad: QuadMesh) {
        var tris: [Int] = []
        let q = quad.quads
        for i in stride(from: 0, to: q.count, by: 4) {
            tris.append(contentsOf: [q[i], q[i + 1], q[i + 2], q[i], q[i + 2], q[i + 3]])
        }
        self.points = quad.points
        self.textureUVs = quad.textureUVs
        self.triangles = tris
    }
}

internal struct BinCollapse<Value: MeshAttributeElement> {

    private var bins: [(value: Value, indices: [Int])] = []

    mutating func add(index: Int, value: Value) {
        for i in 0 ..< bins.count {
            let bin = bins[i]
            if bin.value.closelyApproximates(value) {
                bins[i] = (value: bin.value, indices: bin.indices + [index])
                return
            }
        }
        bins.append( (value: value, indices: [index]) )
    }

    func sorted() -> [(value: Value, indices: [Int])] {
        return bins.sorted { $0.indices.count > $1.indices.count }
    }
}
