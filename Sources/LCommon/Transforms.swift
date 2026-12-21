#if canImport(simd)
import simd
#endif

// Quaternions and 3x3 / 4x4 matrices built on the standard library SIMD types.
//
// Conventions (matching Apple's simd so values can be bridged directly):
// - Matrices are column-major: `c0`, `c1`, ... are columns.
// - Vectors are column vectors: transform with `m * v`, compose with `a * b`
//   (applies `b` first, then `a`).
// - Right-handed coordinates; rotations by positive angles are counterclockwise
//   when looking down the axis toward the origin.
// - Quaternions store (x, y, z) = imaginary part, w = real part, like simd_quatf.

// MARK: - Mat3

public struct Mat3: Hashable, Sendable {
    public var c0: SIMD3<Float>
    public var c1: SIMD3<Float>
    public var c2: SIMD3<Float>

    public init(_ c0: SIMD3<Float>, _ c1: SIMD3<Float>, _ c2: SIMD3<Float>) {
        self.c0 = c0
        self.c1 = c1
        self.c2 = c2
    }

    public init(rows r0: SIMD3<Float>, _ r1: SIMD3<Float>, _ r2: SIMD3<Float>) {
        self.init(r0, r1, r2)
        self = transpose
    }

    public init(diagonal d: SIMD3<Float>) {
        self.init([d.x, 0, 0], [0, d.y, 0], [0, 0, d.z])
    }

    public static let identity = Mat3(diagonal: [1, 1, 1])
    public static let zero = Mat3(.zero, .zero, .zero)

    /// Column access by index (0...2).
    public subscript(column: Int) -> SIMD3<Float> {
        get {
            switch column {
            case 0: c0
            case 1: c1
            case 2: c2
            default: fatalError("Mat3 column \(column) out of range")
            }
        }
        set {
            switch column {
            case 0: c0 = newValue
            case 1: c1 = newValue
            case 2: c2 = newValue
            default: fatalError("Mat3 column \(column) out of range")
            }
        }
    }

    /// Element access by (column, row).
    public subscript(column: Int, row: Int) -> Float {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: Mat3 {
        Mat3([c0.x, c1.x, c2.x],
             [c0.y, c1.y, c2.y],
             [c0.z, c1.z, c2.z])
    }

    public var determinant: Float {
        c0.dot(c1.cross(c2))
    }

    /// The inverse, or nil if the matrix is singular.
    public var inverse: Mat3? {
        let r0 = c1.cross(c2)
        let r1 = c2.cross(c0)
        let r2 = c0.cross(c1)
        let det = r2.dot(c2)
        guard abs(det) > .ulpOfOne else { return nil }
        return Mat3(rows: r0 / det, r1 / det, r2 / det)
    }

    /// Rotation matrix for a unit quaternion.
    public init(_ q: Quat) {
        let x = q.vector.x, y = q.vector.y, z = q.vector.z, w = q.vector.w
        let xx = x * x, yy = y * y, zz = z * z
        let xy = x * y, xz = x * z, yz = y * z
        let wx = w * x, wy = w * y, wz = w * z
        self.init([1 - 2 * (yy + zz), 2 * (xy + wz), 2 * (xz - wy)],
                  [2 * (xy - wz), 1 - 2 * (xx + zz), 2 * (yz + wx)],
                  [2 * (xz + wy), 2 * (yz - wx), 1 - 2 * (xx + yy)])
    }

    public static func rotation(angle: Float, axis: SIMD3<Float>) -> Mat3 {
        Mat3(Quat(angle: angle, axis: axis))
    }

    public static func scale(_ s: SIMD3<Float>) -> Mat3 {
        Mat3(diagonal: s)
    }

    public static func * (m: Mat3, v: SIMD3<Float>) -> SIMD3<Float> {
        m.c0 * v.x + m.c1 * v.y + m.c2 * v.z
    }

    public static func * (a: Mat3, b: Mat3) -> Mat3 {
        Mat3(a * b.c0, a * b.c1, a * b.c2)
    }

    public static func * (m: Mat3, s: Float) -> Mat3 {
        Mat3(m.c0 * s, m.c1 * s, m.c2 * s)
    }

    public static func + (a: Mat3, b: Mat3) -> Mat3 {
        Mat3(a.c0 + b.c0, a.c1 + b.c1, a.c2 + b.c2)
    }

    public static func - (a: Mat3, b: Mat3) -> Mat3 {
        Mat3(a.c0 - b.c0, a.c1 - b.c1, a.c2 - b.c2)
    }
}

// MARK: - Mat4

public struct Mat4: Hashable, Sendable {
    public var c0: SIMD4<Float>
    public var c1: SIMD4<Float>
    public var c2: SIMD4<Float>
    public var c3: SIMD4<Float>

