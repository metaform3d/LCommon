
protocol IntegerVector: Hashable {
    static var dimension: Int { get }
    func neighboring(_ other: Self) -> Bool
    var neighbors: [Self] { get }
}

extension SIMD2: IntegerVector where Scalar: SignedInteger {
    static var dimension: Int { 2 }

    func neighboring(_ other: Self) -> Bool {
        return abs(x - other.x) <= 1 && abs(y - other.y) <= 1
    }

    var neighbors: [SIMD2<Scalar>] {
        func off(_ dx: Scalar, _ dy: Scalar) -> SIMD2<Scalar> {
            .init(x: x + dx, y: y + dy)
        }
        return [
            off(-1, -1), off(0, -1), off(1, -1),
            off(-1,  0),             off(1,  0),
            off(-1,  1), off(0,  1), off(1,  1)
        ]
    }
}

extension SIMD3: IntegerVector where Scalar: SignedInteger {
    static var dimension: Int { 3 }

    func neighboring(_ other: Self) -> Bool {
        return abs(x - other.x) <= 1 && abs(y - other.y) <= 1 && abs(z - other.z) <= 1
    }

    var neighbors: [SIMD3<Scalar>] {
        func off(_ dx: Scalar, _ dy: Scalar, _ dz: Scalar) -> SIMD3<Scalar> {
            .init(x: x + dx, y: y + dy, z: z + dz)
        }
        return [
            off(-1, -1, -1), off(0, -1, -1), off(1, -1, -1),
            off(-1,  0, -1), off(0,  0, -1), off(1,  0, -1),
            off(-1,  1, -1), off(0,  1, -1), off(1,  1, -1),

            off(-1, -1, 0), off(0, -1, 0), off(1, -1, 0),
            off(-1,  0, 0),                off(1,  0, 0),
            off(-1,  1, 0), off(0,  1, 0), off(1,  1, 0),

            off(-1, -1, 1), off(0, -1, 1), off(1, -1, 1),
            off(-1,  0, 1), off(0,  0, 1), off(1,  0, 1),
            off(-1,  1, 1), off(0,  1, 1), off(1,  1, 1),
        ]
    }
}

extension SIMD2 where Scalar == Int32 {

    var dbFloat: SIMD2<Float> {
        .init(Float(x) / 100, Float(y) / 100)
    }
}

extension SIMD3 where Scalar == Int32 {

    var dbFloat: SIMD3<Float> {
        .init(Float(x) / 100, Float(y) / 100, Float(z) / 100)
    }
}

// MARK: Conversion & Storage

protocol IVectorTable<Vec> {
    associatedtype Vec: IntegerVector
    var count: Int { get }
    subscript(index: Int) -> Vec { get }
}

protocol IMutableVectorTable<Vec>: IVectorTable {
    mutating func insertOrGetIndex(for point: Vec) -> Int
}

extension IVectorTable {

    var iPoints: some Sequence<Vec> {
        IndexBasedSequence { i in
            guard i < count else { return nil }
            return self[i]
        }
    }
}

extension Array: IVectorTable where Element: IntegerVector {
    typealias Vec = Element
}

struct IVecCollection<Vec: IntegerVector>: IVectorTable {
    let count: Int
    let lookup: (Int) -> Vec

    init<C>(_ collection: C) where C: Collection, C.Element == Vec, C.Index == Int {
        self.count = collection.count
        self.lookup = { collection[collection.index(collection.startIndex, offsetBy: $0)] }
    }

    subscript(index: Int) -> Vec {
        lookup(index)
    }
}

struct IVecAxisProjection<SI>: IVectorTable where SI: SIMDScalar & SignedInteger & FixedWidthInteger {
    typealias Vec = SIMD2<SI>

    let axis: Axis3D
    let count: Int
    private let src: (Int) -> SIMD3<SI>

    subscript(index: Int) -> SIMD2<SI> {
        axis.project(src(index))
    }

    init<S: IVectorTable>(_ src: S, axis: Axis3D) where S.Vec == SIMD3<SI> {
        self.axis = axis
        self.count = src.count
        self.src = { src[$0] }
    }

    init(poly: [Int], vertices: some IVectorTable<SIMD3<SI>>) {
        let bound = IBox(fitting: poly.lazy.map { vertices[$0] })
        self.axis = .init(rawValue: bound.minDimension)!
        self.count = poly.count
        self.src = { vertices[poly[$0]] }
    }
}

struct UniqueVertexMap<Vec: IntegerVector>: IMutableVectorTable {
    private var vertices: [Vec] = []
    private var hash: [Vec: Int] = [:]

    var count: Int { vertices.count }

    subscript(index: Int) -> Vec {
        vertices[index]
    }

    func findExistingPoint(_ point: Vec) -> Int? {
        if let existingIndex = hash[point] {
            return existingIndex
        }
        for neighborKey in point.neighbors {
            if let existingIndex = hash[neighborKey] {
                return existingIndex
            }
        }
        return nil
    }

