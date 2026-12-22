// Mesh-sizing helpers built on CommonCore's Random.

extension Random {
    
    private func approx(value: Int, count: Int = 4) -> Set<Int> {
        var result: Set<Int> = []
        for _ in 1 ... count {
            let factor = maths.exp2(range(-1, 1))
            result.insert(Int((factor * Float(value)).rounded()))
        }
        return result
    }
    
    public func boxSides(triangleCount num: Int) -> SIMD3<Int> {
        let halfCount = Float(num) / Float(4)
        func half(_ d: SIMD3<Int>) -> Float {
            Float(d.x * d.y + d.x * d.z + d.y * d.z)
        }
        func compare(a: SIMD3<Int>, b: SIMD3<Int>) -> Bool {
            abs(half(a) - halfCount) < abs(half(b) - halfCount)
        }
        var test = BestOfMany<SIMD3<Int>, Never>(compare: compare)
        let averageSide = Int(maths.sqrt(halfCount / 3).rounded())
        for i in approx(value: averageSide) {
            for j in approx(value: averageSide) {
                var k = Int((halfCount - Float(i * j)) / Float(i + j)) - 1
                while half([i, j, k]) < halfCount {
                    k += 1;
                }
                if i <= 0 || j <= 0 || k <= 0 {
                    continue
                }
                test.add([i, j, k])
                test.add([i - 1, j, k])
                test.add([i, j - 1, k])
                test.add([i, j, k - 1])
            }
        }
        return test.best ?? [averageSide, averageSide, averageSide]
    }
}
