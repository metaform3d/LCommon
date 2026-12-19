
/// An animated object evolves over time and has a finite duration
public protocol Animated: AnyObject {
    /// update the state of the object by advancing time by an interval
    func update(dt: Float)
    /// when the animation ends the remainder is the interval that was not consumed
    var remainder: Float? { get }
    /// walk running sub-animated objects and return first non-nil result
    func queryActive<T>(_ closure: (any Animated) -> T?) -> T?
}

public extension Animated {
    /// the animation is done when remainder is non-nil
    var done: Bool { remainder != nil }

    func queryActive<T>(_ closure: (any Animated) -> T?) -> T? {
        guard !done else { return nil }
        return closure(self)
    }

    /// walk all running sub-animated objects
    func enumActive(_ closure: (any Animated) -> Void) {
        _ = queryActive { anim in 
            closure(anim); 
            return Bool?.none
        }
    }
}

public enum AnimationGangType {
    case serial
    case parallel
}

public class AnimationGang: Animated {
    let type: AnimationGangType
    var list: [any Animated]
    public var remainder: Float?

    var invariant: Bool {
        if remainder == nil {
            let valid = list.reduce(0) { $1.done ? $0 : $0 + 1 }
            guard valid == list.count && valid > 0 else {
                print("* non-ready animations in list")
                return false
            }
            return true
        }
        guard list.isEmpty else {
            print("* remained with non-empty list")
            return false
        }
        return true
    }

    public init(_ type: AnimationGangType, _ base: [any Animated] = []) {
        self.type = type
        self.list = base.filter { !$0.done }
        self.remainder = list.isEmpty ? 0.0 : nil
        assert(invariant)
    }

    public func update(dt: Float) {
        assert(invariant)
        guard !list.isEmpty else { return }
        var interval = dt
        var tail: Float = 0
        func update(anim: any Animated) -> Bool {
            anim.update(dt: interval)
            if let rem = anim.remainder {
                tail = rem
                return false
            }
            return true
        }

        switch type {
        case .parallel:
            var remains: [Float] = []
            for i in (0 ..< list.count).reversed() {
                guard !update(anim: list[i]) else { continue }
                remains.append(tail)
                list.remove(at: i)
            }
            guard list.isEmpty else { return }
            remainder = remains.max()
        case .serial:
            while !list.isEmpty {
                guard !update(anim: list[0]) else { return }
                list.removeFirst()
                interval = tail
            }
            remainder = tail
        }
    }

    public func queryActive<T>(_ closure: (any Animated) -> T?) -> T? {
        guard !list.isEmpty else { return nil }
        switch type {
        case .parallel:
            for elt in list {
                if let result = elt.queryActive(closure) {
                    return result
                }
            }
        case .serial:
            if let result = list[0].queryActive(closure) {
                return result
            }
        }
        return nil
    }
}

/// fire the closure when run. duration is zero
public class AnimationEvent: Animated {
    let event: () -> Void
    public var remainder: Float? = nil
    public init(_ event: @escaping () -> Void) {
        self.event = event
    }

    public func update(dt: Float) {
        assert(remainder == nil)
        event()
        remainder = dt
    }
}

/// generates a parameter from 0...1 over the given time.
/// used as a building block of other animations
public class AnimationInterval: Animated {
    public let total: Float
    var current: Float = 0
    public init(total: Float) {
        self.total = total
    }

    public func update(dt: Float) {
        current += dt
    }

    public var fraction: Float { current / total }

    public func curve(_ type: AnimationCurve) -> Float {
        type.map(t: fraction)
    }

    public var remainder: Float? {
        current > total ? current - total : nil
    }
}

/// Common interpolation curves
public enum AnimationCurve {
    case linear
    case easeInQuad, easeOutQuad, easeInOutQuad
    case easeInCubic, easeOutCubic, easeInOutCubic
    case easeInQuart, easeOutQuart, easeInOutQuart
    case easeInSine, easeOutSine, easeInOutSine
    case easeInExpo, easeOutExpo, easeInOutExpo
    case easeOutElastic
    case easeOutBounce

    /// Maps a linear input parameter `t` (0...1) to an eased output value.
    public func map(t: Float) -> Float {
        let t = max(0, min(1, t))
        
        switch self {
        case .linear:
            return t
            
        case .easeInQuad:
            return t * t
        case .easeOutQuad:
            return t * (2 - t)
        case .easeInOutQuad:
            return t < 0.5 ? 2 * t * t : -1 + (4 - 2 * t) * t
            
        case .easeInCubic:
            return t * t * t
        case .easeOutCubic:
            let p = t - 1
            return p * p * p + 1
        case .easeInOutCubic:
            return t < 0.5 ? 4 * t * t * t : (t - 1) * (2 * t - 2) * (2 * t - 2) + 1
            
        case .easeInQuart:
            return t * t * t * t
        case .easeOutQuart:
            let p = t - 1
            return 1 - p * p * p * p
        case .easeInOutQuart:
            let p = t - 1
            return t < 0.5 ? 8 * t * t * t * t : 1 - 8 * p * p * p * p
            
        case .easeInSine:
            return 1 - maths.cos((t * .pi) / 2)
        case .easeOutSine:
            return maths.sin((t * .pi) / 2)
        case .easeInOutSine:
            return -(maths.cos(.pi * t) - 1) / 2
            
        case .easeInExpo:
            return t == 0 ? 0 : maths.exp2(10 * (t - 1))
        case .easeOutExpo:
            return t == 1 ? 1 : 1 - maths.exp2(-10 * t)
        case .easeInOutExpo:
            if t == 0 { return 0 }
            if t == 1 { return 1 }
            return t < 0.5 ? maths.exp2(20 * t - 10) / 2 : (2 - maths.exp2(-20 * t + 10)) / 2
            
        case .easeOutElastic:
            if t == 0 { return 0 }
            if t == 1 { return 1 }
            return maths.exp2(-10 * t) * maths.sin((t - 0.075) * (2 * .pi) / 0.3) + 1
            
        case .easeOutBounce:
            let n1: Float = 7.5625
            let d1: Float = 2.75
            var mutableT = t
            if mutableT < 1 / d1 {
                return n1 * mutableT * mutableT
            } else if mutableT < 2 / d1 {
                mutableT -= 1.5 / d1
                return n1 * mutableT * mutableT + 0.75
            } else if mutableT < 2.5 / d1 {
                mutableT -= 2.25 / d1
                return n1 * mutableT * mutableT + 0.9375
            } else {
                mutableT -= 2.625 / d1
                return n1 * mutableT * mutableT + 0.984375
            }
        }
    }

    /// Maps a linear parameter x (0...max) to an eased output value.
    public func map(x: Float, max: Float) -> Float {
        map(t: x / max)
    }
}