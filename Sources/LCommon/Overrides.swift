
public struct ArrayOverride<Element> {
    private let baseCount: Int
    private let lookup: (Int) -> Element
    private var local: [Int: Element] = [:]
    private var more: [Element] = []

    public init(count: Int, lookup: @escaping (Int) -> Element) {
        self.baseCount = count
        self.lookup = lookup
    }

    public init(array: [Element]) {
        self.init(count: array.count) { array[$0] }
    }

    public var count: Int { more.count + baseCount }

    public mutating func append(_ val: Element) {
        more.append(val)
    }

    public subscript(index: Int) -> Element? {
        get {
            if index < baseCount {
                if let v = local[index] {
                    return v
                }
                return lookup(index)
            }
            return more[index - baseCount]
        }
        set {
            guard let newValue else { fatalError() }
            if index < baseCount {
                local[index] = newValue
            } else {
                more[index - baseCount] = newValue
            }
        }
    }
}

public struct DictionaryOverride<Key: Hashable, Value> {
    private let baseKeys: Set<Key>?
    private let lookup: (Key) -> Value?
    private var overs: [Key: Optional<Value>] = [:]

    public init(keys: Set<Key>?, lookup: @escaping (Key) -> Value?) {
        self.baseKeys = keys
        self.lookup = lookup
    }

    public init(dictionary: [Key: Value]) {
        self.baseKeys = Set(dictionary.keys)
        self.lookup = { dictionary[$0] }
    }

    public var keys: Set<Key> {
        var result = baseKeys!
        for (key, entry) in overs {
            switch entry {
            case .none:
                result.remove(key)
            case .some:
                result.insert(key)
            }
        }
        return result
    }

    public subscript(key: Key) -> Value? {
        get {
            if let over = overs[key] {
                switch over {
                case .none:
                    return nil
                case .some(let val):
                    return val
                }
            }
            return lookup(key)
        }
        set {
            overs[key] = newValue
        }
    }
}

public struct PezArrayOverride<Element> {
    private var base: DictionaryOverride<Int, Element>
    private let idOffset: Int
    private var more = PezArray<Element>()

    public init(baseIds: Set<Int>, lookup: @escaping (Int) -> Element?) {
        self.base = .init(keys: baseIds, lookup: lookup)
        self.idOffset = baseIds.max().map { $0 + 1 } ?? 0
    }

    public init(pez: PezArray<Element>) {
        self.init(baseIds: Set(pez.indices)) { pez[$0] }
    }

    public var indices: Set<Int> {
        base.keys.union(Set(more.indices.map { $0 + idOffset }))
    }

    public mutating func append(_ elt: Element) -> Int {
        more.append(elt) + idOffset
    }

    public mutating func delete(id: Int) {
        if id < idOffset {
            assert(base.keys.contains(id))
            base[id] = nil
        } else {
            more.delete(id: id - idOffset)
        }
    }

    public subscript(id: Int) -> Element? {
        get {
            if id < idOffset {
                return base[id]
            } else {
                return more[id - idOffset]
            }
        }
        set {
            guard let newValue else {
                delete(id: id)
                return
            }
            if id < idOffset {
                base[id] = newValue
            } else {
                more[id - idOffset] = newValue
            }
        }
    }

    public func enumerated() -> [(Int, Element)] {
        indices.map { ($0, self[$0]!) }
    }
}



