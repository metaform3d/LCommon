
public protocol GridProtocol {
    associatedtype SquareSeq: Sequence<Square>

    var size: Square { get }
    var allSquares: SquareSeq { get }
    func toBasis(local: Square) -> Square?
    func fromBasis(basis: Square) -> Square
    func contains(_ spot: Square) -> Bool
}

public struct XYGridIterator<S>: Sequence, IteratorProtocol where S: Sequence, S.Element == Square {
    private var source: S.Iterator

    public init(_ seq: S) {
        self.source = seq.makeIterator()
    }

    public mutating func next() -> (Int, Int)? {
        guard let square = source.next() else { return nil }
        return (square.x, square.y)
    }
}

extension GridProtocol {

    public var count: Int { size.x * size.y }

    public var basis: Square.Grid { .init(size: size) }

    public var allXY: XYGridIterator<SquareSeq> {
        .init(allSquares)
    }

    public func contains(x: Int, y: Int) -> Bool {
        contains(.init(x: x, y: y))
    }
}

public struct Square:
    Hashable, Comparable, ExpressibleByArrayLiteral, CustomStringConvertible, Sendable
{
    public typealias ArrayLiteralElement = Int

    public let x: Int
    public let y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }

    public init(arrayLiteral elements: Int...) {
        self.init(x: elements[0], y: elements[1])
    }

    public init(_ f2: SIMD2<Float>) {
        self.init(x: Int(f2.x.rounded()), y: Int(f2.y.rounded()))
    }

    public init(_ d2: SIMD2<Double>) {
        self.init(x: Int(d2.x.rounded()), y: Int(d2.y.rounded()))
    }

    public var invertingX: Square { .init(x: -x, y: y) }

    public var invertingY: Square { .init(x: x, y: -y) }

    public var abs: Square { .init(x: Swift.abs(x), y: Swift.abs(y)) }

    public var vec: SIMD2<Int> { [x, y] }
    
    public var asFloat: SIMD2<Float> { .init(x: Float(x), y: Float(y))}

    public var asDouble: SIMD2<Double> { .init(x: Double(x), y: Double(y))}

    public static func + (lhs: Square, rhs: Square) -> Square {
        .init(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    public static func - (lhs: Square, rhs: Square) -> Square {
        .init(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    public static func * (lhs: Square, rhs: Int) -> Square {
        .init(x: lhs.x * rhs, y: lhs.y * rhs)
    }

    public static func * (lhs: Square, rhs: Square) -> Square {
        .init(x: lhs.x * rhs.x, y: lhs.y * rhs.y)
    }

    public static let zero = Square(x: 0, y: 0)
    public static let up = Square(x: 0, y: -1)
    public static let down = Square(x: 0, y: 1)
    public static let left = Square(x: -1, y: 0)
    public static let right = Square(x: 1, y: 0)

    public static func < (lhs: Square, rhs: Square) -> Bool {
        let dx = lhs.x - rhs.x
        if dx != 0 {
            return dx < 0
        }
        return (lhs.y - rhs.y) < 0
    }

    public var description: String {
        "(\(x), \(y))"
    }

    public struct GridIterator: Sequence, IteratorProtocol {
        fileprivate let grid: Grid
        fileprivate var source: any IteratorProtocol<Int>

        public mutating func next() -> Square? {
            guard let i = source.next() else { return nil }
            return grid.square(i)
        }
    }

    public struct Grid: GridProtocol, Equatable, Sendable {
        public let width: Int
        public let height: Int

        public init(width: Int, height: Int) {
            self.width = width
            self.height = height
        }

        public var size: Square { .init(x: width, y: height) }

        public func contains(_ spot: Square) -> Bool {
            spot.x >= 0 && spot.x < width && spot.y >= 0 && spot.y < height
        }

        public func toBasis(local: Square) -> Square? {
            guard contains(local) else { return nil }
            return local
        }

        public func fromBasis(basis: Square) -> Square {
            return basis
        }

        public func index(_ spot: Square) -> Int? {
            guard contains(spot) else { return nil }
            return spot.y * width + spot.x
        }

        public func square(_ index: Int) -> Square {
            .init(x: index % width, y: index / width)
        }

        public var allSquares: GridIterator {
            .init(grid: self, source: (0 ..< count).makeIterator())
        }
    }

    public struct OffsetGrid: GridProtocol, Equatable, Sendable {
        public let base: Square.Grid
        public let offset: Square

        public init(base: Square.Grid, offset: Square) {
            self.base = base
            self.offset = offset
        }

        public var size: Square { base.size }

        public func toBasis(local: Square) -> Square? {
            let basis = local - offset
            return base.toBasis(local: basis)
        }

        public func fromBasis(basis: Square) -> Square {
            return basis + offset
        }

        public func contains(_ spot: Square) -> Bool {
            base.contains(spot - offset)
        }

        public var allSquares: some Sequence<Square> {
            IndexBasedSequence { index in
                guard index < base.count else { return nil }
                return base.square(index) + offset
            }
        }

        public func subgrids(chunkSize: Square) -> GridField<Grid, OffsetGrid> {
            let division = Grid(
                width: (base.width + chunkSize.x - 1) / chunkSize.x,
                height: (base.height + chunkSize.y - 1) / chunkSize.y
            )
            var result = GridField<Grid, OffsetGrid>(grid: division, value: .init(base: .empty, offset: .zero))
            for spot in division.allSquares {
                let cell = spot * chunkSize
                result[spot] = .init(
                    base: .init(
                        width: min(chunkSize.x, base.width - cell.x),
                        height: min(chunkSize.y, base.height - cell.y)
                    ),
                    offset: cell + offset
                )
            }
            return result
        }
    }

    public struct GridField<G, T> where G: GridProtocol {
        public let grid: G
        public let base: Square.Grid
        public var values: [T]

        public init(grid: G, value: T) {
            self.grid = grid
            self.base = grid.basis
            self.values = .init(repeating: value, count: grid.count)
        }

        public subscript(spot: Square) -> T? {
            get {
                guard
                    let basis = grid.toBasis(local: spot),
                    let index = base.index(basis) else { return nil }
                return values[index]
            }
            set {
                guard
                    let newValue,
                    let basis = grid.toBasis(local: spot),
                    let index = base.index(basis) else { fatalError() }
                values[index] = newValue
            }
        }
    }
}

public extension Square.Grid {

    init(size: Square) {
        self.width = size.x
        self.height = size.y
    }

    init(square: Int) {
        self.width = square
        self.height = square
    }

    static var empty: Square.Grid { .init(width: 0, height: 0) }

    var asOffsetGrid: Square.OffsetGrid {
        .init(base: self, offset: .zero)
    }

    func subgrids(chunkSize: Square) -> Square.GridField<Square.Grid, Square.OffsetGrid> {
        asOffsetGrid.subgrids(chunkSize: chunkSize)
    }
}

extension Square.GridField: Sendable where G: Sendable, T: Sendable {}

public extension Square.GridField {

    init(grid: G, values: [T]) {
        self.grid = grid
        self.base = .init(size: grid.size)
        self.values = values
    }

    func enumerated() -> some Sequence<(Square, T)> {
        zip(base.allSquares.map(grid.fromBasis), values)
    }

    func map<R>(_ transform: (Square, T) throws -> R) rethrows -> Square.GridField<G, R> {
        let values = try enumerated().map { spot, val in try transform(spot, val) }
        return .init(grid: grid, values: values)
    }
}

public extension GridProtocol {

    func field<T>(_ create: (Square) -> T) -> Square.GridField<Self, T> {
        let base = Square.Grid(size: size)
        return .init(grid: self, values: base.allSquares.map(fromBasis).map(create))
    }
}

