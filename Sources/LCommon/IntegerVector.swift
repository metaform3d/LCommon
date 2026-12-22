
public protocol IntegerVector: Hashable {
    static var dimension: Int { get }
    func neighboring(_ other: Self) -> Bool
    var neighbors: [Self] { get }
}

extension SIMD2: IntegerVector where Scalar: SignedInteger {
    public static var dimension: Int { 2 }

    public func neighboring(_ other: Self) -> Bool {
        return abs(x - other.x) <= 1 && abs(y - other.y) <= 1
    }

    public var neighbors: [SIMD2<Scalar>] {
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
    public static var dimension: Int { 3 }

    public func neighboring(_ other: Self) -> Bool {
        return abs(x - other.x) <= 1 && abs(y - other.y) <= 1 && abs(z - other.z) <= 1
    }

    public var neighbors: [SIMD3<Scalar>] {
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

    public var dbFloat: SIMD2<Float> {
        .init(Float(x) / 100, Float(y) / 100)
    }
}

extension SIMD3 where Scalar == Int32 {

    public var dbFloat: SIMD3<Float> {
        .init(Float(x) / 100, Float(y) / 100, Float(z) / 100)
    }
}

// MARK: Conversion & Storage

public protocol IVectorTable<Vec> {
    associatedtype Vec: IntegerVector
    var count: Int { get }
    subscript(index: Int) -> Vec { get }
}

public protocol IMutableVectorTable<Vec>: IVectorTable {
    mutating func insertOrGetIndex(for point: Vec) -> Int
}

extension IVectorTable {

    public var iPoints: some Sequence<Vec> {
        IndexBasedSequence { i in
            guard i < count else { return nil }
            return self[i]
        }
    }
}

extension Array: IVectorTable where Element: IntegerVector {
    public typealias Vec = Element
}

public struct IVecCollection<Vec: IntegerVector>: IVectorTable {
    public let count: Int
    private let lookup: (Int) -> Vec

    public init<C>(_ collection: C) where C: Collection, C.Element == Vec, C.Index == Int {
        self.count = collection.count
        self.lookup = { collection[collection.index(collection.startIndex, offsetBy: $0)] }
    }

    public subscript(index: Int) -> Vec {
        lookup(index)
    }
}

public struct IVecAxisProjection<SI>: IVectorTable where SI: SIMDScalar & SignedInteger & FixedWidthInteger {
    public typealias Vec = SIMD2<SI>

    public let axis: Axis3D
    public let count: Int
    private let src: (Int) -> SIMD3<SI>

    public subscript(index: Int) -> SIMD2<SI> {
        axis.project(src(index))
    }

    public init<S: IVectorTable>(_ src: S, axis: Axis3D) where S.Vec == SIMD3<SI> {
        self.axis = axis
        self.count = src.count
        self.src = { src[$0] }
    }

    public init(poly: [Int], vertices: some IVectorTable<SIMD3<SI>>) {
        let bound = IBox(fitting: poly.lazy.map { vertices[$0] })
        self.axis = .init(rawValue: bound.minDimension)!
        self.count = poly.count
        self.src = { vertices[poly[$0]] }
    }
}

public struct UniqueVertexMap<Vec: IntegerVector>: IMutableVectorTable {
    private var vertices: [Vec] = []
    private var hash: [Vec: Int] = [:]

    public init() {}

    public var count: Int { vertices.count }

    public subscript(index: Int) -> Vec {
        vertices[index]
    }

    public func findExistingPoint(_ point: Vec) -> Int? {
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

    public mutating func insertOrGetIndex(for point: Vec) -> Int {
        if let existingIndex = findExistingPoint(point) {
            return existingIndex
        }
        let newIndex = vertices.count
        vertices.append(point)
        hash[point] = newIndex
        return newIndex
    }
}

public enum NumericPrecision: Int, Sendable {
    case fine = 20   // collapse 4 mantissa bits
    case medium = 18 // collapse 6 bits
    case coarse = 16 // collapse 8 bits
}

public struct IntConversion: Sendable {
    public let scale: Float

    public init(scale: Float) {
        self.scale = scale
    }

    public func int(_ f: Float) -> Int32 {
        Int32((f * scale).rounded())
    }

    public func float(_ i: Int32) -> Float {
        Float(i) / scale
    }

    public func int2(_ pos: SIMD2<Float>) -> SIMD2<Int32> {
        .init(int(pos.x), int(pos.y))
    }

    public func float2(_ pos: SIMD2<Int32>) -> SIMD2<Float> {
        .init(float(pos.x), float(pos.y))
    }

    public func int3(_ pos: SIMD3<Float>) -> SIMD3<Int32> {
        .init(int(pos.x), int(pos.y), int(pos.z))
    }

    public func float3(_ pos: SIMD3<Int32>) -> SIMD3<Float> {
        .init(float(pos.x), float(pos.y), float(pos.z))
    }
}

extension IntConversion {

    public init(maxMagnitude maxVal: Float, precision: NumericPrecision) {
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

    public init<BV>(bounds: Box<BV>, precision: NumericPrecision)  where BV: SIMD, BV.Scalar: BinaryFloatingPoint {
        self.init(maxMagnitude: Float(bounds.maxMagnitude), precision: precision)
    }

    public init(for points: some Sequence<SIMD2<Float>>, precision: NumericPrecision) {
        var maxVal: Float = 0.0
        for p in points {
            maxVal = max(maxVal, abs(p.x), abs(p.y))
        }
        self.init(maxMagnitude: maxVal, precision: precision)
    }

    public init(for points: some Sequence<SIMD3<Float>>, precision: NumericPrecision) {
        var maxVal: Float = 0.0
        for p in points {
            maxVal = max(maxVal, abs(p.x), abs(p.y), abs(p.z))
        }
        self.init(maxMagnitude: maxVal, precision: precision)
    }
}

public struct ReversibleVertexMap3: IMutableVectorTable<SIMD3<Int32>>, Sendable {
    public let scale: IntConversion
    private var unique: UniqueVertexMap<Vec>

    public init(scale: IntConversion, unique: UniqueVertexMap<Vec> = .init()) {
        self.scale = scale
        self.unique = unique
    }

    public var count: Int { unique.count }

    public subscript(index: Int) -> Vec {
        unique[index]
    }

    public mutating func insertOrGetIndex(for point: Vec) -> Int {
        unique.insertOrGetIndex(for: point)
    }

    public mutating func insert(float3: SIMD3<Float>) {
        _ = unique.insertOrGetIndex(for: scale.int3(float3))
    }

    public func lookup(_ float3: SIMD3<Float>) -> Int {
        unique.findExistingPoint(scale.int3(float3))!
    }

    public func float3(_ index: Int) -> SIMD3<Float> {
        scale.float3(self[index])
    }
}

extension ReversibleVertexMap3 {

    public init(_ points: [SIMD3<Float>], precision: NumericPrecision = .medium) {
        let scale = IntConversion(for: points, precision: precision)
        var map = UniqueVertexMap<Vec>()
        for p in points {
            _ = map.insertOrGetIndex(for: scale.int3(p))
        }
        self.init(scale: scale, unique: map)
    }

    public var points: [SIMD3<Float>] {
        unique.iPoints.map(scale.float3)
    }
}

public struct ReversibleVertexMap2: IMutableVectorTable<SIMD2<Int32>>, Sendable {
    public let scale: IntConversion
    private var unique: UniqueVertexMap<Vec>

    public init(scale: IntConversion, unique: UniqueVertexMap<Vec> = .init()) {
        self.scale = scale
        self.unique = unique
    }

    public var count: Int { unique.count }

    public subscript(index: Int) -> Vec {
        unique[index]
    }

    public mutating func insertOrGetIndex(for point: Vec) -> Int {
        unique.insertOrGetIndex(for: point)
    }

    public mutating func insert(float2: SIMD2<Float>) {
        _ = insertOrGetIndex(for: scale.int2(float2))
    }

    public func lookup(_ float2: SIMD2<Float>) -> Int {
        unique.findExistingPoint(scale.int2(float2))!
    }

    public func float2(_ index: Int) -> SIMD2<Float> {
        scale.float2(self[index])
    }
}

extension UniqueVertexMap: Sendable where Vec: Sendable {}
