import Testing
@testable import LCommon

@Suite struct RandomTests {
    @Test func rotationIsUnitAndSeeded() {
        let a = Random(seed: 42), b = Random(seed: 42)
        for _ in 0..<100 {
            let q = a.rotation()
            #expect(abs(q.length - 1) < 1e-5)
            #expect(q == b.rotation())
        }
    }

    @Test func rotationIsUniform() {
        // For uniform rotations, rotating a fixed vector gives a uniform direction,
        // so each component of the result averages to ~0 and its square to ~1/3.
        let rng = Random(seed: 7)
        let n = 20_000
        var sum = SIMD3<Float>.zero, sumSq = SIMD3<Float>.zero
        for _ in 0..<n {
            let v = rng.rotation() * SIMD3<Float>.k
            sum += v
            sumSq += v * v
        }
        let mean = sum / Float(n), meanSq = sumSq / Float(n)
        for i in 0..<3 {
            #expect(abs(mean[i]) < 0.03)
            #expect(abs(meanSq[i] - 1 / 3) < 0.03)
        }
    }
}
