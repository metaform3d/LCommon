import Testing
@testable import LCommon

private typealias MeshF = MutableMesh<SIMD3<Float>>

/// Two triangles sharing the diagonal of a unit square in the z = 0 plane.
private func twoTriangles() -> MeshF {
    let mesh = MeshF(pointPositions: [[0, 0, 0], [1, 0, 0], [1, 1, 0], [0, 1, 0]])
    mesh.addPolygon([0, 1, 2])
    mesh.addPolygon([0, 2, 3])
    return mesh
}

private func approx(_ a: SIMD3<Float>?, _ b: SIMD3<Float>?, _ tol: Float = 1e-5) -> Bool {
    guard let a, let b else { return false }
    return (a - b).length <= tol
}

private func approx(_ a: SIMD2<Float>?, _ b: SIMD2<Float>?, _ tol: Float = 1e-5) -> Bool {
    guard let a, let b else { return false }
    return (a - b).length <= tol
}

// MARK: - Building and adjacency

@Suite struct MutableMeshAdjacencyTests {
    @Test func buildAndQuery() {
        let mesh = twoTriangles()
        #expect(Set(mesh.pointIndices) == [0, 1, 2, 3])
        #expect(mesh.pointPos(2) == [1, 1, 0])
        #expect(mesh.polygon(1) == [0, 2, 3])
        #expect(mesh.polygonsAtVertex(point: 0) == [0, 1])
        #expect(mesh.polygonsAtVertex(point: 1) == [0])
        #expect(mesh.polygonsAtEdge([0, 2]) == [0, 1])
        #expect(mesh.polygonsAtEdge([2, 0]) == [0, 1])  // edges are undirected
        #expect(mesh.polygonsAtEdge([1, 3]).isEmpty)
        #expect(mesh.enumeratedEdges().map(\.0).count == 5)
        #expect(mesh.enumeratedPolygons().map(\.0) == [0, 1])
    }

    @Test func addPointDoesNotJoinMesh() {
        let mesh = twoTriangles()
        let p = mesh.addPoint([5, 5, 5])
        #expect(p == 4)
        #expect(mesh.pointPos(p) == [5, 5, 5])
        // pointIndices lists points used by polygons.
        #expect(!Set(mesh.pointIndices).contains(p))
    }

    @Test func movePoint() {
        let mesh = twoTriangles()
        mesh.movePoint(2, to: [2, 2, 0])
        #expect(mesh.pointPos(2) == [2, 2, 0])
    }

    @Test func editPolygonUpdatesAdjacency() {
        let mesh = twoTriangles()
        mesh.store(.texture, [0.5, 0.5], for: 3, polygon: 1)
        let p = mesh.addPoint([0, 2, 0])
        mesh.editPolygon(1, to: [0, 2, p])
        #expect(mesh.polygon(1) == [0, 2, p])
        #expect(mesh.polygonsAtVertex(point: 3).isEmpty)
        #expect(mesh.polygonsAtVertex(point: p) == [1])
        #expect(mesh.polygonsAtEdge([2, 3]).isEmpty)
        #expect(mesh.polygonsAtEdge([2, p]) == [1])
    }

    @Test func deletePolygon() {
        let mesh = twoTriangles()
        mesh.delete(polygon: 0)
        #expect(mesh.enumeratedPolygons().map(\.0) == [1])
        #expect(mesh.polygonsAtVertex(point: 1).isEmpty)
        #expect(mesh.polygonsAtEdge([0, 2]) == [1])
        mesh.delete(polygon: 0)  // deleting twice is harmless
        #expect(mesh.enumeratedPolygons().map(\.0) == [1])
    }

    @Test func edgesAtVertex() {
        let cube = MeshF.unitCube
        #expect(cube.edgesAtVertex(point: 7) == [[7, 3], [7, 5], [7, 6]])
        #expect(twoTriangles().edgesAtVertex(point: 1) == [[1, 0], [1, 2]])
        #expect(twoTriangles().edgesAtVertex(point: 9).isEmpty)
    }

    @Test func vertexFan() throws {
        let cube = MeshF.unitCube
        let fan = try #require(cube.vertexFan(point: 7))
        #expect(fan.isLoop)
        #expect(Set(fan.polygonSequence) == cube.polygonsAtVertex(point: 7))
        #expect(fan.polygonSequence.count == 3)

        // On an open mesh, the fan around a shared vertex is a chain.
        let open = try #require(twoTriangles().vertexFan(point: 0))
        #expect(!open.isLoop)
        #expect(Set(open.polygonSequence) == [0, 1])
    }
}

