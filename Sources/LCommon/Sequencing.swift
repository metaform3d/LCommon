
public struct SpawnerSequence<I>: Sequence where I: IteratorProtocol {
    private let spawn: () -> I

    public init(spawn: @escaping () -> I) {
        self.spawn = spawn
    }

    public func makeIterator() -> I {
        spawn()
    }
}

public struct IndexBasedSequence<Element>: Sequence {
    private let step: Int
    private let body: (Int) -> Element?

    public init(step: Int = 1, body: @escaping (Int) -> Element?) {
        self.step = step
        self.body = body
    }

    public struct Iterator: IteratorProtocol {
        fileprivate let step: Int
        fileprivate let closure: (Int) -> Element?
        fileprivate var index = 0

        public mutating func next() -> Element? {
            guard let elt = closure(index) else { return nil }
            index += step
            return elt
        }
    }

    public func makeIterator() -> Iterator {
        .init(step: step, closure: body)
    }
}

public extension MutableCollection where Self: RandomAccessCollection, Element: Comparable {

    /// Finds the k-th smallest element in the collection.
    /// - Parameter k: The 0-based offset of the element to find (0 is the minimum).
    /// - Returns: The k-th smallest element, or nil if k is out of bounds.
    mutating func quickSelect(k: Int) -> Element? {
        guard k >= 0 && k < count else { return nil }

        var left = startIndex
        var right = index(before: endIndex)

        let targetIndex = index(startIndex, offsetBy: k)

        while left <= right {
            let pivotIndex = partition(low: left, high: right)

            if pivotIndex == targetIndex {
                return self[pivotIndex]
            } else if pivotIndex > targetIndex {
                right = index(before: pivotIndex)
            } else {
                left = index(after: pivotIndex)
            }
        }

        return nil
    }

    private mutating func partition(low: Index, high: Index) -> Index {
        let dist = distance(from: low, to: high)
        let randomOffset = Int.random(in: 0...dist)
        let randomIndex = index(low, offsetBy: randomOffset)
        swapAt(randomIndex, high)

        let pivot = self[high]
        var i = low
        var j = low
        while j < high {
            if self[j] <= pivot {
                swapAt(i, j)
                formIndex(after: &i)
            }
            formIndex(after: &j)
        }

        swapAt(i, high)
        return i
    }
}

public extension Sequence where Element: BinaryFloatingPoint {

    var meanSquare: Element {
        var sum = Element(0)
        var num = Element(0)
        for f in self {
            sum += f * f
            num += 1
        }
        return sum / num
    }

    var average: Element {
        var num = Element(0)
        let sum = reduce(Element(0)) {
            num += 1
            return $0 + $1
        }
        return sum / num
    }
}

public extension Sequence where Element: Hashable {

    func removingDuplicates() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

public extension Array where Element == Float {

    var argmax: Int {
        var curMax = -Float.infinity
        var index = -1
        for (i, value) in enumerated() {
            if value > curMax {
                curMax = value
                index = i
            }
        }
        return index
    }

    func softMaxChoice() -> Int {
        guard count > 0 else { fatalError() }
        let p = Float.random(in: 0 ..< 1)
        var base = Float(0)
        for (i, p0) in enumerated() {
            if base + p0 > p {
                return i
            }
            base += p0
        }
        return count - 1
    }
}

public extension Array {

    func permutations() -> [Array] {
        if count < 2 {
            return [self]
        }
        if count == 2 {
            return [self, self.reversed()]
        }
        var result: [Array] = []
        for (i, elt) in enumerated() {
            var recur = self
            recur.remove(at: i)
            for tail in recur.permutations() {
                result.append([elt] + tail)
            }
        }
        return result
    }
}

public extension Array where Element: Hashable {

