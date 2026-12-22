public protocol MeshCoordinateSpace: SIMDScalar, Hashable, Codable {
    func lerp(to other: Self, _ t: Float) -> Self
}

extension Float: MeshCoordinateSpace { }

extension Int32: MeshCoordinateSpace { }

public protocol MeshCoordinateVector {
    associatedtype Scalar: MeshCoordinateSpace
    func lerp(to other: Self, _ t: Float) -> Self
}

// Most specific overload: resolves the ambiguity between the generic version below
// and Vector.swift's floating-point SIMD3.lerp.
extension SIMD3 where Scalar == Float {
    public func lerp(to other: Self, _ t: Float) -> Self {
        self + (other - self) * t
    }
}

extension SIMD3: MeshCoordinateVector where Scalar: MeshCoordinateSpace {

    public func lerp(to other: Self, _ t: Float) -> Self {
        .init(
            x.lerp(to: other.x, t),
            y.lerp(to: other.y, t),
            z.lerp(to: other.z, t)
        )
    }
}

public protocol MutableMeshProtocol {
    associatedtype Vector: MeshCoordinateVector
    associatedtype PointIndexSequence: Sequence<Int>
    associatedtype PolygonSequence: Sequence<(Int, Poly)>
    associatedtype EdgeSequence: Sequence<(Ref.Edge, Set<Int>)>
    typealias Poly = [Int]

    var pointIndices: PointIndexSequence { get }
    func pointPos(_ point: Int) -> Vector
    func polygon(_ id: Int) -> Poly
    func polygonsAtVertex(point: Int) -> Set<Int>
    func edgesAtVertex(point: Int) -> Set<Ref.Edge>
    func polygonsAtEdge(_ edge: Ref.Edge) -> Set<Int>
    func enumeratedPolygons() -> PolygonSequence
    func enumeratedEdges() -> EdgeSequence

    func addPoint(_ position: Vector) -> Int
    @discardableResult func addPolygon(_ polygon: Poly) -> Int
    func movePoint(_ index: Int, to position: Vector)
    func editPolygon(_ id: Int, to list: Poly)
    func delete(polygon: Int)

    func lookup<B: BufferScheme>(_ scheme: B, for point: Int, polygon id: Int) -> B.Element?
    func store<B: BufferScheme>(_ scheme: B, _ value: B.Element, for point: Int, polygon id: Int)
}

extension MutableMeshProtocol {

    public func multiStore<B: BufferScheme>(
        _ scheme: B,
        _ value: B.Element,
        for point: Int,
        polySet: Set<Int>
    ) {
        for id in polySet {
            store(scheme, value, for: point, polygon: id)
        }
    }

    public func setPolygonAttribute<B: BufferScheme>(
        _ id: Int,
        _ scheme: B,
        values: some Collection<B.Element>
    ) {
        let poly = polygon(id)
        assert(poly.count == values.count)
        for (i, val) in values.enumerated() {
            store(scheme, val, for: poly[i], polygon: id)
        }
    }

    public func polygonWrap<B: BufferScheme>(_ id: Int, _ scheme: B) -> [Int: B.Element] {
        .init(uniqueKeysWithValues: polygon(id).compactMap { point in
            guard let val = lookup(scheme, for: point, polygon: id) else { return nil }
            return (point, val)
        })
    }

    public func applyPolygonWrap<B: BufferScheme>(_ id: Int, _ scheme: B, wrap: [Int: B.Element]) {
        for (point, val) in wrap {
            store(scheme, val, for: point, polygon: id)
        }
    }

    public func edgesAtVertex(point: Int) -> Set<Ref.Edge> {
        let ids = polygonsAtVertex(point: point)
        guard !ids.isEmpty else { return [] }
        var edgeStar: Set<Ref.Edge> = []
        for id in ids {
            let poly = polygon(id)
            guard let i0 = poly.firstIndex(of: point) else { fatalError() }
            edgeStar.insert(.init(a: point, b: poly.loopNextElt(i0)))
            edgeStar.insert(.init(a: point, b: poly.loopPrevElt(i0)))
        }
        return edgeStar
    }

    public func vertexFan(point: Int) -> (polygonSequence: [Int], isLoop: Bool)? {
        let star = edgesAtVertex(point: point)
        guard !star.isEmpty else { return nil }
        var polyPair: Set<Ref.Edge> = []
        for edge in star {
            let ids = polygonsAtEdge(edge)
            if ids.count == 2 {
                let pair = Array(ids)
                polyPair.insert(.init(a: pair[0], b: pair[1]))
            }
        }
        let chains = Ref.Edge.findAllChains(edges: polyPair)

        var result = BestOfMany<(polygonSequence: [Int], isLoop: Bool), Int>()
        for chain in chains {
            if chain.count > 2,
                let a = chain.first,
                let b = chain.last,
                polyPair.contains(.init(a: a, b: b))
            {
                result.add(
                    (polygonSequence: chain, isLoop: true),
                    quality: chain.count * 100
                )
            } else {
                result.add(
                    (polygonSequence: chain, isLoop: false),
                    quality: chain.count
                )
            }
        }
        return result.best
    }

