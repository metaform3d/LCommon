/**
 * A dense matrix of any size. Storage is a copy-on-write array, so copies are cheap until written, and
 * `transposed()` is a view that shares the storage rather than moving elements.
 */
public struct Matrix<Scalar: BinaryFloatingPoint & SIMDScalar & Sendable>: Sendable, Equatable, CustomStringConvertible {
    public let rows: Int
    public let columns: Int
    /// Row-major. When `isTransposed`, this is the untransposed (columns × rows) matrix.
    @usableFromInline internal var storage: [Scalar]
    @usableFromInline internal var isTransposed: Bool

    @inlinable internal init(rows: Int, columns: Int, storage: [Scalar], isTransposed: Bool) {
        self.rows = rows
        self.columns = columns
        self.storage = storage
        self.isTransposed = isTransposed
    }

    /// From values in row-major order.
    public init(rows: Int, columns: Int, values: [Scalar]) {
        precondition(rows >= 0 && columns >= 0, "negative size")
        precondition(values.count == rows * columns, "expected \(rows * columns) values")
        self.init(rows: rows, columns: columns, storage: values, isTransposed: false)
    }

    public init(rows: Int, columns: Int, repeating value: Scalar = 0) {
        self.init(rows: rows, columns: columns, values: Array(repeating: value, count: rows * columns))
    }

    /// From an array of rows, which must all be the same length.
    public init(_ rowArrays: [[Scalar]]) {
        let columns = rowArrays.first?.count ?? 0
        precondition(rowArrays.allSatisfy { $0.count == columns }, "rows differ in length")
        self.init(rows: rowArrays.count, columns: columns, values: rowArrays.flatMap { $0 })
    }

    public static func identity(_ size: Int) -> Matrix {
        var m = Matrix(rows: size, columns: size)
        for i in 0 ..< size { m.storage[i * size + i] = 1 }
        return m
    }

    /// A single-column matrix.
    public static func column(_ values: [Scalar]) -> Matrix {
        Matrix(rows: values.count, columns: 1, values: values)
    }

    /// A single-row matrix.
    public static func row(_ values: [Scalar]) -> Matrix {
        Matrix(rows: 1, columns: values.count, values: values)
    }

    /// A column of zeros with a one at `index`.
    public static func oneHot(size: Int, index: Int) -> Matrix {
        var m = Matrix(rows: size, columns: 1)
        m.storage[index] = 1
        return m
    }

    /// Elements uniform in ±`scale`.
    public static func random(rows: Int, columns: Int, scale: Scalar = 1, random: Random = Random()) -> Matrix {
        Matrix(rows: rows, columns: columns,
               values: (0 ..< rows * columns).map { _ in scale * Scalar(random.centered()) })
    }

    public var count: Int { rows * columns }

    /// O(1): shares storage with this matrix.
    public func transposed() -> Matrix {
        Matrix(rows: columns, columns: rows, storage: storage, isTransposed: !isTransposed)
    }

    /// The same matrix with storage in row-major order.
    public func contiguous() -> Matrix {
        isTransposed ? Matrix(rows: rows, columns: columns, values: values) : self
    }

    /// All elements in row-major order.
    public var values: [Scalar] {
        guard isTransposed else { return storage }
        var result: [Scalar] = []
        result.reserveCapacity(count)
        for r in 0 ..< rows {
            for c in 0 ..< columns {
                result.append(storage[c * rows + r])
            }
        }
        return result
    }

    @inlinable internal func offset(_ row: Int, _ column: Int) -> Int {
        isTransposed ? column * rows + row : row * columns + column
    }

    @inlinable public subscript(row: Int, column: Int) -> Scalar {
        get {
            precondition(row >= 0 && row < rows && column >= 0 && column < columns, "index out of range")
            return storage[offset(row, column)]
        }
        set {
            precondition(row >= 0 && row < rows && column >= 0 && column < columns, "index out of range")
            storage[offset(row, column)] = newValue
        }
    }

    public func row(_ index: Int) -> [Scalar] { (0 ..< columns).map { self[index, $0] } }
    public func column(_ index: Int) -> [Scalar] { (0 ..< rows).map { self[$0, index] } }

    // MARK: Elementwise

    /// Apply `transform` to every element. The result keeps this matrix's layout.
    public func map(_ transform: (Scalar) -> Scalar) -> Matrix {
        Matrix(rows: rows, columns: columns, storage: storage.map(transform), isTransposed: isTransposed)
    }

