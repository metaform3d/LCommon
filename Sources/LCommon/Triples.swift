
public enum Trinary: Sendable {
    case none
    case positive
    case negative

    public init<INT: SignedInteger>(sign: INT) {
        self = sign == 0 ? .none : (sign < 0 ? .negative : .positive)
    }

    public init(sign value: Float, tolerance: Float) {
        if abs(value) < tolerance {
            self = .none
        } else {
            self = value < 0 ? .negative : .positive
        }
    }

    public init(_ bool: Bool?) {
        self = bool.map { $0 ? .positive : .negative } ?? .none
    }

    public var sign: Int {
        switch self {
        case .none: 0
        case .positive: 1
        case .negative: -1
        }
    }

    public var bool: Bool? {
        switch self {
        case .none: nil
        case .positive: true
        case .negative: false
        }
    }

    public func map<T>(_ none: T, _ plus: T, _ minus: T) -> T {
        switch self {
        case .none: none
        case .positive: plus
        case .negative: minus
        }
    }

    public func opposite(_ other: Trinary) -> Bool {
        sign * other.sign == -1
    }

    /// combine compatible Trinary values, where `none` acts as don't care
    public func combine(_ other: Trinary) -> Trinary? {
        switch self {
        case .none:
            return other
        case .positive:
            return other == .negative ? nil : self
        case .negative:
            return other == .positive ? nil : self
        }
    }
}

public extension BinaryInteger {

    // positive - is between
    // negative - is not between
    // none     - on boundary
    func between(_ a: Self, _ b: Self) -> Trinary {
        guard self != a && self != b else { return .none }
        if a < b {
            return .init(self > a && self < b)
        }
        return .init(self < a && self > b)
    }
}

public enum SideListType: Sendable {
    case nones
    case aside
    case crossing
    case touching
}

public extension Array where Element == Trinary {

    var sideListType: SideListType? {
        var result: SideListType? = nil
        var common = Trinary.none
        for side in self {
            if let prev = result {
                switch prev {
                case .nones:
                    if side != .none {
                        result = .touching
                        common = side
                    }
                case .aside:
                    if side == .none {
                        result = .touching
                    } else if side.opposite(common) {
                        return .crossing
                    }
                case .touching:
                    if side.opposite(common) {
                        return .crossing
                    }
                default:
                    break
                }
            } else {
                switch side {
                case .none:
                    result = .nones
                default:
                    result = .aside
                    common = side
                }
            }
        }
        return result
    }
}

public protocol Triangular {
    associatedtype Vertex

    var a: Vertex { get }
    var b: Vertex { get }
    var c: Vertex { get }

    init(a: Vertex, b: Vertex, c: Vertex)
}

public extension Triangular {

    var vertices: some Sequence<Vertex> {
        IndexBasedSequence { index in
            guard index < 3 else { return nil }
            return self.get(index)
        }
    }

    func get(_ index: Int) -> Vertex {
        switch index % 3 {
        case 0: return a
        case 1: return b
        case 2: return c
        default: fatalError()
        }
    }

    func map<Y>(_ transform: (Vertex) -> Y) -> Triplet<Y> {
        .init(a: transform(a), b: transform(b), c: transform(c))
    }

    func loopMap<Y>(_ transform: (Vertex, Vertex) -> Y) -> Triplet<Y> {
        .init(a: transform(a, b), b: transform(b, c), c: transform(c, a))
    }

    func contains(_ x: Vertex) -> Bool where Vertex: Equatable {
        a == x || b == x || c == x
    }

    func findIndex(where test: (Vertex) -> Bool) -> Int? {
        var result: Int? = nil
        for i in (0 ..< 3) {
            guard test(get(i)) else { continue }
            if result != nil { return nil }
            result = i
        }
        return result
    }

    func findIndex(of x: Vertex) -> Int? where Vertex: Equatable {
        if a == x { return 0 }
        if b == x { return 1 }
        if c == x { return 2 }
        return nil
    }
}

public struct Triplet<Vertex>: Triangular {
    public let a: Vertex
    public let b: Vertex
    public let c: Vertex

    public init(a: Vertex, b: Vertex, c: Vertex) {
        self.a = a
        self.b = b
        self.c = c
    }
}

public extension Triangular {

    init(from: Triplet<Vertex>) {
        self.init(a: from.a, b: from.b, c: from.c)
    }
}

extension Triplet: Sendable where Vertex: Sendable {}
