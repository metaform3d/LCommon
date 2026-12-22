public enum MeshGeneration: Sendable {

    // make triangles of length `scale` pointing at the locations
    public static func makeMarkerMesh(points: [SIMD3<Float>], scale: Float) -> GeneralStoredMesh {
        let mesh = MutableMeshF()
        let random = Random()

        for pos in points {
            let pos1 = pos + random.direction() * scale
            let pos2 = pos1 + random.direction() * 0.3 * scale
            let p0 = mesh.addPoint(pos)
            let p1 = mesh.addPoint(pos1)
            let p2 = mesh.addPoint(pos2)
            mesh.addPolygon([p0, p1, p2])
            mesh.addPolygon([p0, p2, p1])
        }
        return mesh.asMesh
    }

    // make a faceted circle around the origin
    public static func makeRegularPolygon(num: Int, radius: Float = 1.0) -> GeneralStoredMesh {
        let mesh = MutableMeshF()

        for i in 0 ..< num {
            let theta = 2 * Float.pi * Float(i) / Float(num)
            let pos = SIMD3<Float>(maths.sin(theta), 0, maths.cos(theta)) * radius
            _ = mesh.addPoint(pos)
        }
        mesh.addPolygon(Array(0 ..< num))
        return mesh.asMesh
    }

    // make a set of visible edges
    public static func makeFakeEdges(_ edges: [Ref.Edge], points: [SIMD3<Float>]) -> GeneralStoredMesh {
        let mesh = MutableMeshF()
        let rng = Random()
        for edge in edges {
            let a = points[edge.a]
            let b = points[edge.b]
            let ab = a - b
            guard ab.lengthSquared > 0 else { continue }
            func some() -> Unit3 {
                while true {
                    if let n = Unit3((a - b).cross(rng.direction())) {
                        return n
                    }
                }
            }
            let p = some()
            let mid = (a + b) / 2
            let size = (a - b).length
            let c = mid + p.v * size / 50
            let A = mesh.addPoint(a)
            let B = mesh.addPoint(b)
            let C = mesh.addPoint(c)
            mesh.addPolygon([A, B, C])
        }
        return mesh.asMesh
    }

    public enum PlatonicSolid: CaseIterable, Sendable {
        case tetrahedron
        case cube
        case octahedron
        case dodecahedron
        case icosahedron

        public var unitEdge: GeneralStoredMesh {
            let p = elements
            return Self.solid(vertices: p.vertices, faces: p.faces, unitEdge: true)
        }

        public var unitRadius: GeneralStoredMesh {
            let p = elements
            return Self.solid(vertices: p.vertices, faces: p.faces, unitEdge: false)
        }

        public static let phi = Float((1.0 + 5.0.squareRoot()) / 2.0)

        public var elements: (vertices: [SIMD3<Float>], faces: [[Int]]) {
            switch self {
            case .tetrahedron:
                return ([
                    [ 1,  1,  1],
                    [-1, -1,  1],
                    [-1,  1, -1],
                    [ 1, -1, -1],
                ], [
                    [0, 1, 2], [0, 1, 3], [0, 2, 3], [1, 2, 3]
                ])
            case .cube:
                return ([
                    [-1, -1, -1],
                    [ 1, -1, -1],
                    [ 1,  1, -1],
                    [-1,  1, -1],
                    [-1, -1,  1],
                    [ 1, -1,  1],
                    [ 1,  1,  1],
                    [-1,  1,  1],
                ], [
                    [0, 1, 2, 3],
                    [4, 5, 6, 7],
                    [0, 1, 5, 4],
                    [2, 3, 7, 6],
                    [1, 2, 6, 5],
                    [0, 3, 7, 4],
                ])
            case .octahedron:
                return ([
                    [ 1,  0,  0],
                    [-1,  0,  0],
                    [ 0,  1,  0],
                    [ 0, -1,  0],
                    [ 0,  0,  1],
                    [ 0,  0, -1],
                ], [
                    [0, 2, 4], [2, 1, 4], [1, 3, 4], [3, 0, 4],
                    [2, 0, 5], [1, 2, 5], [3, 1, 5], [0, 3, 5],
                ])
            case .dodecahedron:
                let p = Self.phi
                let h = 1 / Self.phi
                return ([
                    [ 1,  1,  1], [ 1,  1, -1], [ 1, -1,  1], [ 1, -1, -1],
                    [-1,  1,  1], [-1,  1, -1], [-1, -1,  1], [-1, -1, -1],
                    [ 0,  h,  p], [ 0,  h, -p], [ 0, -h,  p], [ 0, -h, -p],
                    [ h,  p,  0], [ h, -p,  0], [-h,  p,  0], [-h, -p,  0],
                    [ p,  0,  h], [ p,  0, -h], [-p,  0,  h], [-p,  0, -h],
                ], [
                    [0, 8, 10, 2, 16],
                    [0, 16, 17, 1, 12],
                    [0, 12, 14, 4, 8],
                    [1, 17, 3, 11, 9],
                    [1, 9, 5, 14, 12],
                    [2, 10, 6, 15, 13],
                    [2, 13, 3, 17, 16],
                    [3, 13, 15, 7, 11],
                    [4, 14, 5, 19, 18],
                    [4, 18, 6, 10, 8],
                    [5, 9, 11, 7, 19],
                    [6, 18, 19, 7, 15],
                ])
            case .icosahedron:
                let p = Self.phi
                return ([
                    [-1,  p,  0], [ 1,  p,  0], [-1, -p,  0], [ 1, -p,  0],
                    [ 0, -1,  p], [ 0,  1,  p], [ 0, -1, -p], [ 0,  1, -p],
                    [ p,  0, -1], [ p,  0,  1], [-p,  0, -1], [-p,  0,  1],
                ], [
                    [0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
                    [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
                    [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
                    [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
                ])
            }
        }

        public static func solid(vertices: [SIMD3<Float>], faces: [[Int]], unitEdge: Bool) -> GeneralStoredMesh {
            let ref = unitEdge ? vertices[faces[0][0]] - vertices[faces[0][1]] : vertices[0]
            let scale = 1 / ref.length
            let points: [SIMD3<Float>] = vertices.map { $0 * scale }
            let mesh = MutableMesh(pointPositions: points)
            for face in faces {
                let id = mesh.addPolygon(face)
                // The solids are centered at the origin, so the face centroid points outward.
                // Faces are wound counterclockwise seen from outside, so their geometric
                // normal points away from the centre; re-wind faces that point inward.
                let centroid = face.reduce(SIMD3<Float>.zero) { $0 + points[$1] }
                if let normal = mesh.geometricNormal(id), normal.v.dot(centroid) < 0 {
                    mesh.editPolygon(id, to: Array(face.reversed()))
                }
                mesh.setPolygonFlat(id)
            }
            return mesh.asMesh
        }
    }

    // 3D plot of 2D function
    public static func plotSurface(
        lo: SIMD2<Float>,
        hi: SIMD2<Float>,
        div: Int,
        valueFn: (SIMD2<Float>) -> Float
    ) -> QuadMesh {
        var points: [SIMD3<Float>] = []
        for ix in 0 ... div {
            let x = lo.x + (hi.x - lo.x) * Float(ix) / Float(div)
            for iy in 0 ... div {
                let y = lo.y + (hi.y - lo.y) * Float(iy) / Float(div)
                let z = valueFn([x, y])
                points.append([x, y, z])
            }
        }

        var quads: [Int] = []
        for row in 0 ..< div {
            let b0 = (div + 1) * row
            let b1 = (div + 1) * (row + 1)
            for elt in 0 ..< div {
                quads.append(b0 + elt)
                quads.append(b0 + elt + 1)
                quads.append(b1 + elt + 1)
                quads.append(b1 + elt)
            }
        }
        return .init(points: points, quads: quads)
    }

    // plot a classic sinc fucntion
    public static func sinc(div: Int, size: Float = 4) -> QuadMesh {
        plotSurface(
            lo: [-size, -size],
            hi: [size, size],
            div: div
        ) { pnt in
            let r = pnt.length * 2.2
            guard r != 0 else { return 1 }
            return maths.sin(r) / r
        }
    }
}