// MARK: - Cube, topology and normals

@Suite struct MutableMeshCubeTests {
    @Test func unitCubeShape() {
        let cube = MeshF.unitCube
        #expect(Set(cube.pointIndices).count == 8)
        #expect(cube.enumeratedPolygons().map(\.0).count == 6)
        let edges = Array(cube.enumeratedEdges())
        #expect(edges.count == 12)
        #expect(edges.allSatisfy { $0.1.count == 2 })
        for p in 0 ..< 8 {
            #expect(cube.polygonsAtVertex(point: p).count == 3)
            #expect(cube.pointPos(p).absoluteValue == [0.5, 0.5, 0.5])
        }
        #expect(cube.topology == .manifold)
        #expect(cube.orientable)
    }

    @Test func unitCubeAttributes() throws {
        let cube = MeshF.unitCube
        for (id, poly) in cube.enumeratedPolygons() {
            let g = try #require(cube.geometricNormal(id)).v
            // Axis-aligned unit normal, perpendicular to the face.
            #expect(g.absoluteValue.maxReduce == 1 && g.absoluteValue.sum() == 1)
            let uvs = poly.compactMap { cube.lookup(.texture, for: $0, polygon: id) }
            #expect(uvs == [[0, 0], [0, 1], [1, 1], [1, 0]])
            for p in poly {
                #expect(approx(cube.lookup(.normal, for: p, polygon: id), g))
            }
        }
        // Opposite faces have opposite normals.
        #expect(approx(cube.geometricNormal(0)!.v, -cube.geometricNormal(1)!.v))
        // Counterclockwise faces point outward, away from the centre.
        for (id, poly) in cube.enumeratedPolygons() {
            let centroid = poly.map(cube.pointPos).average
            #expect(cube.geometricNormal(id)!.v.dot(centroid) > 0)
        }
        #expect(approx(twoTriangles().geometricNormal(0)?.v, [0, 0, 1]))
    }

    @Test func openAndNonOrientable() {
        let mesh = twoTriangles()
        #expect(mesh.topology == .open)
        #expect(mesh.orientable)
        mesh.editPolygon(1, to: [0, 3, 2])  // flip the second triangle
        #expect(!mesh.orientable)
    }

    @Test func geometricNormalOfDegeneratePolygon() {
        let mesh = MeshF(pointPositions: [[0, 0, 0], [1, 0, 0], [2, 0, 0]])
        mesh.addPolygon([0, 1, 2])
        #expect(mesh.geometricNormal(0) == nil)
    }

    @Test func computeNormalsKeepsCreasesSharp() {
        let cube = MeshF.unitCube
        cube.computeNormals(angle: 0.5, replace: true)  // 90° edges exceed the 60° limit
        for (id, poly) in cube.enumeratedPolygons() {
            for p in poly {
                #expect(approx(cube.lookup(.normal, for: p, polygon: id), cube.geometricNormal(id)?.v))
            }
        }
    }

    @Test func computeNormalsSmoothsAcrossShallowAngles() {
        let cube = MeshF.unitCube
        cube.computeNormals(angle: -0.5, replace: true)  // allow up to 120°: everything is smooth
        for (id, poly) in cube.enumeratedPolygons() {
            for p in poly {
                // Each corner gets the average of its three faces: the diagonal direction.
                #expect(approx(cube.lookup(.normal, for: p, polygon: id), cube.pointPos(p).normalized()))
            }
        }
    }

    @Test func computeNormalsOnOpenMesh() {
        // Two triangles folded 90° along their shared edge 0-2.
        let mesh = MeshF(pointPositions: [[0, 0, 0], [1, 0, 0], [1, 1, 0], [0, 1, 1]])
        mesh.addPolygon([0, 1, 2])
        mesh.addPolygon([0, 2, 3])
        mesh.computeNormals(angle: -1, replace: true)
        let shared = mesh.lookup(.normal, for: 0, polygon: 0)
        #expect(approx(shared, mesh.lookup(.normal, for: 0, polygon: 1)))
        let expected = (mesh.geometricNormal(0)!.v + mesh.geometricNormal(1)!.v).normalized()
        #expect(approx(shared, expected))
        // Corners only in one polygon get that polygon's normal.
        #expect(approx(mesh.lookup(.normal, for: 1, polygon: 0), mesh.geometricNormal(0)?.v))
        #expect(approx(mesh.lookup(.normal, for: 3, polygon: 1), mesh.geometricNormal(1)?.v))
    }

