import Testing
@testable import LCommon

// MARK: - Helpers

private let tolerance: Float = 1e-4

private func approx(_ a: Float, _ b: Float, _ tol: Float = tolerance) -> Bool {
    abs(a - b) <= tol * Swift.max(1, abs(a), abs(b))
}

private func approx<V: SIMD>(_ a: V, _ b: V, _ tol: Float = tolerance) -> Bool where V.Scalar == Float {
    a.indices.allSatisfy { approx(a[$0], b[$0], tol) }
}

private func approx(_ a: Mat3, _ b: Mat3, _ tol: Float = tolerance) -> Bool {
    (0..<3).allSatisfy { approx(a[$0], b[$0], tol) }
}

private func approx(_ a: Mat4, _ b: Mat4, _ tol: Float = tolerance) -> Bool {
    (0..<4).allSatisfy { approx(a[$0], b[$0], tol) }
}

/// Quaternions q and -q are the same rotation.
private func sameRotation(_ a: Quat, _ b: Quat, _ tol: Float = tolerance) -> Bool {
    approx(a.vector, b.vector, tol) || approx(a.vector, -b.vector, tol)
}

private let halfPi = Float.pi / 2

private let sampleRotations: [Quat] = [
    .identity,
    Quat(angle: halfPi, axis: .k),
    Quat(angle: 0.3, axis: [1, 2, 3]),
    Quat(angle: 2.5, axis: [-1, 0.5, 0.2]),
    // 180° turns exercise the non-positive-trace branches of Quat(Mat3).
    Quat(angle: .pi, axis: .i),
    Quat(angle: .pi, axis: .j),
    Quat(angle: .pi, axis: .k),
    Quat(angle: .pi, axis: [1, 1, 0]),
]

private let sampleVectors: [SIMD3<Float>] = [.i, .j, .k, [1, -2, 0.5], [-3, 0.25, 4]]

private let general3 = Mat3([2, 1, 0], [-1, 3, 2], [0.5, 0, 1])
private let general4 = Mat4([2, 1, 0, 0.5], [-1, 3, 2, 0], [0.5, 0, 1, -1], [1, 2, 3, 4])

// MARK: - Mat3

@Suite struct Mat3Tests {
    @Test func identityIsNeutral() {
        #expect(Mat3.identity * general3 == general3)
        #expect(general3 * Mat3.identity == general3)
        #expect(Mat3.identity * SIMD3<Float>(1, 2, 3) == [1, 2, 3])
    }

    @Test func columnMajorLayout() {
        let m = Mat3(rows: [1, 2, 3], [4, 5, 6], [7, 8, 9])
        #expect(m.c0 == [1, 4, 7])
        #expect(m[2, 0] == 3)  // column 2, row 0
        #expect(m * SIMD3<Float>(1, 0, 0) == [1, 4, 7])
        #expect(m.transpose.transpose == m)
    }

    @Test func determinant() {
        #expect(approx(Mat3.scale([2, 3, 4]).determinant, 24))
        #expect(approx(Mat3(Quat(angle: 0.7, axis: [1, 1, 1])).determinant, 1))
        let a = general3, b = Mat3(Quat(angle: 1, axis: .j)) * Mat3.scale([1, 2, 3])
        #expect(approx((a * b).determinant, a.determinant * b.determinant))
    }

    @Test func inverse() throws {
        let inv = try #require(general3.inverse)
        #expect(approx(general3 * inv, .identity))
        #expect(approx(inv * general3, .identity))
        #expect(Mat3([1, 2, 3], [2, 4, 6], [0, 0, 1]).inverse == nil)
    }

    @Test func rotationInverseIsTranspose() throws {
        for q in sampleRotations {
            let m = Mat3(q)
            #expect(approx(try #require(m.inverse), m.transpose))
        }
    }
}

// MARK: - Mat4

@Suite struct Mat4Tests {
    @Test func determinant() {
        #expect(approx(Mat4.scale([2, 3, 4]).determinant, 24))
        #expect(approx(Mat4.translation([5, 6, 7]).determinant, 1))
        let b = Mat4(translation: [1, 2, 3], rotation: Quat(angle: 1, axis: .j), scale: [1, 2, 3])
        #expect(approx((general4 * b).determinant, general4.determinant * b.determinant))
    }

    @Test func inverseGeneral() throws {
        let inv = try #require(general4.inverse)
        #expect(approx(general4 * inv, .identity))
        #expect(approx(inv * general4, .identity))
    }

    @Test func inverseAffine() throws {
        let m = Mat4(translation: [1, -2, 3], rotation: Quat(angle: 0.8, axis: [0, 1, 1]), scale: [2, 0.5, 3])
        let inv = try #require(m.inverse)
        #expect(approx(m * inv, .identity))
        for p in sampleVectors {
            #expect(approx(inv.transformPoint(m.transformPoint(p)), p))
        }
    }

    @Test func singular() {
        #expect(Mat4.scale([1, 0, 1]).inverse == nil)
    }