    public init(_ c0: SIMD4<Float>, _ c1: SIMD4<Float>, _ c2: SIMD4<Float>, _ c3: SIMD4<Float>) {
        self.c0 = c0
        self.c1 = c1
        self.c2 = c2
        self.c3 = c3
    }

    public init(rows r0: SIMD4<Float>, _ r1: SIMD4<Float>, _ r2: SIMD4<Float>, _ r3: SIMD4<Float>) {
        self.init(r0, r1, r2, r3)
        self = transpose
    }

    public init(diagonal d: SIMD4<Float>) {
        self.init([d.x, 0, 0, 0], [0, d.y, 0, 0], [0, 0, d.z, 0], [0, 0, 0, d.w])
    }

    /// Embeds a 3x3 matrix in the upper-left, with an optional translation.
    public init(_ m: Mat3, translation t: SIMD3<Float> = .zero) {
        self.init(SIMD4(m.c0, 0), SIMD4(m.c1, 0), SIMD4(m.c2, 0), SIMD4(t, 1))
    }

    public static let identity = Mat4(diagonal: [1, 1, 1, 1])
    public static let zero = Mat4(.zero, .zero, .zero, .zero)

    /// Column access by index (0...3).
    public subscript(column: Int) -> SIMD4<Float> {
        get {
            switch column {
            case 0: c0
            case 1: c1
            case 2: c2
            case 3: c3
            default: fatalError("Mat4 column \(column) out of range")
            }
        }
        set {
            switch column {
            case 0: c0 = newValue
            case 1: c1 = newValue
            case 2: c2 = newValue
            case 3: c3 = newValue
            default: fatalError("Mat4 column \(column) out of range")
            }
        }
    }

    /// Element access by (column, row).
    public subscript(column: Int, row: Int) -> Float {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: Mat4 {
        Mat4([c0.x, c1.x, c2.x, c3.x],
             [c0.y, c1.y, c2.y, c3.y],
             [c0.z, c1.z, c2.z, c3.z],
             [c0.w, c1.w, c2.w, c3.w])
    }

    /// The upper-left 3x3 (rotation and scale of an affine transform).
    public var upperLeft: Mat3 {
        Mat3(c0.xyz, c1.xyz, c2.xyz)
    }

    /// The translation part of an affine transform.
    public var translation: SIMD3<Float> {
        get { c3.xyz }
        set { c3 = SIMD4(newValue, c3.w) }
    }

    // Determinant and inverse use the cross-product formulation from
    // Lengyel, "Foundations of Game Engine Development", vol. 1, 1.7.5.
    private var crossTerms: (s: SIMD3<Float>, t: SIMD3<Float>, u: SIMD3<Float>, v: SIMD3<Float>) {
        let a = c0.xyz, b = c1.xyz, c = c2.xyz, d = c3.xyz
        let x = c0.w, y = c1.w, z = c2.w, w = c3.w
        return (a.cross(b), c.cross(d), a * y - b * x, c * w - d * z)
    }

    public var determinant: Float {
        let (s, t, u, v) = crossTerms
        return s.dot(v) + t.dot(u)
    }

    /// The inverse, or nil if the matrix is singular.
    public var inverse: Mat4? {
        let a = c0.xyz, b = c1.xyz, c = c2.xyz, d = c3.xyz
        let x = c0.w, y = c1.w, z = c2.w, w = c3.w
        var (s, t, u, v) = crossTerms
        let det = s.dot(v) + t.dot(u)
        guard abs(det) > .ulpOfOne else { return nil }
        let invDet = 1 / det
        s *= invDet; t *= invDet; u *= invDet; v *= invDet

        let r0 = b.cross(v) + t * y
        let r1 = v.cross(a) - t * x
        let r2 = d.cross(u) + s * w
        let r3 = u.cross(c) - s * z
        return Mat4(rows: SIMD4(r0, -b.dot(t)),
                    SIMD4(r1, a.dot(t)),
                    SIMD4(r2, -d.dot(s)),
                    SIMD4(r3, c.dot(s)))
    }

    // MARK: Construction

    public static func translation(_ t: SIMD3<Float>) -> Mat4 {
        Mat4(.identity, translation: t)
    }

    public static func scale(_ s: SIMD3<Float>) -> Mat4 {
        Mat4(diagonal: SIMD4(s, 1))
    }

    public static func rotation(_ q: Quat) -> Mat4 {
        Mat4(Mat3(q))
    }

    public static func rotation(angle: Float, axis: SIMD3<Float>) -> Mat4 {
        Mat4(Mat3.rotation(angle: angle, axis: axis))
    }

    /// Scale, then rotate, then translate.
    public init(translation t: SIMD3<Float>, rotation q: Quat, scale s: SIMD3<Float> = [1, 1, 1]) {
        self.init(Mat3(q) * Mat3(diagonal: s), translation: t)
    }

    /// Right-handed view matrix: the camera at `eye` looks toward `target`
    /// down its local -Z axis, with `up` roughly along its local +Y.
    public static func lookAt(eye: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float>) -> Mat4? {
        guard
            let f = (target - eye).normalized(),
            let s = f.cross(up).normalized()
        else { return nil }
        let u = s.cross(f)
        return Mat4(rows: SIMD4(s, -s.dot(eye)),
                    SIMD4(u, -u.dot(eye)),
                    SIMD4(-f, f.dot(eye)),
                    [0, 0, 0, 1])
    }

    /// Right-handed perspective projection mapping view-space depth
    /// `-near...-far` to clip-space z `0...1` (Metal, Vulkan and Direct3D convention).
    /// - Parameter fovY: vertical field of view in radians.
    public static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> Mat4 {
        let half = fovY / 2
        let ys = maths.cos(half) / maths.sin(half)
        let xs = ys / aspect
        let zs = far / (near - far)
        return Mat4([xs, 0, 0, 0],
                    [0, ys, 0, 0],
                    [0, 0, zs, -1],
                    [0, 0, zs * near, 0])
    }

    // MARK: Application

    /// Transforms a point (w = 1), dividing by the resulting w for projective matrices.
    public func transformPoint(_ p: SIMD3<Float>) -> SIMD3<Float> {
        let r = self * SIMD4(p, 1)
        return r.w == 1 || r.w == 0 ? r.xyz : r.xyz / r.w
    }

    /// Transforms a direction (w = 0): translation is ignored.
    public func transformDirection(_ v: SIMD3<Float>) -> SIMD3<Float> {
        upperLeft * v
    }

    public static func * (m: Mat4, v: SIMD4<Float>) -> SIMD4<Float> {
        m.c0 * v.x + m.c1 * v.y + m.c2 * v.z + m.c3 * v.w
    }

    public static func * (a: Mat4, b: Mat4) -> Mat4 {
        Mat4(a * b.c0, a * b.c1, a * b.c2, a * b.c3)
    }

    public static func * (m: Mat4, s: Float) -> Mat4 {
        Mat4(m.c0 * s, m.c1 * s, m.c2 * s, m.c3 * s)
    }

    public static func + (a: Mat4, b: Mat4) -> Mat4 {
        Mat4(a.c0 + b.c0, a.c1 + b.c1, a.c2 + b.c2, a.c3 + b.c3)
    }

    public static func - (a: Mat4, b: Mat4) -> Mat4 {
        Mat4(a.c0 - b.c0, a.c1 - b.c1, a.c2 - b.c2, a.c3 - b.c3)
    }
}

// MARK: - Quat

public struct Quat: Hashable, Sendable {
    /// (x, y, z) is the imaginary part, w the real part.
    public var vector: SIMD4<Float>