    @Test func computeNormalsWithoutReplaceKeepsExisting() {
        let cube = MeshF.unitCube  // already has flat normals on every corner
        cube.computeNormals(angle: -0.5, replace: false)
        for (id, poly) in cube.enumeratedPolygons() {
            for p in poly {
                #expect(approx(cube.lookup(.normal, for: p, polygon: id), cube.geometricNormal(id)?.v))
            }
        }
    }
}

// MARK: - Attributes

@Suite struct MutableMeshAttributeTests {
    @Test func continuousAndPerCornerValues() {
        let mesh = twoTriangles()
        // First value stored for a point becomes its shared value.
        mesh.store(.texture, [0, 0], for: 0, polygon: 0)
        #expect(mesh.lookup(.texture, for: 0, polygon: 1) == SIMD2<Float>(0, 0))
        // A different value in another polygon is kept for that corner only.
        mesh.store(.texture, [1, 1], for: 0, polygon: 1)
        #expect(mesh.lookup(.texture, for: 0, polygon: 0) == SIMD2<Float>(0, 0))
        #expect(mesh.lookup(.texture, for: 0, polygon: 1) == SIMD2<Float>(1, 1))
        #expect(mesh.lookup(.texture, for: 1, polygon: 0) == nil)
    }

    @Test func setPolygonAttributeAndWrap() {
        let mesh = twoTriangles()
        mesh.setPolygonAttribute(0, .normal, values: [SIMD3<Float>](repeating: [0, 0, 1], count: 3))
        let wrap = mesh.polygonWrap(0, .normal)
        #expect(Set(wrap.keys) == [0, 1, 2])
        #expect(wrap.values.allSatisfy { $0 == [0, 0, 1] })

        mesh.applyPolygonWrap(1, .normal, wrap: [0: [0, 1, 0], 3: [0, 1, 0]])
        #expect(mesh.lookup(.normal, for: 3, polygon: 1) == SIMD3<Float>(0, 1, 0))
        #expect(mesh.lookup(.normal, for: 0, polygon: 1) == SIMD3<Float>(0, 1, 0))
        #expect(mesh.lookup(.normal, for: 0, polygon: 0) == SIMD3<Float>(0, 0, 1))
    }

    @Test func deletingPolygonDropsItsCornerValues() {
        let mesh = twoTriangles()
        mesh.store(.texture, [0, 0], for: 0, polygon: 0)
        mesh.store(.texture, [1, 1], for: 0, polygon: 1)
        mesh.delete(polygon: 1)
        let id = mesh.addPolygon([0, 2, 3])
        // The new polygon sees the shared value, not the deleted corner's.
        #expect(mesh.lookup(.texture, for: 0, polygon: id) == SIMD2<Float>(0, 0))
    }

    @Test func multiStoreOnlyClearsTheGivenPoint() {
        let mesh = twoTriangles()
        mesh.setPolygonAttribute(1, .texture, values: [[0, 0], [1, 1], [0, 1]] as [SIMD2<Float>])
        mesh.store(.texture, [9, 9], for: 2, polygon: 0)   // shared value for 2 is [1, 1]
        mesh.store(.texture, [5, 5], for: 0, polygon: 0)   // shared value for 0 is [0, 0]
        // Setting point 2 back to its shared value in polygon 0 shouldn't touch point 0's override there.
        mesh.multiStore(.texture, [1, 1], for: 2, polySet: [0])
        #expect(mesh.lookup(.texture, for: 2, polygon: 0) == SIMD2<Float>(1, 1))
        #expect(mesh.lookup(.texture, for: 0, polygon: 0) == SIMD2<Float>(5, 5))
    }

    @Test func multiStoreMajorityBecomesShared() {
        // Point 0 sits in polygons 0 and 1; give polygon 1 an override, then set both.
        let mesh = twoTriangles()
        mesh.store(.texture, [0, 0], for: 0, polygon: 0)
        mesh.store(.texture, [1, 1], for: 0, polygon: 1)
        mesh.multiStore(.texture, [2, 2], for: 0, polySet: [0, 1])
        #expect(mesh.lookup(.texture, for: 0, polygon: 0) == SIMD2<Float>(2, 2))
        #expect(mesh.lookup(.texture, for: 0, polygon: 1) == SIMD2<Float>(2, 2))
    }