    private func combined(_ other: Matrix, _ op: (Scalar, Scalar) -> Scalar) -> Matrix {
        precondition(rows == other.rows && columns == other.columns, "matrix sizes differ")
        if isTransposed == other.isTransposed {
            return Matrix(rows: rows, columns: columns,
                          storage: zip(storage, other.storage).map(op), isTransposed: isTransposed)
        }
        return Matrix(rows: rows, columns: columns, values: zip(values, other.values).map(op))
    }

    public static func + (lhs: Matrix, rhs: Matrix) -> Matrix { lhs.combined(rhs, +) }
    public static func - (lhs: Matrix, rhs: Matrix) -> Matrix { lhs.combined(rhs, -) }
    public static prefix func - (m: Matrix) -> Matrix { m.map { -$0 } }
    public static func * (lhs: Matrix, rhs: Scalar) -> Matrix { lhs.map { $0 * rhs } }
    public static func * (lhs: Scalar, rhs: Matrix) -> Matrix { rhs.map { lhs * $0 } }
    public static func += (lhs: inout Matrix, rhs: Matrix) { lhs = lhs + rhs }
    public static func -= (lhs: inout Matrix, rhs: Matrix) { lhs = lhs - rhs }

    /// Elementwise (Hadamard) product.
    public func elementwiseProduct(_ other: Matrix) -> Matrix { combined(other, *) }

    // MARK: Products

    /// Dot product of `n` contiguous elements, accumulated in SIMD registers. Plain loops summing a
    /// float don't vectorize because the compiler won't reorder the additions.
    @inlinable internal static func dot(_ a: UnsafePointer<Scalar>, _ b: UnsafePointer<Scalar>, _ n: Int) -> Scalar {
        typealias V = SIMD8<Scalar>
        let width = V.scalarCount
        let stride = MemoryLayout<Scalar>.stride
        let ra = UnsafeRawPointer(a), rb = UnsafeRawPointer(b)
        var acc0 = V(), acc1 = V()
        var k = 0
        while k + 2 * width <= n {
            acc0 += ra.loadUnaligned(fromByteOffset: k * stride, as: V.self)
                * rb.loadUnaligned(fromByteOffset: k * stride, as: V.self)
            acc1 += ra.loadUnaligned(fromByteOffset: (k + width) * stride, as: V.self)
                * rb.loadUnaligned(fromByteOffset: (k + width) * stride, as: V.self)
            k += 2 * width
        }
        var sum = (acc0 + acc1).sum()
        while k < n {
            sum += a[k] * b[k]
            k += 1
        }
        return sum
    }

    /// `y += alpha * x` over `n` contiguous elements, in SIMD registers.
    @inlinable internal static func axpy(_ y: UnsafeMutablePointer<Scalar>, _ x: UnsafePointer<Scalar>,
                                         _ alpha: Scalar, _ n: Int) {
        typealias V = SIMD8<Scalar>
        let width = V.scalarCount
        let stride = MemoryLayout<Scalar>.stride
        let ry = UnsafeMutableRawPointer(y), rx = UnsafeRawPointer(x)
        let a = V(repeating: alpha)
        var k = 0
        while k + width <= n {
            let v = ry.loadUnaligned(fromByteOffset: k * stride, as: V.self)
                + a * rx.loadUnaligned(fromByteOffset: k * stride, as: V.self)
            ry.storeBytes(of: v, toByteOffset: k * stride, as: V.self)
            k += width
        }
        while k < n {
            y[k] += alpha * x[k]
            k += 1
        }
    }

    /// Matrix product.
    public static func * (lhs: Matrix, rhs: Matrix) -> Matrix {
        precondition(lhs.columns == rhs.rows, "can't multiply \(lhs.rows)×\(lhs.columns) by \(rhs.rows)×\(rhs.columns)")
        let a = lhs.contiguous()
        let m = a.rows, n = rhs.columns, inner = a.columns
        var result = [Scalar](repeating: 0, count: m * n)
        a.storage.withUnsafeBufferPointer { ap in
            rhs.storage.withUnsafeBufferPointer { bp in
                result.withUnsafeMutableBufferPointer { rp in
                    if rhs.isTransposed {
                        // rhs is stored by columns, so each result element is a dot product of contiguous rows
                        for i in 0 ..< m {
                            for j in 0 ..< n {
                                rp[i * n + j] = dot(ap.baseAddress! + i * inner, bp.baseAddress! + j * inner, inner)
                            }
                        }
                    } else {
                        // i-k-j order keeps the inner loop running along rows of rhs and result
                        for i in 0 ..< m {
                            for k in 0 ..< inner {
                                axpy(rp.baseAddress! + i * n, bp.baseAddress! + k * n, ap[i * inner + k], n)
                            }
                        }
                    }
                }
            }
        }
        return Matrix(rows: m, columns: n, values: result)
    }

