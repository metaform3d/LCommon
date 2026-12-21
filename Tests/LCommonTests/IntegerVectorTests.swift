import Testing
@testable import LCommon

// MARK: - IntegerVector conformances

@Suite struct IntegerVectorTests {
    @Test func dimension() {
        #expect(SIMD2<Int32>.dimension == 2)
        #expect(SIMD3<Int>.dimension == 3)
    }

    @Test func neighboring2() {
        let p = SIMD2<Int32>(5, -3)
        #expect(p.neighboring(p))
        #expect(p.neighboring([6, -2]))
        #expect(p.neighboring([4, -3]))
        #expect(!p.neighboring([7, -3]))
        #expect(!p.neighboring([5, -1]))
    }

    @Test func neighboring3() {
        let p = SIMD3<Int32>(0, 0, 0)
        #expect(p.neighboring(p))
        #expect(p.neighboring([1, -1, 1]))
        #expect(!p.neighboring([0, 0, 2]))
        #expect(!p.neighboring([2, 1, 1]))
    }

    @Test func neighbors2() {
        let p = SIMD2<Int32>(10, 20)
        let n = p.neighbors
        #expect(n.count == 8)
        #expect(Set(n).count == 8)
        #expect(!n.contains(p))
        #expect(n.allSatisfy { p.neighboring($0) })
    }

    @Test func neighbors3() {
        let p = SIMD3<Int32>(-1, 2, 7)
        let n = p.neighbors
        #expect(n.count == 26)
        #expect(Set(n).count == 26)
        #expect(!n.contains(p))
        #expect(n.allSatisfy { p.neighboring($0) })
        // Straight up and down along z are included.
        #expect(n.contains([-1, 2, 6]))
        #expect(n.contains([-1, 2, 8]))
    }

    @Test func dbFloat() {
        #expect(SIMD2<Int32>(150, -25).dbFloat == [1.5, -0.25])
        #expect(SIMD3<Int32>(100, 0, -300).dbFloat == [1, 0, -3])
    }
}

// MARK: - Vector tables

@Suite struct VectorTableTests {
    let points: [SIMD3<Int32>] = [[1, 2, 3], [4, 5, 6], [7, 8, 9]]

    @Test func arrayTable() {
        #expect(points.count == 3)
        #expect(Array(points.iPoints) == points)
        #expect(Array([SIMD2<Int32>]().iPoints).isEmpty)
    }

    @Test func collectionTable() {
        let table = IVecCollection(points)
        #expect(table.count == 3)
        #expect(table[1] == [4, 5, 6])
        #expect(Array(table.iPoints) == points)
    }

    @Test func collectionTableFromSlice() {
        let slice = points[1...]  // indices 1 and 2
        let table = IVecCollection(slice)
        #expect(table.count == 2)
        #expect(table[0] == [4, 5, 6])
        #expect(Array(table.iPoints) == [[4, 5, 6], [7, 8, 9]])
    }

    @Test func axisProjection() {
        // Projecting along an axis keeps the other two in cyclic order: x → (y, z), y → (z, x), z → (x, y).
        #expect(Array(IVecAxisProjection(points, axis: .x).iPoints) == [[2, 3], [5, 6], [8, 9]])
        #expect(Array(IVecAxisProjection(points, axis: .y).iPoints) == [[3, 1], [6, 4], [9, 7]])
        #expect(Array(IVecAxisProjection(points, axis: .z).iPoints) == [[1, 2], [4, 5], [7, 8]])
    }

    @Test func polygonProjectionPicksFlattestAxis() {
        // A square lying in the plane y = 5, listed through an index array.
        let vertices: [SIMD3<Int32>] = [[0, 5, 0], [99, 99, 99], [10, 5, 0], [10, 5, 10], [0, 5, 10]]
        let proj = IVecAxisProjection(poly: [0, 2, 3, 4], vertices: vertices)
        #expect(proj.axis == .y)
        #expect(proj.count == 4)
        #expect(Array(proj.iPoints) == [[0, 0], [0, 10], [10, 10], [10, 0]])
    }
}

// MARK: - UniqueVertexMap

@Suite struct UniqueVertexMapTests {
    @Test func insertsAndDeduplicates() {
        var map = UniqueVertexMap<SIMD2<Int32>>()
        #expect(map.insertOrGetIndex(for: [0, 0]) == 0)
        #expect(map.insertOrGetIndex(for: [10, 0]) == 1)
        #expect(map.insertOrGetIndex(for: [0, 0]) == 0)
        #expect(map.count == 2)
        #expect(map[1] == [10, 0])
    }