    public func splitEdge(a: Int, b: Int, t: Float) -> Int {
        let edge = Ref.Edge(a: a, b: b)
        let pointIndex = addPoint(pointPos(a).lerp(to: pointPos(b), t))

        for id in polygonsAtEdge(edge) {
            var points: [Int] = []
            for e in Ref.Edge.makeLoop(polygon(id)) {
                points.append(e.a)
                if e == edge {
                    points.append(pointIndex)
                }
            }
            editPolygon(id, to: points)

            func setLerp<B: BufferScheme>(_ scheme: B) {
                guard let vA = lookup(scheme, for: a, polygon: id),
                      let vB = lookup(scheme, for: b, polygon: id) else { return }
                store(scheme, vA.lerp(to: vB, t), for: pointIndex, polygon: id)
            }
            setLerp(.normal)
            setLerp(.texture)
        }
        return pointIndex
    }

    public func recompose(polygon id: Int, division: [Poly]) {
        let uvWrap = polygonWrap(id, .texture)
        let normWrap = polygonWrap(id, .normal)
        delete(polygon: id)

        for loop in division {
            let id = addPolygon(loop)
            applyPolygonWrap(id, .texture, wrap: uvWrap)
            applyPolygonWrap(id, .normal, wrap: normWrap)
        }
    }
}

// values at vertices, but which may be different at different polygon corners
private class AttributeCornerStore<Value: MeshAttributeElement> {
    var continuous: [Int: Value] = [:]
    var perPolygon: [Int: [Int: Value]] = [:]

    var isEmpty: Bool { continuous.isEmpty && perPolygon.isEmpty }

    func lookup(point: Int, polygon id: Int) -> Value? {
        perPolygon[id]?[point] ?? continuous[point]
    }

    func store(_ value: Value, for point: Int, polygon id: Int, continuous cVal: Value) {
        if cVal.closelyApproximates(value) {
            removeOverride(point: point, polygon: id)
            return
        }
        perPolygon[id, default: [:]][point] = value
    }

    func store(_ value: Value, for point: Int, polygon id: Int) {
        if let cVal = continuous[point] {
            store(value, for: point, polygon: id, continuous: cVal)
        } else {
            continuous[point] = value
        }
    }

    func multiStore(_ value: Value, for point: Int, polySet: Set<Int>, _ allPoly: () -> Set<Int>) {
        guard let cVal = continuous[point] else {
            continuous[point] = value
            return
        }
        if cVal.closelyApproximates(value) {
            for id in polySet {
                removeOverride(point: point, polygon: id)
            }
            return
        }
        let allIds = allPoly()
        var others: [Int: Value] = [:]
        for id in allIds where !polySet.contains(id) {
            others[id] = perPolygon[id]?[point] ?? cVal
        }
        if others.count > polySet.count {
            for id in polySet {
                store(value, for: point, polygon: id, continuous: cVal)
            }
        } else {
            continuous[point] = value
            for id in polySet {
                removeOverride(point: point, polygon: id)
            }
            for (id, val) in others {
                store(val, for: point, polygon: id, continuous: value)
            }
        }
    }

    private func removeOverride(point: Int, polygon id: Int) {
        perPolygon[id]?.removeValue(forKey: point)
        if perPolygon[id]?.isEmpty == true {
            perPolygon[id] = nil
        }
    }

    func setLerp(dest: Int, polygon id: Int, a: Int, b: Int, t: Float) {
        guard let vA = lookup(point: a, polygon: id),
              let vB = lookup(point: b, polygon: id) else { return }

        store(vA.lerp(to: vB, t), for: dest, polygon: id)
    }

    func polyWrap(polygon id: Int, poly: some Sequence<Int>) -> [Int: Value] {
        guard let local = perPolygon[id] else { return [:] }
        return .init(uniqueKeysWithValues: poly.compactMap { point in
            guard let val = local[point] else { return nil }
            return (point, val)
        })
    }

    func delete(polygon id: Int, points: Set<Int>) {
        guard var table = perPolygon[id] else { return }
        for point in points {
            table.removeValue(forKey: point)
        }
        if table.isEmpty {
            perPolygon[id] = nil
        } else {
            perPolygon[id] = table
        }
    }

