
public protocol IBoxVector: IntegerVector {
    associatedtype IScalar: SignedInteger & FixedWidthInteger
    static func infinite(_ val: Int) -> Self
    subscript(index: Int) -> IScalar { get set }
}

public struct IBox<Vector: IBoxVector> {
    public let lo: Vector
    public let hi: Vector

    public init(lo: Vector, hi: Vector) {
        self.lo = lo
        self.hi = hi
    }

    public static var empty: IBox {
        .init(lo: Vector.infinite(1), hi: Vector.infinite(-1))
    }

    public static var dimensions: Range<Int> { (0 ..< Vector.dimension) }

    public static func lower(_ base: Vector, by pos: Vector) -> Vector {
        var result = base
        for i in IBox.dimensions {
            if pos[i] < result[i] { result[i] = pos[i] }
        }
        return result
    }

    public static func raise(_ base: Vector, by pos: Vector) -> Vector {
        var result = base
        for i in IBox.dimensions {
            if pos[i] > result[i] { result[i] = pos[i] }
        }
        return result
    }

    public func adding(_ pos: Vector) -> IBox {
        .init(
            lo: IBox.lower(lo, by: pos),
            hi: IBox.raise(hi, by: pos)
        )
    }

    public func union(_ other: IBox) -> IBox {
        .init(
            lo: IBox.lower(lo, by: other.lo),
            hi: IBox.raise(hi, by: other.hi)
        )
    }

    public func contains(_ pos: Vector) -> Bool {
        for i in IBox.dimensions {
            if pos[i] < lo[i] || pos[i] > hi[i] {
                return false
            }
        }
        return true
    }

    public func intersects(_ other: IBox) -> Bool {
        for i in IBox.dimensions {
            if lo[i] > other.hi[i] || hi[i] < other.lo[i] {
                return false
            }
        }
        return true
    }

    public var extent: Vector {
        var result = hi
        for i in IBox.dimensions {
            result[i] = hi[i] - lo[i]
        }
        return result
    }

    public var center2: Vector {
        var result = hi
        for i in IBox.dimensions {
            result[i] = hi[i] + lo[i]
        }
        return result
    }

    public var padded: Self {
        var padLo = lo
        var padHi = hi
        for i in IBox.dimensions {
            padLo[i] -= 1
            padHi[i] += 1
        }
        return .init(lo: padLo, hi: padHi)
    }

    public var minDimension: Int {
        var min = -1
        var size = Vector.infinite(1)[0]
        for i in IBox.dimensions {
            let d = hi[i] - lo[i]
            if d < size {
                size = d
                min = i
            }
        }
        return min
    }

    public var maxDimension: Int {
        var max = -1
        var size = Vector.infinite(-1)[0]
        for i in IBox.dimensions {
            let d = hi[i] - lo[i]
            if d > size {
                size = d
                max = i
            }
        }
        return max
    }
}

extension IBox {

    public init(bounding list: [Vector]) {
        guard !list.isEmpty else { self = .empty; return }
        var min = list[0]
        var max = list[0]
        for i in 1 ..< list.count {
            min = IBox.lower(min, by: list[i])
            max = IBox.raise(max, by: list[i])
        }
        self.init(lo: min, hi: max)
    }

    public init(fitting: some Sequence<Vector>) {
        var box = IBox.empty
        for p in fitting {
            box = box.adding(p)
        }
        self = box
    }

    public init(_ list: Vector ...) {
        self.init(bounding: list)
    }
}

extension SIMD2: IBoxVector where Scalar: SignedInteger & FixedWidthInteger {
    public typealias IScalar = SIMD2.Scalar

    public static func infinite(_ val: Int) -> Self {
        val > 0
        ? .init(IScalar.max, IScalar.max)
        : .init(IScalar.min, IScalar.min)
    }
}

extension SIMD3: IBoxVector where Scalar: SignedInteger & FixedWidthInteger {
    public typealias IScalar = SIMD3.Scalar

    public static func infinite(_ val: Int) -> Self {
        val > 0
        ? .init(IScalar.max, IScalar.max, IScalar.max)
        : .init(IScalar.min, IScalar.min, IScalar.min)
    }
}

public struct BVH<Vec: IBoxVector, Element> {
    public typealias Box = IBox<Vec>

    public let elements: [Element]
    private let nodes: [Node]

    private enum Payload {
        case leaf(Int)
        case split(Int)
    }
    private struct Node {
        let box: Box
        let content: Payload
    }

    public init(_ list: [Element], _ boxFunc: (Element) -> Box) {
        self.elements = list
        guard !list.isEmpty else {
            self.nodes = []
            return
        }

        var nodes: [Node] = []
        nodes.reserveCapacity(elements.count * 2)
        let dummyNode = Node(box: .empty, content: .leaf(0))
        let boxes = elements.map(boxFunc)

        func build(from indexList: some Collection<Int>, into nodeIndex: Int) {
            if indexList.count == 1 {
                let index = indexList.first!
                nodes[nodeIndex] = .init(box: boxes[index], content: .leaf(index))
                return
            }

            let overall = indexList.reduce(Box.empty) { $0.union(boxes[$1]) }
            let maxDim = overall.maxDimension
            func centroid2(_ box: Box) -> Vec.IScalar {
                box.hi[maxDim] + box.lo[maxDim]
            }
            let sorted = indexList.sorted { centroid2(boxes[$0]) < centroid2(boxes[$1]) }
            let split = sorted.count / 2

            let nextIndex = nodes.count
            nodes.append(dummyNode)
            nodes.append(dummyNode)
            nodes[nodeIndex] = .init(box: overall, content: .split(nextIndex))

            build(from: sorted[0 ..< split], into: nextIndex)
            build(from: sorted[split ..< sorted.count], into: nextIndex + 1)
        }

        nodes.append(dummyNode)
        build(from: 0 ..< elements.count, into: 0)
        self.nodes = nodes
    }

    public func forEachPair(_ op: (Element, Element) -> Void) {
        func find(_ index: Int) {
            switch nodes[index].content {
            case .split(let subIndex):
                find(subIndex)
                find(subIndex + 1)
                findPairs(subIndex, subIndex + 1)
            case .leaf:
                break
            }
        }

        func findPairs(_ idx0: Int, _ idx1: Int) {
            let node0 = nodes[idx0]
            let node1 = nodes[idx1]
            guard node0.box.intersects(node1.box) else { return }

            switch (node0.content, node1.content) {
            case (.leaf(let elt0), .leaf(let elt1)):
                op(elements[elt0], elements[elt1])
            case (.leaf, .split(let index1)):
                findPairs(idx0, index1 + 0)
                findPairs(idx0, index1 + 1)
            case (.split(let index0), .leaf):
                findPairs(index0 + 0, idx1)
                findPairs(index0 + 1, idx1)
            case (.split(let index0), .split(let index1)):
                findPairs(index0 + 0, index1 + 0)
                findPairs(index0 + 0, index1 + 1)
                findPairs(index0 + 1, index1 + 0)
                findPairs(index0 + 1, index1 + 1)
            }
        }

        find(0)
    }
}

extension IBox: Sendable where Vector: Sendable {}

