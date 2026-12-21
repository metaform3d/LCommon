
public class Random {
    public typealias Scalar = Float

    private var generator: any RandomNumberGenerator

    /**
     * Init with basic seed value for a deterministic sequence, or nothing for always different.
     */
    public init(seed: UInt64? = nil) {
        if let seed {
            generator = SplitMix64(seed: seed)
        } else {
            generator = SystemRandomNumberGenerator()
        }
    }

    /**
     * Init with stream number to get a unique sequence per stream.
     */
    public init(streamID: UInt64) {
        self.generator = PhiloxRNG(streamID: streamID)
    }

    private func baserand() -> Scalar { Scalar.random(in: 0.0 ..< 1.0, using: &generator) }

    /**
     * Get a random boolean.
     */
    public func boolean(fractionTrue: Scalar = 0.5) -> Bool {
        return baserand() < fractionTrue
    }
    
    /**
     * Get an integer from a `count` of options, like rolling a fair die with that number of
     * sides. The result is normally zero-based unless a `from` is specified which shifts all
     * results up. So to roll a d6 and get `1...6`, call `integer(6, from: 1)`.
     */
    public func integer(_ count: Int, from shift: Int = 0) -> Int {
        return Int(baserand() * Scalar(count)) + shift
    }
    
    /**
     * Get an integer within an inclusive range.
     */
    public func integer(from min: Int, to max: Int) -> Int {
        return integer(max - min + 1, from: min)
    }
    
    /**
     * Get a random element from an array-like collection.
     */
    public func choice<Coll: RandomAccessCollection>(from array: Coll) -> Coll.Element? where Coll.Index == Int {
        guard array.count > 0 else { return nil }
        return array[integer(array.count)]
    }

    /**
     * Get a random subset of an array-like collection.
     */
    public func subset<C: RandomAccessCollection>(of array: C, n: Int) -> [C.Element] where C.Index == Int {
        guard array.count > 0 else { return [] }
        var index: Set<Int> = []
        while index.count < n {
            index.insert(integer(array.count))
        }
        return index.map { array[$0] }
    }

    /**
     * Take an ordered sequence and return the elements as a shuffled array.
     */
    public func shuffled<Seq : Sequence>(from seq: Seq) -> [Seq.Element] {
        // inside-out Fisher–Yates shuffle
        var result: [Seq.Element] = []
        result.reserveCapacity(seq.underestimatedCount)
        for elt in seq {
            let j = integer(result.count + 1)
            if j == result.count {
                result.append(elt)
            } else {
                result.append(result[j])
                result[j] = elt
            }
        }
        return result
    }
    
    /**
     * Extract some random fraction of an array.
     */
    public func extract<Seq : Sequence>(fraction: Scalar, from seq: Seq) -> [Seq.Element] {
        var result: [Seq.Element] = []
        for elt in seq {
            if baserand() < fraction {
                result.append(elt)
            }
        }
        return result
    }
    
    /**
     * Get a floating point number uniformly placed between 0 and less than 1 (or `scale`).
     */
    public func uniform(_ scale: Scalar = 1) -> Scalar {
        return baserand() * scale
    }
    
    /**
     * Get a floating point number uniformly placed between -1 and less than 1 (or `-scale` to `scale`).
     */
    public func centered(_ scale: Scalar = 1) -> Scalar {
        return scale * (uniform() * 2 - 1)
    }
    
    /**
     * Get a floating point number uniformly placed inside the range from low to high.
     */
    public func range(_ low: Scalar, _ high: Scalar) -> Scalar {
        return low + uniform(high - low)
    }

    /**
     * Get a floating point number uniformly placed inside the range from low to high.
     */
    public func range(_ rng: Range<Float>) -> Scalar {
        return range(rng.lowerBound, rng.upperBound)
    }

    /**
     * Get a vector that lies within the unit circle.
     */
    public func circular() -> SIMD2<Scalar> {
        while true {
            let vec = SIMD2<Scalar>(centered(), centered())
            if vec.lengthSquared < 1 {
                return vec
            }
        }
    }
    
    /**
     * Get a vector that lies within the unit sphere.
     */
    public func spherical() -> SIMD3<Scalar> {
        while true {
            let vec = SIMD3<Scalar>(centered(), centered(), centered())
            if vec.lengthSquared < 1 {
                return vec
            }
        }
    }

    /**
     * Get a random 3d direction.
     */
    public func direction() -> SIMD3<Scalar> {
        while true {
            let vec = spherical()
            if let norm = vec.normalized() {
                return norm
            }
        }
    }

    /**
     * Get a random rotation, uniformly distributed over all orientations
     * (Shoemake, "Uniform Random Rotations", Graphics Gems III).
     */
    public func rotation() -> Quat {
        let u1 = uniform()
        let a = uniform(2 * .pi)
        let b = uniform(2 * .pi)
        let s1 = (1 - u1).squareRoot()
        let s2 = u1.squareRoot()
        return Quat(ix: s1 * maths.sin(a), iy: s1 * maths.cos(a), iz: s2 * maths.sin(b), r: s2 * maths.cos(b))
    }