    func delete(polygon id: Int) {
        perPolygon[id] = nil
    }
}

public final class MeshAdjacency {
    public enum Topology: Sendable {
        case open
        case manifold
        case nonmanifold
    }

    public struct PolygonAdjacent<Key: Hashable> {
        private var table: [Key: Set<Int>] = [:]

        public subscript(_ key: Key) -> Set<Int>? {
            table[key]
        }

        public var keys: Dictionary<Key, Set<Int>>.Keys { table.keys }

        public var tableEnumeration: some Sequence<(Key, Set<Int>)> { table.map { ($0.key, $0.value) } }

        @discardableResult
        fileprivate mutating func add(_ key: Key, _ id: Int) -> Int {
            table[key, default: []].insert(id)
            return table[key]!.count
        }

        fileprivate mutating func remove(_ key: Key, _ id: Int) {
            guard var pols = table[key] else { fatalError() }
            pols.remove(id)
            if pols.isEmpty {
                table[key] = nil
            } else {
                table[key] = pols
            }
        }
    }

    public private(set) var pointsToPolygons = PolygonAdjacent<Int>()
    public private(set) var edgesToPolygons = PolygonAdjacent<Ref.Edge>()

    internal func add(id: Int, poly: some Collection<Int>) {
        for point in poly {
            pointsToPolygons.add(point, id)
        }
        for edge in Ref.Edge.makeLoop(poly) {
            let n = edgesToPolygons.add(edge, id)
            assert(n < 3, "mesh has become non-manifold")
        }
    }

    internal func remove(id: Int, poly: some Collection<Int>) {
        for point in poly {
            pointsToPolygons.remove(point, id)
        }
        for edge in Ref.Edge.makeLoop(poly) {
            edgesToPolygons.remove(edge, id)
        }
    }
}

public final class MutableMesh<Vector: MeshCoordinateVector>: MutableMeshProtocol {

    private var pointPositions: [Vector]
    private var polygons = PezArray<Poly>()
    private let adjacency = MeshAdjacency()

    private var normals = AttributeCornerStore<SIMD3<Float>>()
    private var textureUVs = AttributeCornerStore<SIMD2<Float>>()

    public init(pointPositions: [Vector] = []) {
        self.pointPositions = pointPositions
    }

    public var pointIndices: Dictionary<Int, Set<Int>>.Keys {
        adjacency.pointsToPolygons.keys
    }

    public func pointPos(_ index: Int) -> Vector {
        pointPositions[index]
    }

    public func polygon(_ id: Int) -> Poly {
        guard let poly = polygons[id] else { fatalError() }
        return poly
    }

    public func polygonsAtVertex(point: Int) -> Set<Int> {
        adjacency.pointsToPolygons[point] ?? []
    }

    public func polygonsAtEdge(_ edge: Ref.Edge) -> Set<Int> {
        adjacency.edgesToPolygons[edge] ?? []
    }

    public func enumeratedPolygons() -> some Sequence<(Int, Poly)> {
        polygons.enumerated()
    }

    public func enumeratedEdges() -> some Sequence<(Ref.Edge, Set<Int>)> {
        adjacency.edgesToPolygons.tableEnumeration
    }

    public func addPoint(_ point: Vector) -> Int {
        let pointIndex = pointPositions.count
        pointPositions.append(point)
        return pointIndex
    }

    @discardableResult
    public func addPolygon(_ polygon: [Int]) -> Int {
        assert(Set(polygon).count == polygon.count, "points not unique")
        let id = polygons.append(polygon)
        adjacency.add(id: id, poly: polygon)
        return id
    }

    public func movePoint(_ index: Int, to position: Vector) {
        pointPositions[index] = position
    }

    public func editPolygon(_ id: Int, to list: [Int]) {
        guard let poly = polygons[id] else { fatalError() }
        let obsolete = Set(poly).subtracting(list)
        textureUVs.delete(polygon: id, points: obsolete)
        normals.delete(polygon: id, points: obsolete)
        adjacency.remove(id: id, poly: poly)
        polygons[id] = list
        adjacency.add(id: id, poly: list)
    }

    public func delete(polygon id: Int) {
        guard let poly = polygons[id] else { return }
        adjacency.remove(id: id, poly: poly)
        textureUVs.delete(polygon: id)
        normals.delete(polygon: id)
        polygons.delete(id: id)
    }

