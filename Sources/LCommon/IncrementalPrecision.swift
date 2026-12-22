// MARK: Scalars

public protocol CascadingInteger: BinaryInteger {
    init<I: BinaryInteger>(_ source: I)
}

public protocol IncrementalPrecisionInteger: CascadingInteger {
    associatedtype Doubled: CascadingInteger
}

extension Int32: IncrementalPrecisionInteger {
    public typealias Doubled = Int64
}

extension Int64: IncrementalPrecisionInteger {
    public typealias Doubled = Int128

    public var safe32: Int32? {
        guard self >= Int32.min && self <= Int32.max else { return nil }
        return Int32(self)
    }
}

extension Int128: CascadingInteger {

    public var safe32: Int32? {
        guard self >= Int32.min && self <= Int32.max else { return nil }
        return Int32(self)
    }
}

extension IncrementalPrecisionInteger {

    public var ipDouble: Doubled {
        Doubled(self)
    }

    public var fpCast: Double {
        Double(self)
    }

    public func ipSub(_ other: Self) -> Doubled {
        self.ipDouble - other.ipDouble
    }

    public func ipMult(_ other: Self) -> Doubled {
        self.ipDouble * other.ipDouble
    }

    public static func ipDet(a: Self, b: Self, c: Self, d: Self) -> Doubled {
        a.ipMult(d) - b.ipMult(c)
    }
}

extension Int32 {

    public func lerp(to other: Int32, _ t: Float) -> Int32 {
        let delta = other.ipSub(self)
        let steps = Int64((Double(delta) * Double(t)).rounded())
        let result = self.ipDouble + steps
        return result.safe32 ?? (t > 0.5 ? other : self)
    }
}

// MARK: Ratio128

public struct Ratio128: Sendable {
    public let num: Int128
    public let denom: Int128

    private init(nd n: Int128, _ d: Int128) {
        assert(d >= 0)
        self.num = n
        self.denom = d
    }

    public init(num n: Int128, denom d: Int128) {
        if d < 0 {
            self.init(nd: -n, -d)
        } else {
            self.init(nd: n, d)
        }
    }

    private static func roundDiv(_ n: Int128, _ d: Int128) -> Int128? {
        guard d != 0 else { return nil }
        if n >= 0 {
            return (n + (d / 2)) / d
        } else {
            return (n - (d / 2)) / d
        }
    }

    public var fraction: Double {
        Double(num) / Double(denom)
    }

    public var quotient: Int32? {
        Self.roundDiv(num, denom)?.safe32
    }

    private func shiftDown(_ shift: Int) -> (Int128, Int128) {
        let shiftedNumMag = num.magnitude >> shift
        let safeNum = num < 0 ? -Int128(shiftedNumMag) : Int128(shiftedNumMag)
        let safeDenom = Int128(denom.magnitude >> shift)
        return (safeNum, safeDenom)
    }

    public static func * (lhs: Ratio128, rhs: Int32) -> Ratio128 {
        let rhs128 = Int128(rhs)

        let (v, overflow) = lhs.num.multipliedReportingOverflow(by: rhs128)
        if !overflow {
            return Ratio128(num: v, denom: lhs.denom)
        }

        let usedBitsN = 128 - lhs.num.magnitude.leadingZeroBitCount
        let (safeNum, safeDenom) = lhs.shiftDown(max(0, usedBitsN - 95))
        return Ratio128(num: safeNum * rhs128, denom: safeDenom)
    }

    public static func * (lhs: Int32, rhs: Ratio128) -> Ratio128 {
        return rhs * lhs
    }

    private static func add(_ lhs: Ratio128, _ rhs: Int128) -> Ratio128 {
        let (term, overflow1) = lhs.denom.multipliedReportingOverflow(by: rhs)
        if !overflow1 {
            let (newNum, overflow2) = lhs.num.addingReportingOverflow(term)
            if !overflow2 {
                return Ratio128(num: newNum, denom: lhs.denom)
            }
        }

        let usedBitsN = 128 - lhs.num.magnitude.leadingZeroBitCount
        let usedBitsD = 128 - lhs.denom.magnitude.leadingZeroBitCount

        let shiftN = max(0, usedBitsN - 126)
        let shiftD = max(0, usedBitsD - 94)
        let (safeNum, safeDenom) = lhs.shiftDown(max(shiftN, shiftD))

        let newNum = safeNum + safeDenom * rhs
        return Ratio128(num: newNum, denom: safeDenom)
    }

    static prefix func - (ratio: Ratio128) -> Ratio128 {
        return Ratio128(num: -ratio.num, denom: ratio.denom)
    }

    public static func + (lhs: Ratio128, rhs: Int32) -> Ratio128 {
        return add(lhs, Int128(rhs))
    }

    public static func + (lhs: Int32, rhs: Ratio128) -> Ratio128 {
        return add(rhs, Int128(lhs))
    }

    public static func - (lhs: Ratio128, rhs: Int32) -> Ratio128 {
        return add(lhs, -Int128(rhs))
    }

    public static func - (lhs: Int32, rhs: Ratio128) -> Ratio128 {
        return -add(rhs, -Int128(lhs))
    }
}

extension Ratio128: Equatable, Comparable {

    public static func == (lhs: Ratio128, rhs: Ratio128) -> Bool {
        if lhs.denom == rhs.denom {
            return lhs.num == rhs.num
        }

        let (left, leftOverflow) = lhs.num.multipliedReportingOverflow(by: rhs.denom)
        let (right, rightOverflow) = rhs.num.multipliedReportingOverflow(by: lhs.denom)
        if !leftOverflow && !rightOverflow {
            return left == right
        }

        let leftFull = lhs.num.multipliedFullWidth(by: rhs.denom)
        let rightFull = rhs.num.multipliedFullWidth(by: lhs.denom)
        return leftFull.high == rightFull.high && leftFull.low == rightFull.low
    }