    public init(vector: SIMD4<Float>) {
        self.vector = vector
    }

    public init(ix: Float, iy: Float, iz: Float, r: Float) {
        self.vector = [ix, iy, iz, r]
    }

    public init(real: Float, imag: SIMD3<Float>) {
        self.vector = SIMD4(imag, real)
    }

    public static let identity = Quat(real: 1, imag: .zero)

    public var real: Float {
        get { vector.w }
        set { vector.w = newValue }
    }

    public var imag: SIMD3<Float> {
        get { vector.xyz }
        set { vector = SIMD4(newValue, vector.w) }
    }

    /// Rotation by `angle` radians about `axis` (need not be normalized).
    /// A zero axis gives the identity.
    public init(angle: Float, axis: SIMD3<Float>) {
        guard let n = axis.normalized() else {
            self = .identity
            return
        }
        let half = angle / 2
        self.init(real: maths.cos(half), imag: n * maths.sin(half))
    }

    /// The shortest rotation taking direction `from` to direction `to`.
    /// Returns nil if either vector is zero.
    public init?(from: SIMD3<Float>, to: SIMD3<Float>) {
        guard let a = from.normalized(), let b = to.normalized() else { return nil }
        let d = a.dot(b)
        if d < -1 + 1e-6 {
            // Opposite directions: rotate half a turn about any perpendicular axis.
            let perp = a.orthogonalAxes()?.0 ?? .i
            self.init(real: 0, imag: perp)
            return
        }
        // Half-way quaternion: (1 + d, a × b), normalized.
        self.init(real: 1 + d, imag: a.cross(b))
        self = normalized
    }