    public func lookup<B: BufferScheme>(_ scheme: B, for point: Int, polygon id: Int) -> B.Element? {
        switch B.type {
        case .texture:
            return textureUVs.lookup(point: point, polygon: id) as? B.Element
        case .normal:
            return normals.lookup(point: point, polygon: id) as? B.Element
        default:
            fatalError()
        }
    }

    public func store<B: BufferScheme>(_ scheme: B, _ value: B.Element, for point: Int, polygon id: Int) {
        switch B.type {
        case .texture:
            guard let lval = value as? SIMD2<Float> else { fatalError() }
            textureUVs.store(lval, for: point, polygon: id)
        case .normal:
            guard let lval = value as? SIMD3<Float> else { fatalError() }
            normals.store(lval, for: point, polygon: id)
        default:
            fatalError()
        }
    }

    public func multiStore<B: BufferScheme>(
        _ scheme: B,
        _ value: B.Element,
        for point: Int,
        polySet: Set<Int>
    ) {
        switch B.type {
        case .texture:
            guard let lval = value as? SIMD2<Float> else { fatalError() }
            textureUVs.multiStore(lval, for: point, polySet: polySet) {
                polygonsAtVertex(point: point)
            }
        case .normal:
            guard let lval = value as? SIMD3<Float> else { fatalError() }
            normals.multiStore(lval, for: point, polySet: polySet) {
                polygonsAtVertex(point: point)
            }
        default:
            fatalError()
        }
    }

    public func setPolygonAttribute<B: BufferScheme>(
        _ id: Int,
        _ scheme: B,
        values: some Collection<B.Element>
    ) {
        func set<P>(_ source: AttributeCornerStore<P>) {
            let poly = polygon(id)
            assert(poly.count == values.count)
            let attr = source as! AttributeCornerStore<B.Element>
            for (i, val) in values.enumerated() {
                attr.store(val, for: poly[i], polygon: id)
            }
        }
        switch B.type {
        case .texture:
            set(textureUVs)
        case .normal:
            set(normals)
        default:
            fatalError()
        }
    }

    public func polygonWrap<B: BufferScheme>(polygon id: Int, _ scheme: B) -> [Int: B.Element] {
        let poly = polygon(id)
        switch B.type {
        case .texture:
            return textureUVs.polyWrap(polygon: id, poly: poly) as! [Int: B.Element]
        case .normal:
            return normals.polyWrap(polygon: id, poly: poly) as! [Int: B.Element]
        default:
            fatalError()
        }
    }

    public func applyPolygonWrap<B: BufferScheme>(
        _ id: Int,
        _ scheme: B,
        wrap: [Int: B.Element]
    ) {
        func set<P>(_ source: AttributeCornerStore<P>) {
            guard let poly = polygons[id] else { fatalError() }
            let attr = source as! AttributeCornerStore<B.Element>
            for point in poly {
                guard let val = wrap[point] else { continue }
                attr.store(val, for: point, polygon: id)
            }
        }
        switch B.type {
        case .texture:
            set(textureUVs)
        case .normal:
            set(normals)
        default:
            fatalError()
        }
    }
}

public typealias MutableMeshF = MutableMesh<SIMD3<Float>>
public typealias MutableMeshI = MutableMesh<SIMD3<Int32>>

/// Wrap a mesh with a vector type conversion
public final class MutableMeshConvert<Base, Vector>: MutableMeshProtocol
    where Base: MutableMeshProtocol, Vector: MeshCoordinateVector
{
    public let base: Base
    private let toVec: (Base.Vector) -> Vector
    private let fromVec: (Vector) -> Base.Vector

    public init(
        base: Base,
        toVec: @escaping (Base.Vector) -> Vector,
        fromVec: @escaping (Vector) -> Base.Vector
    ) {
        self.base = base
        self.toVec = toVec
        self.fromVec = fromVec
    }

    public var pointIndices: some Sequence<Int> {
        base.pointIndices
    }

    public func pointPos(_ point: Int) -> Vector {
        toVec(base.pointPos(point))
    }

    public func polygon(_ id: Int) -> Poly {
        base.polygon(id)
    }
    
    public func polygonsAtVertex(point: Int) -> Set<Int> {
        base.polygonsAtVertex(point: point)
    }
    
    public func polygonsAtEdge(_ edge: Ref.Edge) -> Set<Int> {
        base.polygonsAtEdge(edge)
    }

    public func enumeratedPolygons() -> some Sequence<(Int, Poly)> {
        base.enumeratedPolygons()
    }

    public func enumeratedEdges() -> some Sequence<(Ref.Edge, Set<Int>)> {
        base.enumeratedEdges()
    }

    public func addPoint(_ position: Vector) -> Int {
        base.addPoint(fromVec(position))
    }

    public func addPolygon(_ polygon: Poly) -> Int {
        base.addPolygon(polygon)
    }
    
    public func movePoint(_ index: Int, to position: Vector) {
        base.movePoint(index, to: fromVec(position))
    }

    public func editPolygon(_ id: Int, to list: Poly) {
        base.editPolygon(id, to: list)
    }
    
    public func delete(polygon: Int) {
        base.delete(polygon: polygon)
    }
    
    public func lookup<B>(_ scheme: B, for point: Int, polygon id: Int) -> B.Element? where B : BufferScheme {
        base.lookup(scheme, for: point, polygon: id)
    }
    
    public func store<B>(_ scheme: B, _ value: B.Element, for point: Int, polygon id: Int) where B : BufferScheme {
        base.store(scheme, value, for: point, polygon: id)
    }
}

