import Testing
@testable import LCommon

@Suite struct TriMeshTests {
    @Test func fromQuadMeshWithSharedPoints() throws {
        let quads = QuadMesh.unitCube
        let tris = TriMesh(quad: quads)
        #expect(tris.points == quads.points)
        #expect(tris.triangles.count == quads.quads.count / 4 * 6)
        #expect(tris.triangles.allSatisfy { quads.points.indices.contains($0) })
        // Each quad splits along its first diagonal into two triangles.
        let q = Array(quads.quads.prefix(4))
        #expect(Array(tris.triangles.prefix(6)) == [q[0], q[1], q[2], q[0], q[2], q[3]])
        for t in tris.triangleRef {
            #expect(t.geometricNormal != nil)
        }
    }
}
