/// A complex number `real + imaginary·i`.
///
/// Unlike swift-numerics, `magnitude` here is the usual Euclidean absolute value |z|.
/// Use `lengthSquared` for comparisons to avoid the square root.
public struct Complex<RealType: BinaryFloatingPoint>: Hashable, Sendable where RealType: Sendable {
    public var real: RealType
    public var imaginary: RealType

    public init(_ real: RealType, _ imaginary: RealType) {
        self.real = real
        self.imaginary = imaginary
    }

    public init(real: RealType, imaginary: RealType = 0) {
        self.init(real, imaginary)
    }

    public static var zero: Self { Self(0, 0) }
    public static var one: Self { Self(1, 0) }
    public static var i: Self { Self(0, 1) }

    public var conjugate: Self { Self(real, -imaginary) }

    /// |z|²
    public var lengthSquared: RealType { real * real + imaginary * imaginary }

    /// |z|
    public var length: RealType { lengthSquared.squareRoot() }

    /// The reciprocal 1/z, or nil for zero.
    public var reciprocal: Self? {
        let d = lengthSquared
        guard d != 0 else { return nil }
        return Self(real / d, -imaginary / d)
    }
}

// MARK: Arithmetic

extension Complex: Numeric {
    public typealias Magnitude = RealType

    /// The Euclidean absolute value |z|, same as `length`.
    public var magnitude: RealType { length }

    public init(integerLiteral value: RealType.IntegerLiteralType) {
        self.init(RealType(integerLiteral: value), 0)
    }

    public init?<T: BinaryInteger>(exactly source: T) {
        guard let r = RealType(exactly: source) else { return nil }
        self.init(r, 0)
    }

    public static func + (a: Self, b: Self) -> Self {
        Self(a.real + b.real, a.imaginary + b.imaginary)
    }

    public static func - (a: Self, b: Self) -> Self {
        Self(a.real - b.real, a.imaginary - b.imaginary)
    }

    public static func * (a: Self, b: Self) -> Self {
        Self(a.real * b.real - a.imaginary * b.imaginary,
             a.real * b.imaginary + a.imaginary * b.real)
    }

    public static func += (a: inout Self, b: Self) { a = a + b }
    public static func -= (a: inout Self, b: Self) { a = a - b }
    public static func *= (a: inout Self, b: Self) { a = a * b }
}

extension Complex: SignedNumeric {
    public static prefix func - (z: Self) -> Self { Self(-z.real, -z.imaginary) }
}

public extension Complex {
    /// Division. Dividing by zero gives non-finite components, like floating-point division.
    static func / (a: Self, b: Self) -> Self {
        let d = b.lengthSquared
        return Self((a.real * b.real + a.imaginary * b.imaginary) / d,
                    (a.imaginary * b.real - a.real * b.imaginary) / d)
    }

    static func /= (a: inout Self, b: Self) { a = a / b }

    // Disfavored so that `z / 2` resolves to the Complex literal overload instead
    // of being ambiguous; the results are identical.
    @_disfavoredOverload
    static func * (z: Self, s: RealType) -> Self { Self(z.real * s, z.imaginary * s) }
    @_disfavoredOverload
    static func * (s: RealType, z: Self) -> Self { z * s }
    @_disfavoredOverload
    static func / (z: Self, s: RealType) -> Self { Self(z.real / s, z.imaginary / s) }
}

extension Complex: CustomStringConvertible {
    public var description: String {
        imaginary.sign == .minus
            ? "\(real) - \(-imaginary)i"
            : "\(real) + \(imaginary)i"
    }
}

// MARK: Polar form (Float and Double, via `maths`)

public extension Complex where RealType == Double {
    /// The angle from the positive real axis, in -π...π.
    var phase: Double { maths.atan2(imaginary, real) }

    init(length: Double, phase: Double) {
        self.init(length * maths.cos(phase), length * maths.sin(phase))
    }

    /// e^z
    static func exp(_ z: Self) -> Self {
        Self(length: maths.exp(z.real), phase: z.imaginary)
    }
}

public extension Complex where RealType == Float {
    /// The angle from the positive real axis, in -π...π.
    var phase: Float { maths.atan2(imaginary, real) }

    init(length: Float, phase: Float) {
        self.init(length * maths.cos(phase), length * maths.sin(phase))
    }

    /// e^z
    static func exp(_ z: Self) -> Self {
        Self(length: maths.exp(z.real), phase: z.imaginary)
    }
}