extension MutableMeshConvert where Base.Vector == SIMD3<Float>, Vector == SIMD3<Int32> {

    public convenience init(base: Base, precision: NumericPrecision) {
        let scale = IntConversion(
            for: base.pointIndices.lazy.map { base.pointPos($0) },
            precision: precision
        )
        var cloud = UniqueVertexMap<SIMD3<Int32>>()
        self.init(
            base: base,
            toVec: { fvec in
                let idx = cloud.insertOrGetIndex(for: scale.int3(fvec))
                return cloud[idx]
            },
            fromVec: { ivec in
                let idx = cloud.insertOrGetIndex(for: ivec)
                return scale.float3(cloud[idx])
            }
        )
    }
}

public final class EditOverlayMesh<Base>: MutableMeshProtocol where Base: MutableMeshProtocol {
    private struct AttrIndex: Hashable {
        let id: Int
        let point: Int
    }
    public let base: Base
    private var pointPositions: ArrayOverride<Base.Vector>
    private var polygons: PezArrayOverride<Poly>
    private var adjacency: MeshAdjacency?
    private var textureUVs: DictionaryOverride<AttrIndex, SIMD2<Float>>
    private var normals: DictionaryOverride<AttrIndex, SIMD3<Float>>

    public init(base: Base) {
        self.base = base

        let pointCount = base.pointIndices.max().map { $0 + 1 } ?? 0
        self.pointPositions = .init(count: pointCount) { base.pointPos($0) }

        let polyIds = Set(base.enumeratedPolygons().map(\.0))
        self.polygons = .init(baseIds: polyIds) { base.polygon($0) }

        self.textureUVs = .init(keys: nil) { key in
            base.lookup(.texture, for: key.point, polygon: key.id)
        }
        self.normals = .init(keys: nil) { key in
            base.lookup(.normal, for: key.point, polygon: key.id)
        }
    }

    private var changedTopology: MeshAdjacency {
        if let adj = adjacency { return adj }
        adjacency = .init()
        for (id, poly) in base.enumeratedPolygons() {
            adjacency!.add(id: id, poly: poly)
        }
        return adjacency!
    }

    public var pointIndices: Set<Int> {
        guard let adjacency else { return Set(base.pointIndices) }
        return Set(adjacency.pointsToPolygons.keys)
    }

    public func pointPos(_ point: Int) -> Base.Vector {
        pointPositions[point]!
    }
    
    public func polygon(_ id: Int) -> Poly {
        polygons[id]!
    }
    
    public func polygonsAtVertex(point: Int) -> Set<Int> {
        guard let adjacency else { return base.polygonsAtVertex(point: point) }
        return adjacency.pointsToPolygons[point] ?? []
    }
    
    public func polygonsAtEdge(_ edge: Ref.Edge) -> Set<Int> {
        guard let adjacency else { return base.polygonsAtEdge(edge) }
        return adjacency.edgesToPolygons[edge] ?? []
    }

    public func enumeratedPolygons() -> some Sequence<(Int, Poly)> {
        polygons.enumerated()
    }

    public func enumeratedEdges() -> some Sequence<(Ref.Edge, Set<Int>)> {
        guard let adjacency else { return base.enumeratedEdges() }
        return adjacency.edgesToPolygons.tableEnumeration as! Base.EdgeSequence
    }

    public func addPoint(_ position: Base.Vector) -> Int {
        let pointIndex = pointPositions.count
        pointPositions.append(position)
        return pointIndex
    }
    
    @discardableResult
    public func addPolygon(_ polygon: [Int]) -> Int {
        assert(Set(polygon).count == polygon.count, "points not unique")
        let id = polygons.append(polygon)
        changedTopology.add(id: id, poly: polygon)
        return id
    }

    public func movePoint(_ index: Int, to position: Base.Vector) {
        pointPositions[index] = position
    }