    mutating func insertOrGetIndex(for point: Vec) -> Int {
        if let existingIndex = findExistingPoint(point) {
            return existingIndex
        }
        let newIndex = vertices.count
        vertices.append(point)
        hash[point] = newIndex
        return newIndex
    }
}

enum NumericPrecision: Int {
    case fine = 20   // collapse 4 mantissa bits
    case medium = 18 // collapse 6 bits
    case coarse = 16 // collapse 8 bits
}

struct IntConversion {
    let scale: Float

    func int(_ f: Float) -> Int32 {
        Int32((f * scale).rounded())
    }

    func float(_ i: Int32) -> Float {
        Float(i) / scale
    }

    func int2(_ pos: SIMD2<Float>) -> SIMD2<Int32> {
        .init(int(pos.x), int(pos.y))
    }

    func float2(_ pos: SIMD2<Int32>) -> SIMD2<Float> {
        .init(float(pos.x), float(pos.y))
    }

    func int3(_ pos: SIMD3<Float>) -> SIMD3<Int32> {
        .init(int(pos.x), int(pos.y), int(pos.z))
    }

    func float3(_ pos: SIMD3<Int32>) -> SIMD3<Float> {
        .init(float(pos.x), float(pos.y), float(pos.z))
    }
}

extension IntConversion {

    init(maxMagnitude maxVal: Float, precision: NumericPrecision) {
        guard maxVal > 0.0 else {
            self.init(scale: 1)
            return
        }
        let targetMax = maths.exp2(Double(precision.rawValue))
        let rawScale = targetMax / Double(maxVal)
        let exponent = maths.floor(maths.log2(rawScale))
        let idealScale = maths.exp2(exponent)
        self.init(scale: Float(idealScale))
    }

    init<BV>(bounds: Box<BV>, precision: NumericPrecision)  where BV: SIMD, BV.Scalar: BinaryFloatingPoint {
        self.init(maxMagnitude: Float(bounds.maxMagnitude), precision: precision)
    }

    init(for points: some Sequence<SIMD2<Float>>, precision: NumericPrecision) {
        var maxVal: Float = 0.0
        for p in points {
            maxVal = max(maxVal, abs(p.x), abs(p.y))
        }
        self.init(maxMagnitude: maxVal, precision: precision)
    }

    init(for points: some Sequence<SIMD3<Float>>, precision: NumericPrecision) {
        var maxVal: Float = 0.0
        for p in points {
            maxVal = max(maxVal, abs(p.x), abs(p.y), abs(p.z))
        }
        self.init(maxMagnitude: maxVal, precision: precision)
    }
}

struct ReversibleVertexMap3: IMutableVectorTable<SIMD3<Int32>> {
    let scale: IntConversion
    private var unique: UniqueVertexMap<Vec>

    init(scale: IntConversion, unique: UniqueVertexMap<Vec> = .init()) {
        self.scale = scale
        self.unique = unique
    }

    var count: Int { unique.count }

    subscript(index: Int) -> Vec {
        unique[index]
    }

    mutating func insertOrGetIndex(for point: Vec) -> Int {
        unique.insertOrGetIndex(for: point)
    }

    mutating func insert(float3: SIMD3<Float>) {
        _ = unique.insertOrGetIndex(for: scale.int3(float3))
    }

    func lookup(_ float3: SIMD3<Float>) -> Int {
        unique.findExistingPoint(scale.int3(float3))!
    }

    func float3(_ index: Int) -> SIMD3<Float> {
        scale.float3(self[index])
    }
}

extension ReversibleVertexMap3 {

    init(_ points: [SIMD3<Float>], precision: NumericPrecision = .medium) {
        let scale = IntConversion(for: points, precision: precision)
        var map = UniqueVertexMap<Vec>()
        for p in points {
            _ = map.insertOrGetIndex(for: scale.int3(p))
        }
        self.init(scale: scale, unique: map)
    }

    var points: [SIMD3<Float>] {
        unique.iPoints.map(scale.float3)
    }
}

struct ReversibleVertexMap2: IMutableVectorTable<SIMD2<Int32>> {
    let scale: IntConversion
    private var unique: UniqueVertexMap<Vec>

    init(scale: IntConversion, unique: UniqueVertexMap<Vec> = .init()) {
        self.scale = scale
        self.unique = unique
    }

    var count: Int { unique.count }

    subscript(index: Int) -> Vec {
        unique[index]
    }

    mutating func insertOrGetIndex(for point: Vec) -> Int {
        unique.insertOrGetIndex(for: point)
    }

    mutating func insert(float2: SIMD2<Float>) {
        _ = insertOrGetIndex(for: scale.int2(float2))
    }

    func lookup(_ float2: SIMD2<Float>) -> Int {
        unique.findExistingPoint(scale.int2(float2))!
    }

    func float2(_ index: Int) -> SIMD2<Float> {
        scale.float2(self[index])
    }
}
