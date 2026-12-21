import Testing
@testable import LCommon

/// Splits a stored mesh's flat polygon list into one index array per face.
private func faces(_ mesh: GeneralStoredMesh) -> [[Int]] {
    var result: [[Int]] = []
    var offset = 0
    for count in mesh.polyCounts {
        result.append(Array(mesh.polygons[offset ..< offset + count]))
        offset += count
    }
    return result
}

@Suite struct PlatonicSolidTests {
    @Test(arguments: [
        (MeshGeneration.PlatonicSolid.tetrahedron, 4, 4, 3),
        (.cube, 8, 6, 4),
        (.octahedron, 6, 8, 3),
        (.dodecahedron, 20, 12, 5),
        (.icosahedron, 12, 20, 3),
    ])
    func shape(solid: MeshGeneration.PlatonicSolid, vertices: Int, faceCount: Int, sides: Int) {
        let e = solid.elements
        #expect(e.vertices.count == vertices)
        #expect(e.faces.count == faceCount)
        #expect(e.faces.allSatisfy { $0.count == sides })
        // Euler: V - E + F = 2, with every edge shared by two faces.
        let edges = Set(e.faces.flatMap { Ref.Edge.makeLoop($0) })
        #expect(vertices - edges.count + faceCount == 2)
        #expect(edges.count * 2 == faceCount * sides)
    }

    @Test(arguments: MeshGeneration.PlatonicSolid.allCases)
    func facesPointOutward(solid: MeshGeneration.PlatonicSolid) throws {
        let mesh = solid.unitRadius
        let normals = try #require(mesh.normals)
        for face in faces(mesh) {
            let pts = face.map { mesh.points[$0] }
            let centroid = pts.average
            // Counterclockwise winding seen from outside...
            let wound = try #require((pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized())
            #expect(wound.dot(centroid) > 0)
            // ...and the stored flat normals agree.
            for i in face {
                #expect((normals[i] - wound).length < 1e-5)
            }
        }
    }

    @Test(arguments: MeshGeneration.PlatonicSolid.allCases)
    func scaling(solid: MeshGeneration.PlatonicSolid) {
        let radius = solid.unitRadius
        #expect(radius.points.allSatisfy { abs($0.length - 1) < 1e-5 })

        let edge = solid.unitEdge
        let f = faces(edge)[0]
        #expect(abs((edge.points[f[0]] - edge.points[f[1]]).length - 1) < 1e-5)
    }
}

@Suite struct MeshGenerationTests {
    @Test func regularPolygon() {
        let mesh = MeshGeneration.makeRegularPolygon(num: 6, radius: 2)
        #expect(mesh.points.count == 6)
        #expect(mesh.polyCounts == [6])
        #expect(mesh.points.allSatisfy { abs($0.length - 2) < 1e-5 && $0.y == 0 })
        #expect((mesh.points[0] - [0, 0, 2]).length < 1e-6)
    }

    @Test func plotSurface() {
        let mesh = MeshGeneration.plotSurface(lo: [0, 0], hi: [2, 4], div: 2) { $0.x + $0.y }
        #expect(mesh.points.count == 9)
        #expect(mesh.quads.count == 16)
        #expect(mesh.points.allSatisfy { $0.z == $0.x + $0.y })
        #expect(mesh.points.last == [2, 4, 6])
    }

    @Test func sinc() {
        let mesh = MeshGeneration.sinc(div: 4, size: 2)
        #expect(mesh.points.count == 25)
        #expect(mesh.points[12] == [0, 0, 1])  // centre, where sinc(0) = 1
        #expect(mesh.points.allSatisfy { $0.z <= 1 })
    }

    @Test func fakeEdges() {
        let points: [SIMD3<Float>] = [[0, 0, 0], [1, 0, 0], [0, 1, 0]]
        let mesh = MeshGeneration.makeFakeEdges([[0, 1], [1, 2], [2, 2]], points: points)
        #expect(mesh.polyCounts == [3, 3])  // the zero-length edge is skipped
    }

    @Test func markerMesh() {
        let mesh = MeshGeneration.makeMarkerMesh(points: [[0, 0, 0], [5, 5, 5]], scale: 1)
        #expect(mesh.polyCounts == [3, 3, 3, 3])  // two-sided triangle per marker
        #expect(mesh.points.contains([5, 5, 5]))
        let tip = mesh.points[1]
        #expect(abs(tip.length - 1) < 1e-5)
    }
}