    @Test func pointsAndDirections() {
        let m = Mat4.translation([10, 20, 30]) * Mat4.rotation(angle: halfPi, axis: .k)
        #expect(approx(m.transformPoint(.i), [10, 21, 30]))
        #expect(approx(m.transformDirection(.i), .j))
        #expect(m.translation == [10, 20, 30])
        #expect(approx(m.upperLeft, Mat3.rotation(angle: halfPi, axis: .k)))
    }

    @Test func vectorApplying() {
        let m = Mat4(translation: [1, 2, 3], rotation: Quat(angle: halfPi, axis: .k))
        #expect(approx(SIMD3<Float>.i.applying(m), [1, 3, 3]))
    }

    @Test func compositionOrder() {
        // a * b applies b first.
        let t = Mat4.translation([1, 0, 0]), r = Mat4.rotation(angle: halfPi, axis: .k)
        #expect(approx((t * r).transformPoint(.i), [1, 1, 0]))
        #expect(approx((r * t).transformPoint(.i), [0, 2, 0]))
    }

    @Test func lookAt() throws {
        let eye: SIMD3<Float> = [1, 2, 3], target: SIMD3<Float> = [4, 2, -1]
        let view = try #require(Mat4.lookAt(eye: eye, target: target, up: .j))
        #expect(approx(view.transformPoint(eye), .zero))
        // The target lies straight ahead on -Z, 5 units away.
        #expect(approx(view.transformPoint(target), [0, 0, -5]))
        #expect(approx(view.transformDirection(.j).y, 1))
        #expect(Mat4.lookAt(eye: eye, target: eye, up: .j) == nil)
        #expect(Mat4.lookAt(eye: .zero, target: .j, up: .j) == nil)
    }

    @Test func perspective() {
        let p = Mat4.perspective(fovY: halfPi, aspect: 2, near: 0.5, far: 100)
        #expect(approx(p.transformPoint([0, 0, -0.5]).z, 0))
        #expect(approx(p.transformPoint([0, 0, -100]).z, 1))
        // With a 90° field of view, y == -z sits on the top edge; x == -2z on the right edge.
        #expect(approx(p.transformPoint([0, 3, -3]).y, 1))
        #expect(approx(p.transformPoint([6, 0, -3]).x, 1))
    }
}

// MARK: - Quat

@Suite struct QuatTests {
    @Test func axisAngleRotation() {
        let q = Quat(angle: halfPi, axis: .k)
        #expect(approx(q * SIMD3<Float>.i, .j))
        #expect(approx(q * SIMD3<Float>.j, -.i))
        #expect(approx(q * SIMD3<Float>.k, .k))
        #expect(Quat(angle: 1, axis: .zero) == .identity)
    }

    @Test func angleAndAxis() throws {
        let q = Quat(angle: 1.2, axis: [0, 3, 4])
        #expect(approx(q.angle, 1.2))
        #expect(approx(try #require(q.axis), [0, 0.6, 0.8]))
        #expect(Quat.identity.axis == nil)
    }

    @Test func matchesMatrix() {
        for q in sampleRotations {
            let m = Mat3(q)
            for v in sampleVectors {
                #expect(approx(q * v, m * v))
            }
        }
    }

    @Test func matrixRoundTrip() {
        for q in sampleRotations {
            #expect(sameRotation(Quat(Mat3(q)), q))
        }
    }

    @Test func compositionMatchesMatrices() {
        let a = sampleRotations[2], b = sampleRotations[3]
        #expect(approx(Mat3(a * b), Mat3(a) * Mat3(b)))
        // a * b applies b first.
        for v in sampleVectors {
            #expect(approx((a * b) * v, a * (b * v)))
        }
    }

    @Test func inverse() throws {
        for q in sampleRotations {
            #expect(sameRotation(q * q.conjugate, .identity))
        }
        let scaled = Quat(vector: [1, 2, 3, 4])
        #expect(sameRotation(scaled * (try #require(scaled.inverse)), .identity))
        #expect(Quat(vector: .zero).inverse == nil)
    }

    @Test func fromTo() throws {
        let pairs: [(SIMD3<Float>, SIMD3<Float>)] = [
            (.i, .j), ([1, 2, 3], [-2, 0.5, 1]), (.k, .k), (.i, -.i), ([0, 1, 1], [0, -1, -1]),
        ]
        for (from, to) in pairs {
            let q = try #require(Quat(from: from, to: to))
            #expect(approx(q.length, 1))
            #expect(approx(q * from.normalized()!, to.normalized()!))
        }
        #expect(Quat(from: .zero, to: .i) == nil)
    }

    @Test func slerp() {
        let a = Quat.identity, b = Quat(angle: 2, axis: .j)
        #expect(sameRotation(a.slerp(to: b, 0), a))
        #expect(sameRotation(a.slerp(to: b, 1), b))
        #expect(sameRotation(a.slerp(to: b, 0.25), Quat(angle: 0.5, axis: .j)))
        // Takes the short way round even when the end is given with the opposite sign.
        let negB = Quat(vector: -b.vector)
        #expect(sameRotation(a.slerp(to: negB, 0.5), Quat(angle: 1, axis: .j)))
        // Nearly identical inputs use the linear fallback and stay unit length.
        let c = Quat(angle: 1e-4, axis: .i)
        #expect(approx(a.slerp(to: c, 0.5).length, 1))
    }
}