    @Test func projectUVs() {
        let mesh = twoTriangles()
        mesh.projectUVs(on: [0, 1]) { SIMD2($0.x, $0.y) * 2 }
        #expect(mesh.lookup(.texture, for: 2, polygon: 0) == SIMD2<Float>(2, 2))
        #expect(mesh.lookup(.texture, for: 3, polygon: 1) == SIMD2<Float>(0, 2))
    }
}

// MARK: - Editing operations

@Suite struct MutableMeshEditTests {
    @Test func splitEdge() throws {
        let cube = MeshF.unitCube
        let shared = cube.polygonsAtEdge([0, 2])
        let normalsBefore = Dictionary(uniqueKeysWithValues: shared.map { ($0, cube.geometricNormal($0)!.v) })

        let mid = cube.splitEdge(a: 0, b: 2, t: 0.5)
        #expect(approx(cube.pointPos(mid), (cube.pointPos(0) + cube.pointPos(2)) / 2))
        #expect(cube.polygonsAtVertex(point: mid) == shared)
        #expect(cube.polygonsAtEdge([0, 2]).isEmpty)
        for id in shared {
            let poly = cube.polygon(id)
            #expect(poly.count == 5)
            let i = try #require(poly.firstIndex(of: mid))
            #expect(Set([poly.loopPrevElt(i), poly.loopNextElt(i)]) == [0, 2])
            #expect(approx(cube.lookup(.normal, for: mid, polygon: id), normalsBefore[id]))
            #expect(cube.lookup(.texture, for: mid, polygon: id) != nil)
        }
        #expect(cube.topology == .manifold)
        #expect(cube.orientable)
    }

    @Test func recomposeCarriesAttributes() {
        let mesh = MeshF(pointPositions: [[0, 0, 0], [1, 0, 0], [1, 1, 0], [0, 1, 0]])
        let quad = mesh.addPolygon([0, 1, 2, 3])
        mesh.setSquareUVs(quad)
        mesh.recompose(polygon: quad, division: [[0, 1, 2], [0, 2, 3]])
        let polys = Array(mesh.enumeratedPolygons())
        #expect(polys.map(\.1) == [[0, 1, 2], [0, 2, 3]])
        for (id, poly) in polys {
            for p in poly {
                #expect(mesh.lookup(.texture, for: p, polygon: id) != nil)
            }
        }
        #expect(mesh.lookup(.texture, for: 3, polygon: polys[1].0) == SIMD2<Float>(1, 0))
    }

    @Test func copyingPreservesGeometryAndAttributes() throws {
        let cube = MeshF.unitCube
        let copy = MeshF(copying: cube)
        #expect(Set(copy.pointIndices).count == 8)
        #expect(copy.enumeratedPolygons().map(\.0).count == 6)
        #expect(copy.topology == .manifold)
        #expect(copy.orientable)
        for (id, poly) in copy.enumeratedPolygons() {
            let g = try #require(copy.geometricNormal(id)).v
            for p in poly {
                #expect(approx(copy.lookup(.normal, for: p, polygon: id), g))
                #expect(copy.lookup(.texture, for: p, polygon: id) != nil)
            }
        }
        // The copy is independent of its source.
        copy.movePoint(0, to: [7, 7, 7])
        #expect(cube.pointPos(0) == [0.5, 0.5, 0.5])
    }

    @Test func asMeshSplitsCornersWithDifferentAttributes() throws {
        let stored = MeshF.unitCube.asMesh
        // Every cube corner has a different normal on each of its 3 faces.
        #expect(stored.points.count == 24)
        #expect(stored.polyCounts == [4, 4, 4, 4, 4, 4])
        #expect(stored.polygons.count == 24)
        #expect(Set(stored.polygons).count == 24)
        #expect(try #require(stored.normals).count == 24)
        #expect(try #require(stored.textureUVs).count == 24)
        // The topology view still refers to just the 8 shared corners.
        #expect(Set(try #require(stored.topologyPolygons)).count == 8)
    }

    @Test func asMeshSharesCornersWithMatchingAttributes() {
        let mesh = twoTriangles()
        mesh.projectUVs(on: [0, 1]) { SIMD2($0.x, $0.y) }
        for id in [0, 1] { mesh.setPolygonFlat(id) }
        let stored = mesh.asMesh
        #expect(stored.points.count == 4)
        #expect(stored.polygons.count == 6)
    }
}

// MARK: - Wrappers