    private func deleteAttr(id: Int, points: some Sequence<Int>) {
        for point in points {
            textureUVs[.init(id: id, point: point)] = nil
            normals[.init(id: id, point: point)] = nil
        }
    }

    public func editPolygon(_ id: Int, to list: [Int]) {
        guard let poly = polygons[id] else { fatalError() }
        let obsolete = Set(poly).subtracting(list)
        deleteAttr(id: id, points: obsolete)
        changedTopology.remove(id: id, poly: poly)
        polygons[id] = list
        changedTopology.add(id: id, poly: list)
    }

    public func delete(polygon id: Int) {
        guard let poly = polygons[id] else { return }
        changedTopology.remove(id: id, poly: poly)
        deleteAttr(id: id, points: poly)
        polygons.delete(id: id)
    }

    public func lookup<B>(_ scheme: B, for point: Int, polygon id: Int) -> B.Element? where B : BufferScheme {
        switch B.type {
        case .texture:
            return textureUVs[.init(id: id, point: point)] as? B.Element
        case .normal:
            return normals[.init(id: id, point: point)] as? B.Element
        default:
            fatalError()
        }
    }
    
    public func store<B>(_ scheme: B, _ value: B.Element, for point: Int, polygon id: Int) where B : BufferScheme {
        switch B.type {
        case .texture:
            textureUVs[.init(id: id, point: point)] = (value as! SIMD2<Float>)
        case .normal:
            normals[.init(id: id, point: point)] = (value as! SIMD3<Float>)
        default:
            fatalError()
        }
    }
}

private struct AttributeArray<Value: MeshAttributeElement> {
    let source: AttributeCornerStore<Value>
    var array: [Value] = []

    init(source: AttributeCornerStore<Value>) {
        self.source = source
    }

    func matches(_ index: Int, point: Int, poly: Int) -> Bool {
        guard index < array.count else { return false }
        let expect = source.lookup(point: point, polygon: poly) ?? .zero
        return expect.closelyApproximates(array[index])
    }

    mutating func append(point: Int, poly: Int) {
        if !source.isEmpty {
            array.append(source.lookup(point: point, polygon: poly) ?? .zero)
        }
    }

    var result: [Value]? {
        guard !source.isEmpty else { return nil }
        return array
    }
}

extension MutableMesh where Vector == SIMD3<Float> {

    public static var unitCube: MutableMesh {
        let s = Float(0.5)
        let cube = MutableMesh(
            pointPositions: [
                [ s,  s,  s],
                [ s,  s, -s],
                [ s, -s,  s],
                [ s, -s, -s],
                [-s,  s,  s],
                [-s,  s, -s],
                [-s, -s,  s],
                [-s, -s, -s],
            ]
        )
        let faces = [
            cube.addPolygon([0, 2, 3, 1]),
            cube.addPolygon([4, 5, 7, 6]),
            cube.addPolygon([0, 4, 6, 2]),
            cube.addPolygon([1, 3, 7, 5]),
            cube.addPolygon([0, 1, 5, 4]),
            cube.addPolygon([2, 6, 7, 3]),
        ]
        for f in faces {
            cube.setPolygonFlat(f)
            cube.setSquareUVs(f)
        }
        return cube
    }

    public convenience init<M>(copying src: M) where M: MutableMeshProtocol, M.Vector == SIMD3<Float> {
        var src2point: [Int: Int] = [:]
        var src2id: [Int: Int] = [:]
        var pos: [SIMD3<Float>] = []
        for isrc in src.pointIndices {
            src2point[isrc] = pos.count
            pos.append(src.pointPos(isrc))
        }
        self.init(pointPositions: pos)

        for (idsrc, polysrc) in src.enumeratedPolygons() {
            let poly = polysrc.map { src2point[$0]! }
            src2id[idsrc] = addPolygon(poly)
        }
        for isrc in src.pointIndices {
            let point = src2point[isrc]!
            let srcids = src.polygonsAtVertex(point: isrc)
            func copy<B: BufferScheme>(_ scheme: B) {
                // Group this corner's polygons by value, then store each group,
                // most common first so it becomes the shared value.
                var bins = BinCollapse<B.Element>()
                for srcid in srcids {
                    if let val = src.lookup(scheme, for: isrc, polygon: srcid) {
                        bins.add(index: src2id[srcid]!, value: val)
                    }
                }
                for (val, ids) in bins.sorted() {
                    multiStore(scheme, val, for: point, polySet: Set(ids))
                }
            }
            copy(.texture)
            copy(.normal)
        }
    }