    /// Matrix times column vector.
    public static func * (lhs: Matrix, rhs: [Scalar]) -> [Scalar] {
        precondition(lhs.columns == rhs.count, "vector length \(rhs.count) doesn't match \(lhs.columns) columns")
        var result = [Scalar](repeating: 0, count: lhs.rows)
        let rows = lhs.rows, columns = lhs.columns
        lhs.storage.withUnsafeBufferPointer { mp in
            rhs.withUnsafeBufferPointer { vp in
                result.withUnsafeMutableBufferPointer { rp in
                    if lhs.isTransposed {
                        // storage row c is column c of lhs: accumulate v[c] times it
                        for c in 0 ..< columns {
                            axpy(rp.baseAddress!, mp.baseAddress! + c * rows, vp[c], rows)
                        }
                    } else {
                        for r in 0 ..< rows {
                            rp[r] = dot(mp.baseAddress! + r * columns, vp.baseAddress!, columns)
                        }
                    }
                }
            }
        }
        return result
    }

    /// Add `scale * u vᵀ` to this matrix, where `u` has one element per row and `v` one per column.
    public mutating func addOuterProduct(_ u: [Scalar], _ v: [Scalar], scale: Scalar = 1) {
        precondition(u.count == rows && v.count == columns, "outer product size doesn't match")
        let rowStride = isTransposed ? 1 : columns
        let columnStride = isTransposed ? rows : 1
        storage.withUnsafeMutableBufferPointer { mp in
            v.withUnsafeBufferPointer { vp in
                for r in 0 ..< rows {
                    let ur = scale * u[r]
                    if columnStride == 1 {
                        Self.axpy(mp.baseAddress! + r * rowStride, vp.baseAddress!, ur, columns)
                    } else {
                        for c in 0 ..< columns {
                            mp[r * rowStride + c * columnStride] += ur * vp[c]
                        }
                    }
                }
            }
        }
    }

    // MARK: Other

    /**
     * A copy with some elements perturbed: on average `rate` of them, and always at least one. All the
     * changed elements get the same kind of change: reset to uniform in ±1 (10% of calls), nudged by up
     * to ±`rate` (40%), or scaled by up to ±`rate` (50%).
     */
    public func mutated(rate: Scalar, random: Random = Random()) -> Matrix {
        var result = self
        guard count > 0 else { return result }
        let r = Float(rate)
        let num = max(1, random.poisson(lambda: r * Float(count)))
        let p = random.uniform()
        for _ in 0 ..< num {
            let k = random.integer(count)
            if p < 0.1 {
                result.storage[k] = Scalar(random.centered())
            } else if p < 0.5 {
                result.storage[k] += Scalar(random.centered(r))
            } else {
                result.storage[k] *= 1 - Scalar(random.centered(r))
            }
        }
        return result
    }

    public static func == (lhs: Matrix, rhs: Matrix) -> Bool {
        lhs.rows == rhs.rows && lhs.columns == rhs.columns &&
            (lhs.isTransposed == rhs.isTransposed ? lhs.storage == rhs.storage : lhs.values == rhs.values)
    }

    /// One line per row, columns aligned.
    public var description: String {
        let cells = (0 ..< rows).map { r in (0 ..< columns).map { c in "\(Double(self[r, c]))" } }
        let widths = (0 ..< columns).map { c in cells.map { $0[c].count }.max() ?? 0 }
        return cells.map { row in
            "| " + zip(row, widths).map { String(repeating: " ", count: $1 - $0.count) + $0 }
                .joined(separator: " ") + " |"
        }.joined(separator: "\n")
    }
}

public typealias MatrixF = Matrix<Float>
public typealias MatrixD = Matrix<Double>