    mutating func removeDuplicates() {
        self = self.removingDuplicates()
    }
}

/**
 * How many times do you want to write the logic to find the best of something? Maybe once?
 *
 * This structure allows a client to find the best of any element by adding them one by one.
 * There are three ways to use this object:
 *
 *  - Find the max: Use default `init()`, then call `add(_:quality:)` for all elements.
 *                      The best element will have the maximum quality.
 *
 *  - Find the min: Use default `init()`, then call `add(_:cost:)` for all elements.
 *                      The best element will have the minimum cost.
 *
 *  - Find the winner: Call `init(compare:)` with a closure that compares two elements, then
 *                      call `add(_:)` for all elements. The best element will be the one that
 *                      was best in all its comparisons. Metric can be `Never` in this case
 */
public struct BestOfMany<Element, Metric> where Metric: Comparable {
    public var best: Element?
    private var bestValue: Metric? = nil
    private let isBetter: ((Element, Element) -> Bool)?

    /**
     * The optional closure compares two elements and returns true if the first is better than
     * the second.
     */
    public init(compare: ((Element, Element) -> Bool)? = nil) {
        self.isBetter = compare
    }

    /**
     * Add an element using the comparison closure.
     */
    public mutating func add(_ elt: Element) {
        if best == nil || isBetter!(elt, best!) {
            best = elt
        }
    }

    /**
     * Add an element with a given quality ranking. Best will have highest quality.
     */
    public mutating func add(_ elt: Element, quality: Metric) {
        if best == nil || (bestValue! < quality) {
            best = elt
            bestValue = quality
        }
    }

    /**
     * Add an element with a given cost ranking. Best will have lowest cost.
     */
    public mutating func add(_ elt: Element, cost: Metric) {
        if best == nil || (bestValue! > cost) {
            best = elt
            bestValue = cost
        }
    }
}

public extension Sequence {

    func findBest<Metric: Comparable>(quality: (Element) -> Metric) -> Element? {
        var find = BestOfMany<Element, Metric>()
        for element in self {
            find.add(element, quality: quality(element))
        }
        return find.best
    }
}

// https://www.youtube.com/watch?v=L4xOCvELWlU
//
public struct PezArray<Element>: Sequence {
    private var elements: [Element] = []
    private var ids: [Int] = []
    private var idMap: [Int] = []

    private var invariant: Bool {
        guard ids.count == idMap.count, ids.count >= elements.count else { return false }
        var used: Set<Int> = []
        for (index, id) in ids.enumerated() {
            guard idMap[id] == index else { return false }
            used.insert(id)
        }
        return used.count == idMap.count
    }

    public init() { }

    public var indices: ArraySlice<Int> {
        ids[0 ..< elements.count]
    }

    public mutating func append(_ elt: Element) -> Int {
        let newId: Int
        if ids.count > elements.count {
            newId = ids[elements.count]
        } else {
            newId = ids.count
            idMap.append(newId)
            ids.append(newId)
        }
        elements.append(elt)
        assert(invariant)
        return newId
    }

    public mutating func delete(id: Int) {
        let index = idMap[id]
        guard index < elements.count else { fatalError() }
        let lastIndex = elements.count - 1
        if lastIndex != index {
            let lastElt = elements[lastIndex]
            let lastId = ids[lastIndex]

            elements[lastIndex] = elements[index]
            elements[index] = lastElt
            ids[lastIndex] = id
            ids[index] = lastId
            idMap[id] = lastIndex
            idMap[lastId] = index
        }
        _ = elements.popLast()
        assert(invariant)
    }

    public subscript(id: Int) -> Element? {
        get {
            let index = idMap[id]
            guard index < elements.count else { return nil }
            return elements[index]
        }
        set {
            guard let newValue else {
                delete(id: id)
                return
            }
            let index = idMap[id]
            guard index < elements.count else { return }
            elements[index] = newValue
        }
    }

    public func makeIterator() -> IndexingIterator<[Element]> {
        elements.makeIterator()
    }

    public func enumerated() -> IndexBasedSequence<(Int, Element)> {
        IndexBasedSequence { index in
            guard index < elements.count else { return nil }
            return (ids[index], elements[index])
        }
    }
}

public extension PezArray {

    init(array: [Element]) {
        self.elements = array
        self.ids = Array(0 ..< array.count)
        self.idMap = ids
    }
}

extension PezArray: Sendable where Element: Sendable {}
