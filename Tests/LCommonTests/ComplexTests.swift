import Testing
@testable import LCommon

@Suite struct ComplexTests {
    typealias Cx = Complex<Double>

    private func approx(_ a: Cx, _ b: Cx, _ tol: Double = 1e-12) -> Bool {
        (a - b).length <= tol * Swift.max(1, a.length, b.length)
    }

    @Test func arithmetic() {
        let a = Cx(1, 2), b = Cx(3, -4)
        #expect(a + b == Cx(4, -2))
        #expect(a - b == Cx(-2, 6))
        #expect(a * b == Cx(11, 2))
        #expect(Cx.i * Cx.i == -Cx.one)
        #expect(approx(a / b * b, a))
        #expect(a * 2 == Cx(2, 4))
        #expect(a / 2 == Cx(0.5, 1))
        #expect(a.conjugate == Cx(1, -2))
        #expect(a * a.conjugate == Cx(a.lengthSquared, 0))
    }

    @Test func scalarOverloads() {
        let z = Cx(1, 2), s = 2.0
        #expect(z * s == Cx(2, 4))
        #expect(s * z == Cx(2, 4))
        #expect(z / s == Cx(0.5, 1))
    }

    @Test func numericConformance() {
        let z: Cx = 3
        #expect(z == Cx(3, 0))
        #expect([Cx(1, 1), Cx(2, -1), Cx(0, 3)].reduce(.zero, +) == Cx(3, 3))
        var w = Cx(1, 1)
        w *= w
        #expect(w == Cx(0, 2))
    }

    @Test func magnitude() {
        let z = Cx(3, 4)
        #expect(z.lengthSquared == 25)
        #expect(z.length == 5)
        #expect(z.magnitude == 5)  // Euclidean, not max(|re|, |im|)
    }

    @Test func reciprocal() throws {
        let z = Cx(1, -1)
        #expect(approx(z * (try #require(z.reciprocal)), .one))
        #expect(Cx.zero.reciprocal == nil)
    }

    @Test func polar() {
        let z = Cx(length: 2, phase: .pi / 2)
        #expect(approx(z, Cx(0, 2)))
        #expect(abs(Cx(-1, 0).phase - .pi) < 1e-12)
        // Euler: e^(iπ) = -1
        #expect(approx(Cx.exp(Cx(0, .pi)), -Cx.one))
        let f = Complex<Float>(length: 1, phase: 0)
        #expect(f == Complex<Float>(1, 0))
    }

    @Test func description() {
        #expect(Cx(1, 2).description == "1.0 + 2.0i")
        #expect(Cx(1, -2).description == "1.0 - 2.0i")
    }
}