    @Test func mergesAdjacentPoints() {
        var map = UniqueVertexMap<SIMD3<Int32>>()
        _ = map.insertOrGetIndex(for: [5, 5, 5])
        // Within one unit on every axis: snaps to the existing vertex.
        #expect(map.insertOrGetIndex(for: [6, 4, 5]) == 0)
        // Two units away on one axis: a new vertex.
        #expect(map.insertOrGetIndex(for: [7, 5, 5]) == 1)
        #expect(map.count == 2)
        #expect(map[0] == [5, 5, 5])
    }

    @Test func findExistingPoint() {
        var map = UniqueVertexMap<SIMD2<Int32>>()
        _ = map.insertOrGetIndex(for: [3, 3])
        #expect(map.findExistingPoint([3, 3]) == 0)
        #expect(map.findExistingPoint([4, 2]) == 0)
        #expect(map.findExistingPoint([5, 3]) == nil)
        #expect(map.count == 1)  // lookups don't insert
    }
}

// MARK: - IntConversion

@Suite struct IntConversionTests {
    @Test func scaleIsPowerOfTwoFittingPrecision() {
        // Largest power of two with maxMagnitude * scale <= 2^bits.
        #expect(IntConversion(maxMagnitude: 1, precision: .medium).scale == 262_144)  // 2^18
        #expect(IntConversion(maxMagnitude: 3, precision: .medium).scale == 65_536)   // 2^16
        #expect(IntConversion(maxMagnitude: 1, precision: .fine).scale == 1_048_576)  // 2^20
        #expect(IntConversion(maxMagnitude: 1, precision: .coarse).scale == 65_536)   // 2^16
        #expect(IntConversion(maxMagnitude: 1000, precision: .medium).scale == 256)
    }

    @Test func zeroMagnitudeUsesUnitScale() {
        #expect(IntConversion(maxMagnitude: 0, precision: .fine).scale == 1)
        #expect(IntConversion(for: [SIMD2<Float>](), precision: .fine).scale == 1)
    }

    @Test func fromPointsAndBounds() {
        let p2: [SIMD2<Float>] = [[0.5, -3], [1, 2]]
        #expect(IntConversion(for: p2, precision: .medium).scale == 65_536)
        let p3: [SIMD3<Float>] = [[0, 0, 0.25], [0, -1, 0]]
        #expect(IntConversion(for: p3, precision: .medium).scale == 262_144)
        let box = Box<SIMD3<Float>>(p0: [-3, 0, 0], p1: [1, 2, 1])
        #expect(IntConversion(bounds: box, precision: .medium).scale == 65_536)
    }

    @Test func roundTrip() {
        let conv = IntConversion(maxMagnitude: 10, precision: .medium)
        let quantum = 1 / conv.scale
        for f: Float in [0, 1, -1, 3.14159, -9.999, 0.123456] {
            #expect(abs(conv.float(conv.int(f)) - f) <= quantum / 2)
        }
        let v2: SIMD2<Float> = [1.25, -7.5]
        #expect(conv.float2(conv.int2(v2)) == v2)  // exactly representable
        let v3: SIMD3<Float> = [0.5, -0.25, 8]
        #expect(conv.float3(conv.int3(v3)) == v3)
        #expect(conv.int(1) == Int32(conv.scale))
    }
}

// MARK: - Reversible vertex maps

@Suite struct ReversibleVertexMapTests {
    @Test func map3RoundTripsAndMerges() {
        let pts: [SIMD3<Float>] = [[0, 0, 0], [1, 2, 3], [1, 2, 3], [-4, 0.5, 2]]
        let map = ReversibleVertexMap3(pts)
        #expect(map.count == 3)
        #expect(map.points == [[0, 0, 0], [1, 2, 3], [-4, 0.5, 2]])
        #expect(map.lookup([1, 2, 3]) == 1)
        #expect(map.float3(2) == [-4, 0.5, 2])
    }

    @Test func map3MergesWithinOneQuantum() {
        let base: SIMD3<Float> = [1, 1, 1]
        var map = ReversibleVertexMap3([base])
        let quantum = 1 / map.scale.scale
        map.insert(float3: base + SIMD3(repeating: quantum))
        #expect(map.count == 1)
        map.insert(float3: base + [3 * quantum, 0, 0])
        #expect(map.count == 2)
    }

    @Test func map2() {
        let conv = IntConversion(maxMagnitude: 10, precision: .medium)
        var map = ReversibleVertexMap2(scale: conv)
        map.insert(float2: [1.5, -2])
        map.insert(float2: [1.5, -2])
        map.insert(float2: [3, 4])
        #expect(map.count == 2)
        #expect(map.lookup([3, 4]) == 1)
        #expect(map.float2(0) == [1.5, -2])
        #expect(map.insertOrGetIndex(for: conv.int2([3, 4])) == 1)
    }
}