@Suite struct MutableMeshWrapperTests {
    @Test func convertToIntegerCoordinates() {
        let cube = MeshF.unitCube
        let ints = MutableMeshConvert<MeshF, SIMD3<Int32>>(base: cube, precision: .medium)
        let scale = IntConversion(maxMagnitude: 0.5, precision: .medium)
        #expect(ints.pointPos(0) == scale.int3(cube.pointPos(0)))
        #expect(ints.polygon(2) == cube.polygon(2))
        #expect(ints.polygonsAtVertex(point: 0) == cube.polygonsAtVertex(point: 0))

        // Edits through the wrapper land in the base mesh, in float coordinates.
        ints.movePoint(0, to: scale.int3([1, 1, 1]))
        #expect(approx(cube.pointPos(0), [1, 1, 1]))
        let p = ints.addPoint(scale.int3([0.25, 0, 0]))
        #expect(approx(cube.pointPos(p), [0.25, 0, 0]))
    }

    @Test func overlayLeavesBaseUntouched() {
        let cube = MeshF.unitCube
        let overlay = EditOverlayMesh(base: cube)
        overlay.movePoint(0, to: [9, 9, 9])
        let mid = overlay.splitEdge(a: 1, b: 3, t: 0.5)
        overlay.delete(polygon: 5)

        #expect(overlay.pointPos(0) == [9, 9, 9])
        #expect(overlay.polygonsAtVertex(point: mid).count == 2)
        #expect(overlay.enumeratedPolygons().map(\.0).count == 5)

        #expect(cube.pointPos(0) == [0.5, 0.5, 0.5])
        #expect(cube.enumeratedPolygons().map(\.0).count == 6)
        #expect(cube.polygon(0).count == 4)
        #expect(cube.polygonsAtEdge([1, 3]).count == 2)
    }

    @Test func catmullClarkBoundary() {
        // A flat 2×1 strip of two quads: every vertex is on the boundary.
        let mesh = MeshF(pointPositions: [[0, 0, 0], [1, 0, 0], [2, 0, 0], [0, 1, 0], [1, 1, 0], [2, 1, 0]])
        mesh.addPolygon([0, 1, 4, 3])
        mesh.addPolygon([1, 2, 5, 4])
        let overlay = EditOverlayMesh(base: mesh)
        overlay.ccSubdivide()
        #expect(overlay.enumeratedPolygons().map(\.0).count == 8)
        // Boundary vertex 1 has boundary neighbors 0 and 2: ¾·(1,0) + ⅛·(0,0) + ⅛·(2,0) = (1, 0).
        #expect(approx(overlay.pointPos(1), [1, 0, 0]))
        // Corner 0 (neighbors 1 and 3): ¾·(0,0) + ⅛·(1,0) + ⅛·(0,1).
        #expect(approx(overlay.pointPos(0), [0.125, 0.125, 0]))
        // Everything stays in the plane.
        #expect(overlay.pointIndices.allSatisfy { overlay.pointPos($0).z == 0 })
        #expect(overlay.topology == .open)
    }

    @Test func catmullClarkSubdivision() {
        let overlay = EditOverlayMesh(base: MeshF.unitCube)
        overlay.ccSubdivide()
        let polys = Array(overlay.enumeratedPolygons())
        #expect(polys.count == 24)
        #expect(polys.allSatisfy { $0.1.count == 4 })
        #expect(overlay.pointIndices.count == 26)  // 8 corners + 12 edges + 6 faces
        #expect(overlay.topology == .manifold)
        #expect(overlay.orientable)
        // Standard Catmull-Clark values for a unit cube:
        // corners (½, ½, ½) → (5/18, 5/18, 5/18), edge points → (⅜, ⅜, 0), face points stay at (½, 0, 0).
        #expect(approx(overlay.pointPos(0), SIMD3<Float>(repeating: 5.0 / 18.0)))
        let positions = overlay.pointIndices.map(overlay.pointPos)
        #expect(positions.filter { approx($0.absoluteValue, [0.375, 0.375, 0]) || approx($0.absoluteValue, [0.375, 0, 0.375]) || approx($0.absoluteValue, [0, 0.375, 0.375]) }.count == 12)
        // Face points stay at face centres.
        for id in 0 ..< 6 {
            let n = MeshF.unitCube.geometricNormal(id)!.v
            #expect(overlay.pointIndices.contains { approx(overlay.pointPos($0), n * 0.5) || approx(overlay.pointPos($0), -n * 0.5) })
        }
    }
}