    public static func < (lhs: Ratio128, rhs: Ratio128) -> Bool {
        if lhs.denom == rhs.denom {
            return lhs.num < rhs.num
        }

        if (lhs.num < 0) != (rhs.num < 0) {
            return lhs.num < 0
        }

        let (left, leftOverflow) = lhs.num.multipliedReportingOverflow(by: rhs.denom)
        let (right, rightOverflow) = rhs.num.multipliedReportingOverflow(by: lhs.denom)
        if !leftOverflow && !rightOverflow {
            return left < right
        }
        let leftFull = lhs.num.multipliedFullWidth(by: rhs.denom)
        let rightFull = rhs.num.multipliedFullWidth(by: lhs.denom)
        if leftFull.high != rightFull.high {
            return leftFull.high < rightFull.high
        }
        return leftFull.low < rightFull.low
    }
}

// MARK: Vectors

public struct IPVector2_I128: Sendable {
    public let x: Int128
    public let y: Int128

    public init(x: Int128, y: Int128) {
        self.x = x
        self.y = y
    }
}

public struct IPVector3_I128: Sendable {
    public let x: Int128
    public let y: Int128
    public let z: Int128

    public init(x: Int128, y: Int128, z: Int128) {
        self.x = x
        self.y = y
        self.z = z
    }
}

extension SIMD2 where Scalar: IncrementalPrecisionInteger {

    public static func ipInit(_ x: Scalar, _ y: Scalar) -> Self {
        .init(x, y)
    }

    public var fpCast: SIMD2<Double> {
        .init(x.fpCast, y.fpCast)
    }

    public func ipDot(_ other: Self) -> Scalar.Doubled {
        let dx = x.ipMult(other.x)
        let dy = y.ipMult(other.y)
        return dx + dy
    }

    public func ipAdd(_ other: Self) -> Self {
        let dx = self.x + other.x
        let dy = self.y + other.y
        return .init(dx, dy)
    }
}

extension SIMD3 where Scalar: IncrementalPrecisionInteger {

    public static func ipInit(_ x: Scalar, _ y: Scalar, _ z: Scalar) -> Self {
        .init(x, y, z)
    }

    public var fpCast: SIMD3<Double> {
        .init(x.fpCast, y.fpCast, z.fpCast)
    }

    public func ipDot(_ other: Self) -> Scalar.Doubled {
        let dx = x.ipMult(other.x)
        let dy = y.ipMult(other.y)
        let dz = z.ipMult(other.z)
        return dx + dy + dz
    }

    public func ipAdd(_ other: Self) -> Self {
        let dx = self.x + other.x
        let dy = self.y + other.y
        let dz = self.z + other.z
        return .init(dx, dy, dz)
    }

    public func ipSub(_ other: Self) -> Self {
        let dx = self.x - other.x
        let dy = self.y - other.y
        let dz = self.z - other.z
        return .init(dx, dy, dz)
    }
}

extension SIMD2 where Scalar: IncrementalPrecisionInteger, Scalar.Doubled: SIMDScalar {

    public var ipDouble: SIMD2<Scalar.Doubled> {
        .init(x.ipDouble, y.ipDouble)
    }

    public func ipSub(_ other: Self) -> SIMD2<Scalar.Doubled> {
        let dx = self.x.ipSub(other.x)
        let dy = self.y.ipSub(other.y)
        return .init(dx, dy)
    }
}

extension SIMD2 where Scalar: IncrementalPrecisionInteger, Scalar.Doubled == Int128 {

    public var ipDouble: IPVector2_I128 {
        .init(x: x.ipDouble, y: y.ipDouble)
    }

    public func ipSub(_ other: Self) -> IPVector2_I128 {
        let dx = self.x.ipSub(other.x)
        let dy = self.y.ipSub(other.y)
        return .init(x: dx, y: dy)
    }

    public func ipCross(_ other: Self) -> Scalar.Doubled {
        return Scalar.ipDet(a: x, b: y, c: other.x, d: other.y)
    }
}

extension SIMD3 where Scalar: IncrementalPrecisionInteger, Scalar.Doubled: SIMDScalar {

    public var ipDouble: SIMD3<Scalar.Doubled> {
        .init(x.ipDouble, y.ipDouble, z.ipDouble)
    }

    public func ipCross(_ other: Self) -> SIMD3<Scalar.Doubled> {
        let dx = y.ipMult(other.z) - z.ipMult(other.y)
        let dy = z.ipMult(other.x) - x.ipMult(other.z)
        let dz = x.ipMult(other.y) - y.ipMult(other.x)
        return .init(dx, dy, dz)
    }
}

extension SIMD3 where Scalar: IncrementalPrecisionInteger, Scalar.Doubled == Int128 {

    public var ipDouble: IPVector3_I128 {
        .init(x: x.ipDouble, y: y.ipDouble, z: z.ipDouble)
    }

    public func ipCross(_ other: Self) -> IPVector3_I128 {
        let dx = y.ipMult(other.z) - z.ipMult(other.y)
        let dy = z.ipMult(other.x) - x.ipMult(other.z)
        let dz = x.ipMult(other.y) - y.ipMult(other.x)
        return .init(x: dx, y: dy, z: dz)
    }
}

public protocol RationalVector<Vec> {
    associatedtype Vec
    var denom: Int128 { get }
    var vec: Vec? { get }
}