    /// Rotation quaternion for a rotation matrix (orthonormal, determinant +1).
    public init(_ m: Mat3) {
        let trace = m.c0.x + m.c1.y + m.c2.z
        if trace > 0 {
            let s = maths.sqrt(trace + 1) * 2
            self.init(ix: (m.c1.z - m.c2.y) / s,
                      iy: (m.c2.x - m.c0.z) / s,
                      iz: (m.c0.y - m.c1.x) / s,
                      r: s / 4)
        } else if m.c0.x > m.c1.y && m.c0.x > m.c2.z {
            let s = maths.sqrt(1 + m.c0.x - m.c1.y - m.c2.z) * 2
            self.init(ix: s / 4,
                      iy: (m.c1.x + m.c0.y) / s,
                      iz: (m.c2.x + m.c0.z) / s,
                      r: (m.c1.z - m.c2.y) / s)
        } else if m.c1.y > m.c2.z {
            let s = maths.sqrt(1 + m.c1.y - m.c0.x - m.c2.z) * 2
            self.init(ix: (m.c1.x + m.c0.y) / s,
                      iy: s / 4,
                      iz: (m.c2.y + m.c1.z) / s,
                      r: (m.c2.x - m.c0.z) / s)
        } else {
            let s = maths.sqrt(1 + m.c2.z - m.c0.x - m.c1.y) * 2
            self.init(ix: (m.c2.x + m.c0.z) / s,
                      iy: (m.c2.y + m.c1.z) / s,
                      iz: s / 4,
                      r: (m.c0.y - m.c1.x) / s)
        }
    }

    /// Rotation angle in radians, in 0...2π.
    public var angle: Float {
        2 * maths.atan2(imag.length, real)
    }

    /// Rotation axis, or nil for the identity rotation.
    public var axis: SIMD3<Float>? {
        imag.normalized()
    }

    public var length: Float {
        dot(self).squareRoot()
    }

    public var normalized: Quat {
        let len = length
        return len > 0 ? Quat(vector: vector / len) : .identity
    }

    public var conjugate: Quat {
        Quat(real: real, imag: -imag)
    }

    /// The inverse, or nil for the zero quaternion. For unit quaternions this equals `conjugate`.
    public var inverse: Quat? {
        let lenSq = dot(self)
        guard lenSq > 0 else { return nil }
        return Quat(vector: conjugate.vector / lenSq)
    }

    public func dot(_ other: Quat) -> Float {
        (vector * other.vector).sum()
    }

    /// Rotates `v` by this (unit) quaternion.
    public func act(_ v: SIMD3<Float>) -> SIMD3<Float> {
        let t = imag.cross(v) * 2
        return v + t * real + imag.cross(t)
    }

    /// Spherical interpolation along the shortest arc, at constant angular speed.
    public func slerp(to other: Quat, _ t: Float) -> Quat {
        var end = other
        var cosTheta = dot(other)
        if cosTheta < 0 {
            end = Quat(vector: -other.vector)
            cosTheta = -cosTheta
        }
        if cosTheta > 1 - 1e-5 {
            // Nearly parallel: linear interpolation is accurate and avoids dividing by ~0.
            return Quat(vector: vector + (end.vector - vector) * t).normalized
        }
        let theta = maths.atan2((1 - cosTheta * cosTheta).squareRoot(), cosTheta)
        let sinTheta = maths.sin(theta)
        let wa = maths.sin((1 - t) * theta) / sinTheta
        let wb = maths.sin(t * theta) / sinTheta
        return Quat(vector: vector * wa + end.vector * wb)
    }

    /// Hamilton product: `a * b` rotates by `b` first, then `a`.
    public static func * (a: Quat, b: Quat) -> Quat {
        Quat(real: a.real * b.real - a.imag.dot(b.imag),
             imag: b.imag * a.real + a.imag * b.real + a.imag.cross(b.imag))
    }

    public static func * (q: Quat, v: SIMD3<Float>) -> SIMD3<Float> {
        q.act(v)
    }
}

private extension SIMD4 where Scalar == Float {
    var xyz: SIMD3<Float> { SIMD3(x, y, z) }
}

#if canImport(simd)
// Zero-cost bridges to Apple's simd types (identical layouts and conventions).
public extension Mat3 {
    init(_ m: simd_float3x3) { self.init(m.columns.0, m.columns.1, m.columns.2) }
    var simd: simd_float3x3 { simd_float3x3(c0, c1, c2) }
}

public extension Mat4 {
    init(_ m: simd_float4x4) { self.init(m.columns.0, m.columns.1, m.columns.2, m.columns.3) }
    var simd: simd_float4x4 { simd_float4x4(c0, c1, c2, c3) }
}

public extension Quat {
    init(_ q: simd_quatf) { self.init(vector: q.vector) }
    var simd: simd_quatf { simd_quatf(vector: vector) }
}
#endif
