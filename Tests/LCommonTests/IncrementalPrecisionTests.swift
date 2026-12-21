import Testing
@testable import LCommon

@Suite struct IncrementalPrecisionScalarTests {
    @Test func widening() {
        #expect(Int32.max.ipMult(Int32.max) == Int64(Int32.max) * Int64(Int32.max))
        #expect(Int32.min.ipSub(Int32.max) == -Int64(UInt32.max))
        #expect(Int32(7).ipDouble == Int64(7))
        #expect(Int64.max.ipMult(2) == Int128(Int64.max) * 2)
        #expect(Int32(-3).fpCast == -3.0)
    }

    @Test func determinant() {
        // | a b |
        // | c d |  = ad - bc, computed without overflow
        #expect(Int32.ipDet(a: 3, b: 2, c: 1, d: 4) == 10)
        let big = Int32.max
        #expect(Int32.ipDet(a: big, b: -big, c: big, d: big) == 2 * Int64(big) * Int64(big))
    }

    @Test func safe32() {
        #expect(Int64(Int32.max).safe32 == Int32.max)
        #expect(Int64(Int32.max) + 1 == Int64(2_147_483_648))
        #expect((Int64(Int32.max) + 1).safe32 == nil)
        #expect(Int128(Int32.min).safe32 == Int32.min)
        #expect((Int128(Int32.min) - 1).safe32 == nil)
    }

    @Test func lerp() {
        #expect(Int32(0).lerp(to: 10, 0) == 0)
        #expect(Int32(0).lerp(to: 10, 1) == 10)
        #expect(Int32(0).lerp(to: 10, 0.25) == 3)  // 2.5 rounds away from zero
        #expect(Int32(10).lerp(to: -10, 0.5) == 0)
        // The full Int32 range doesn't overflow.
        #expect(Int32.min.lerp(to: Int32.max, 1) == Int32.max)
        #expect(abs(Int32.min.lerp(to: Int32.max, 0.5)) <= 1)
    }
}

@Suite struct Ratio128Tests {
    @Test func normalizesSign() {
        let r = Ratio128(num: 3, denom: -4)
        #expect(r.num == -3)
        #expect(r.denom == 4)
        #expect(r.fraction == -0.75)
    }

    @Test func quotientRounds() {
        #expect(Ratio128(num: 7, denom: 2).quotient == 4)
        #expect(Ratio128(num: -7, denom: 2).quotient == -4)
        #expect(Ratio128(num: 5, denom: 3).quotient == 2)
        #expect(Ratio128(num: 1, denom: 0).quotient == nil)
        #expect(Ratio128(num: Int128(Int32.max) * 4, denom: 1).quotient == nil)
    }

    @Test func comparison() {
        #expect(Ratio128(num: 1, denom: 2) == Ratio128(num: 2, denom: 4))
        #expect(Ratio128(num: 1, denom: 3) < Ratio128(num: 1, denom: 2))
        #expect(Ratio128(num: -1, denom: 2) < Ratio128(num: 1, denom: 3))
        #expect(!(Ratio128(num: 1, denom: 2) < Ratio128(num: 1, denom: 2)))
        // Large enough that cross-multiplying overflows Int128.
        let big = Int128(1) << 100
        #expect(Ratio128(num: big, denom: big + 1) < Ratio128(num: big + 1, denom: big + 2))
        #expect(Ratio128(num: big, denom: big * 2) == Ratio128(num: big * 3, denom: big * 6))
    }

    @Test func arithmetic() {
        let half = Ratio128(num: 1, denom: 2)
        #expect(half * 3 == Ratio128(num: 3, denom: 2))
        #expect(3 * half == Ratio128(num: 3, denom: 2))
        #expect(half + 1 == Ratio128(num: 3, denom: 2))
        #expect(1 + half == Ratio128(num: 3, denom: 2))
        #expect(half - 1 == Ratio128(num: -1, denom: 2))
        #expect(1 - half == Ratio128(num: 1, denom: 2))
        #expect(-half == Ratio128(num: -1, denom: 2))
    }

    @Test func arithmeticOverflowKeepsValue() {
        // Numerator near the top of Int128: results are rescaled rather than trapping.
        let r = Ratio128(num: (Int128(1) << 120) + 12345, denom: Int128(1) << 119)  // ≈ 2
        #expect(abs((r * 1000).fraction - 2000) < 1e-6)
        let s = Ratio128(num: Int128(1) << 126, denom: Int128(1) << 125)  // 2
        #expect(abs((s + 3).fraction - 5) < 1e-6)
    }
}

@Suite struct IncrementalPrecisionVectorTests {
    @Test func vector2() {
        let a = SIMD2<Int32>(Int32.max, 2), b = SIMD2<Int32>(Int32.max, -3)
        #expect(a.ipDot(b) == Int64(Int32.max) * Int64(Int32.max) - 6)
        #expect(a.ipAdd([0, 1]) == [Int32.max, 3])
        #expect(SIMD2<Int32>(Int32.min, 0).ipSub([Int32.max, 0]) == SIMD2<Int64>(-Int64(UInt32.max), 0))
        #expect(a.ipDouble == SIMD2<Int64>(Int64(Int32.max), 2))
        #expect(SIMD2<Int32>(3, -4).fpCast == [3, -4])
    }

    @Test func vector2Int64UsesInt128() {
        let a = SIMD2<Int64>(Int64.max, 1), b = SIMD2<Int64>(1, Int64.max)
        let c: Int128 = a.ipCross(b)
        #expect(c == Int128(Int64.max) * Int128(Int64.max) - 1)
        let d: IPVector2_I128 = a.ipSub(b)
        #expect(d.x == Int128(Int64.max) - 1)
        #expect(d.y == 1 - Int128(Int64.max))
    }

    @Test func vector3() {
        let x = SIMD3<Int32>(1, 0, 0), y = SIMD3<Int32>(0, 1, 0)
        #expect(x.ipCross(y) == SIMD3<Int64>(0, 0, 1))
        #expect(SIMD3<Int32>(1, 2, 3).ipDot([4, 5, 6]) == 32)
        #expect(SIMD3<Int32>(1, 2, 3).ipAdd([1, 1, 1]) == [2, 3, 4])
        #expect(SIMD3<Int32>(1, 2, 3).ipSub([1, 1, 1]) == [0, 1, 2])
        let big = SIMD3<Int32>(Int32.max, Int32.max, 0)
        #expect(big.ipCross([Int32.max, -Int32.max, 0]).z == -2 * Int64(Int32.max) * Int64(Int32.max))
    }

    @Test func vector3Int64UsesInt128() {
        let x = SIMD3<Int64>(Int64.max, 0, 0), y = SIMD3<Int64>(0, Int64.max, 0)
        let c: IPVector3_I128 = x.ipCross(y)
        #expect(c.x == 0 && c.y == 0)
        #expect(c.z == Int128(Int64.max) * Int128(Int64.max))
    }

    @Test func vector3FpCast() {
        #expect(SIMD3<Int32>(1, -2, 3).fpCast == SIMD3<Double>(1, -2, 3))
    }
}