    public var asMesh: GeneralStoredMesh {
        var outPosition: [SIMD3<Float>] = []
        var outTexture = AttributeArray(source: textureUVs)
        var outNormal = AttributeArray(source: normals)
        var outInstances: [Int: Set<Int>] = [:]
        var outTopology: [Int: Int] = [:]
        var outPolyCount: [Int] = []
        var outPoly: [Int] = []
        var outTopo: [Int] = []

        func findInstance(point: Int, poly: Int) -> Int? {
            guard let set = outInstances[point] else { return nil }
            for trial in set {
                if outNormal.matches(trial, point: point, poly: poly) &&
                    outTexture.matches(trial, point: point, poly: poly)
                {
                    return trial
                }
            }
            return nil
        }

        func addInstance(point: Int, poly: Int) -> Int {
            let index = outPosition.count
            outPosition.append(pointPositions[point])
            outTexture.append(point: point, poly: poly)
            outNormal.append(point: point, poly: poly)
            if var set = outInstances[point] {
                set.insert(index)
                outInstances[point] = set
            } else {
                outInstances[point] = [index]
                outTopology[point] = index
            }
            return index
        }

        for (id, poly) in polygons.enumerated() {
            let outPol = poly.map { pointIndex in
                findInstance(point: pointIndex, poly: id) ?? addInstance(point: pointIndex, poly: id)
            }
            outPolyCount.append(outPol.count)
            outPoly.append(contentsOf: outPol)
            outTopo.append(contentsOf: poly.map { outTopology[$0]! })
        }

        return .init(
            points: outPosition,
            polyCounts: outPolyCount,
            polygons: outPoly,
            topologyPolygons: outTopo,
            textureUVs: outTexture.result,
            normals: outNormal.result
        )
    }
}

extension MutableMeshProtocol where Vector == SIMD3<Float> {

    public var topology: MeshAdjacency.Topology {
        let edgeSharing = enumeratedEdges().map { $0.1.count }
        let maxSharing = edgeSharing.max()!
        if maxSharing > 2 { return .nonmanifold }
        let minSharing = edgeSharing.min()!
        if minSharing == 1 { return .open }
        assert(minSharing == 2 && maxSharing == 2)
        return .manifold
    }

    public var orientable: Bool {
        for (edge, ids) in enumeratedEdges() {
            if ids.count > 2 { return false }
            if ids.count < 2 { continue }
            let edgePair = ids.map { id in
                let poly = polygon(id)
                let edges = Ref.Edge.makeLoop(poly)
                guard let localEdge = edges.first(where: { $0 == edge }) else { fatalError() }
                return localEdge
            }
            if edgePair[0].a != edgePair[1].b {
                return false
            }
        }
        return true
    }

    public func geometricNormal(_ id: Int) -> Unit3? {
        let poly = polygon(id)
        for k in 0 ..< poly.count {
            let a = pointPos(poly.loopPrevElt(k))
            let b = pointPos(poly[k])
            let c = pointPos(poly.loopNextElt(k))
            // Counterclockwise winding faces the viewer, as in TriMesh.
            if let norm = Unit3((b - a).cross(c - a)) {
                return norm
            }
        }
        return nil
    }

    public func setPolygonFlat(_ id: Int) {
        guard let unit = geometricNormal(id) else { fatalError() }
        let poly = polygon(id)
        setPolygonAttribute(id, .normal, values: repeatElement(unit.v, count: poly.count))
    }

    public func setSquareUVs(_ id: Int) {
        let poly = polygon(id)
        guard poly.count == 4 else { fatalError() }
        let uv: [SIMD2<Float>] = [[0, 0], [0, 1], [1, 1], [1, 0]]
        setPolygonAttribute(id, .texture, values: uv)
    }