    /**
     * Get barycentric coordinates that sum to 1.
     */
    public func barycentric() -> SIMD3<Scalar> {
        while true {
            let b0 = uniform()
            let b1 = uniform()
            if b0 + b1 < 1 {
                return SIMD3<Scalar>(b0, b1, 1 - b0 - b1)
            }
        }
    }

    /**
     * Get color with a random hue.
     */
    public func color(saturation: Float, value: Range<Float>? = nil) -> ColorF {
        .init(hsv: uniform(), saturation, range(value ?? 0.5 ..< 0.5))
    }

    private var _lastBoxMuller: Scalar?

    /**
     * Get a random value in a normal distribution with a given variance (standard deviation).
     */
    public func normal(variance: Scalar) -> Scalar {
        if let last = _lastBoxMuller {
            _lastBoxMuller = nil
            return last * variance
        }
        let xy = circular()
        let len2 = xy.lengthSquared
        let r = maths.sqrt(-2 * maths.log(len2) / len2)
        
        // Box-Muller generates two values per step, store one
        _lastBoxMuller = xy.x * r
        return xy.y * r * variance
    }

    /**
     * Get a random integer fitting a Poisson distribution. The `lambda` is the average
     * count we expect to get.
     */
    public func poisson(lambda: Scalar) -> Int {
        if lambda > 100 {
            while true {
                let count = Int((lambda + normal(variance: lambda)).rounded())
                if count >= 0 {
                    return count
                }
            }
        }

        let certainty = maths.exp(-lambda)
        var count = 0
        var probability: Float = 1.0
        repeat {
            count += 1
            probability *= uniform()
        } while probability > certainty
        return count - 1
    }
}

extension Random {
    
    private func approx(value: Int, count: Int = 4) -> Set<Int> {
        var result: Set<Int> = []
        for _ in 1 ... count {
            let factor = maths.exp2(range(-1, 1))
            result.insert(Int((factor * Float(value)).rounded()))
        }
        return result
    }
    
    func boxSides(triangleCount num: Int) -> SIMD3<Int> {
        let halfCount = Float(num) / Float(4)
        func half(_ d: SIMD3<Int>) -> Float {
            Float(d.x * d.y + d.x * d.z + d.y * d.z)
        }
        func compare(a: SIMD3<Int>, b: SIMD3<Int>) -> Bool {
            abs(half(a) - halfCount) < abs(half(b) - halfCount)
        }
        var test = BestOfMany<SIMD3<Int>, Never>(compare: compare)
        let averageSide = Int(maths.sqrt(halfCount / 3).rounded())
        for i in approx(value: averageSide) {
            for j in approx(value: averageSide) {
                var k = Int((halfCount - Float(i * j)) / Float(i + j)) - 1
                while half([i, j, k]) < halfCount {
                    k += 1;
                }
                if i <= 0 || j <= 0 || k <= 0 {
                    continue
                }
                test.add([i, j, k])
                test.add([i - 1, j, k])
                test.add([i, j - 1, k])
                test.add([i, j, k - 1])
            }
        }
        return test.best ?? [averageSide, averageSide, averageSide]
    }
}

/// A small, fast, deterministic generator (SplitMix64) used to give `Random` a
/// repeatable sequence when seeded.
private struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// This RNG can be seeded with a stream number and generate separate deterministic
/// sequences for each stream. Can also recapituate any number in the sequence by index.
private struct PhiloxRNG: RandomNumberGenerator {
    private let streamID: UInt64
    private var counter0: UInt64 = 0
    private var counter1: UInt64 = 0
    private var cachedWord: UInt64?

    init(streamID: UInt64) {
        self.streamID = streamID
    }

    private static let M: UInt64 = 0xD2B74407B1CE6E93
    private static let W: UInt64 = 0x9E3779B97F4A7C15 // Golden ratio (Weyl constant)

    private static func generate(counter: (UInt64, UInt64), key: UInt64) -> (UInt64, UInt64) {
        var c0 = counter.0
        var c1 = counter.1
        var k = key

        for _ in 0..<10 {
            let mul = c0.multipliedFullWidth(by: M)

            let nextC0 = mul.high ^ k ^ c1
            let nextC1 = mul.low

            c0 = nextC0
            c1 = nextC1

            k &+= W
        }

        return (c0, c1)
    }

    mutating func next() -> UInt64 {
        if let word = cachedWord {
            cachedWord = nil
            return word
        }

        let (word1, word2) = PhiloxRNG.generate(
            counter: (counter0, counter1),
            key: streamID
        )

        counter0 &+= 1
        if counter0 == 0 {
            counter1 &+= 1
        }

        cachedWord = word2
        return word1
    }
}