    /// Sets smooth normals at every corner, averaging the geometric normals of neighboring
    /// polygons around each vertex, but not across a crease: two adjacent polygons are
    /// smoothed together only when the cosine of the angle between them is at least `maxCosine`.
    /// With `replace` false, corners that already have a normal are left alone.
    public func computeNormals(angle maxCosine: Float, replace: Bool) {
        func set(_ norm: SIMD3<Float>, point: Int, polygon id: Int) {
            if replace || lookup(.normal, for: point, polygon: id) == nil {
                store(.normal, norm, for: point, polygon: id)
            }
        }

        for point in pointIndices {
            var covered: Set<Int> = []
            if let fan = vertexFan(point: point) {
                // Positions in the fan, not polygon ids, index everything below.
                let ids = fan.polygonSequence
                let gnorm = ids.map(geometricNormal)
                func smooth(_ i: Int, _ j: Int) -> Bool {
                    guard let a = gnorm[i]?.v, let b = gnorm[j]?.v else { return false }
                    return a.dot(b) >= maxCosine
                }
                func step(_ i: Int, forward: Bool) -> Int? {
                    let j = fan.isLoop
                        ? (forward ? ids.loopNext(i) : ids.loopPrev(i))
                        : (forward ? i + 1 : i - 1)
                    return ids.indices.contains(j) ? j : nil
                }

                var used = Array(repeating: false, count: ids.count)
                while let seed = used.firstIndex(of: false) {
                    var group = [seed]
                    used[seed] = true
                    for forward in [true, false] {
                        var i = seed
                        while let j = step(i, forward: forward), !used[j], smooth(i, j) {
                            group.append(j)
                            used[j] = true
                            i = j
                        }
                    }
                    let sum = group.compactMap { gnorm[$0]?.v }.reduce(.zero, +)
                    if let norm = sum.normalized() {
                        for i in group {
                            set(norm, point: point, polygon: ids[i])
                        }
                    }
                }
                covered = Set(ids)
            }
            // Polygons not in the vertex's fan (e.g. a lone polygon) keep their own normal.
            for id in polygonsAtVertex(point: point).subtracting(covered) {
                if let norm = geometricNormal(id) {
                    set(norm.v, point: point, polygon: id)
                }
            }
        }
    }

    public func projectUVs(on polySet: Set<Int>, _ proj: (SIMD3<Float>) -> SIMD2<Float>) {
        var pointSet: Set<Int> = []
        for id in polySet {
            pointSet.formUnion(polygon(id))
        }
        for point in pointSet {
            let uv = proj(pointPos(point))
            let allIds = polygonsAtVertex(point: point)
            let setIds = allIds.intersection(polySet)
            multiStore(.texture, uv, for: point, polySet: setIds)
        }
    }
}

extension EditOverlayMesh where Base.Vector == SIMD3<Float> {

    /// One step of Catmull-Clark subdivision, including the standard boundary rules for open meshes.
    public func ccSubdivide() {
        var pointToEdges: [Int: Set<Ref.Edge>] = [:]
        var facePoints: [Int: Int] = [:]
        for (id, poly) in base.enumeratedPolygons() {
            let pos = poly.map(pointPos).average
            facePoints[id] = addPoint(pos)
        }
        var edgePoints: [Ref.Edge: Int] = [:]
        var edgeMidpoints: [Ref.Edge: SIMD3<Float>] = [:]
        var boundaryEdges: Set<Ref.Edge> = []
        for (edge, ids) in base.enumeratedEdges() {
            pointToEdges[edge.a, default: []].insert(edge)
            pointToEdges[edge.b, default: []].insert(edge)
            let split = splitEdge(a: edge.a, b: edge.b, t: 0.5)
            let mid = pointPos(split)
            edgeMidpoints[edge] = mid
            if ids.count == 2 {
                // Average of the two endpoints and the two adjacent face points.
                let faces = ids.reduce(.zero) { $0 + pointPos(facePoints[$1]!) }
                movePoint(split, to: (mid * 2 + faces) / 4)
            } else {
                boundaryEdges.insert(edge)  // boundary edge points stay at the midpoint
            }
            edgePoints[edge] = split
        }
        for point in pointToEdges.keys {
            let edges = pointToEdges[point]!
            let S = base.pointPos(point)
            let boundary = edges.intersection(boundaryEdges)
            if boundary.count == 2 {
                // Boundary vertex: ¾ S + ⅛ of each boundary neighbor.
                let M = boundary.map { edgeMidpoints[$0]! }.reduce(.zero, +)
                movePoint(point, to: S / 2 + M / 4)
                continue
            }
            guard boundary.isEmpty else { continue }  // corner of a non-manifold boundary: leave it
            let Q = base.polygonsAtVertex(point: point).map({ pointPos(facePoints[$0]!) }).average
            let R = edges.map({ edgeMidpoints[$0]! }).average
            let n = Float(edges.count)

            movePoint(point, to: Q / n + 2 * R / n + S * (n - 3) / n)
        }
        for (id, facePoint) in facePoints {
            let poly = base.polygon(id)
            let quads = poly.enumerated().map { i1, k1 in
                let k0 = poly.loopPrevElt(i1)
                let k2 = poly.loopNextElt(i1)
                guard let e0 = edgePoints[.init(a: k0, b: k1)], let e1 = edgePoints[.init(a: k1, b: k2)] else { fatalError() }
                return [facePoint, e0, k1, e1]
            }
            recompose(polygon: id, division: quads)
        }
    }
}

extension MeshAdjacency.PolygonAdjacent: Sendable where Key: Sendable {}
