public protocol ContinuousVectorModel {
    associatedtype Scalar: BinaryFloatingPoint

    var delta: Scalar { get }
    func firstState() -> [Scalar]
    func cost(_ vec: [Scalar]) -> Scalar
}

extension ContinuousVectorModel {

    // Perform a simple gradient descent to find some local minimum.
    public func optimize() -> [Scalar] {
        var fvec = firstState()
        var next = fvec
        var w0 = cost(fvec)
        var w1 = w0
        var grad: [Scalar] = []
        let dx = delta
        var mover = Scalar(100.0)

        print(fvec)
        while true {
            // compute gradient
            grad.removeAll(keepingCapacity: true)
            for (index, value) in fvec.enumerated() {
                fvec[index] = value + dx
                let w = cost(fvec)
                fvec[index] = value
                grad.append((w - w0) / dx)
            }

            let gmax = grad.reduce(0) { max($0, abs($1)) }
            print("cost \(w0), gmax \(gmax)")

            // move in gradient direction as long as it decreases cost
            while true {
                for i in 0 ..< fvec.count {
                    next[i] = fvec[i] - mover * dx * grad[i] / gmax
                }
                w1 = cost(next)
                if w1 < w0 {
                    break
                }
                mover = mover / 5
                if mover < 1e-5 {
                    print(fvec)
                    return fvec
                }
            }
            fvec = next
            w0 = w1
        }
    }
}

public protocol Genotype: CustomStringConvertible {
    static func createRandom() -> Self
//    func cross(with: Self) -> Self
    func mutate() -> Self
}

public class GenePool<Member: Genotype> {
    public var cuttoffFraction = Float(0.1)
    public var transferFraction = Float(0.2)
    public var population: [Member] = []

    public init(populationSize: Int) {
        for _ in 1 ... populationSize {
            population.append(Member.createRandom())
        }
    }

    public func select(fitness: [Float]) {
        let sortedPairs = population.enumerated().sorted { (a, b) -> Bool in
            fitness[a.0] > fitness[b.0]
        }
        let sortedPop = sortedPairs.map(\.1)
        let cutoff = Int(cuttoffFraction * Float(population.count))
        for i in 0 ..< cutoff {
            print("   \(sortedPairs[i].element): \(fitness[sortedPairs[i].offset])")
        }

        let topRange = 0 ..< cutoff
        var newPopulation = Array(sortedPop[topRange])
        // Zero-based copy: indices below are offsets into the middle band, not into sortedPop.
        let middlePop = Array(sortedPop.dropFirst(cutoff).dropLast(cutoff))
        var usedIndex: Set<Int> = []

        while Float(newPopulation.count) < Float(middlePop.count) * transferFraction {
            let f = Float.random(in: 0 ..< 1)
            var index = Int(f * f * f * Float(middlePop.count))
            while index >= 0 {
                if !usedIndex.contains(index) {
                    usedIndex.insert(index)
                    newPopulation.append(middlePop[index])
                    break
                }
                index -= 1
            }
        }

        let breedCount = newPopulation.count
        while newPopulation.count < population.count {
            let parent = newPopulation[Int.random(in: 0 ..< breedCount)]
            if Bool.random() {
                newPopulation.append(parent.mutate())
            } else {
                newPopulation.append(parent)
            }
        }
        population = newPopulation
    }
}

public protocol AnnealableState: Sendable {
    associatedtype Delta: Sendable

    var energy: Double { get }
    func generateDelta() -> Delta
    func conflict(_ a: Delta, _ b: Delta) -> Bool
    func energyDelta(for delta: Delta) -> Double

    mutating func apply(delta: Delta)
}

extension AnnealableState {

    public static func tempSchedule(value: Double, count: Int, exponent: Double = 3.0) -> some Sequence<Double> {
        IndexBasedSequence { i in
            guard i < count else { return nil }
            let progress = Double(i) / Double(count)
            return value * maths.pow(1.0 - progress, exponent)
        }
    }

    public static func shouldAccept(deltaE: Double, temperature: Double) -> Bool {
        guard deltaE >= 0 else { return true }
        guard temperature > 0 else { return false }
        return Double.random(in: 0.0..<1.0) < maths.exp(-deltaE / temperature)
    }

    public mutating func optimize(targetEnergy: Double, maxIterations: Int, tempExponent: Double = 3) {
        //let initialGap = max(energy - targetEnergy, 1e-8)
        let infoN = maxIterations / 5
        var info = 1

        var deltaSum = 0.0
        for _ in 0 ..< 100 {
            deltaSum += energyDelta(for: generateDelta())
        }
        let startValue = deltaSum / 100

        print("starting energy \(energy), value \(startValue)")
        for temperature in Self.tempSchedule(value: startValue, count: maxIterations) {
            if info % infoN == 0 {
                print("energy \(energy)")
            }
            info += 1

            if energy <= targetEnergy {
                return
            }

            let delta = generateDelta()
            let deltaE = energyDelta(for: delta)

            if Self.shouldAccept(deltaE: deltaE, temperature: temperature) {
                apply(delta: delta)
            }
        }
    }

    public mutating func optimizeParallel(
        targetEnergy: Double,
        maxIterations: Int,
        batchSize: Int = 32,
        tempExponent: Double = 3
    ) async {
        let initialGap = max(energy - targetEnergy, 1e-8)
        let batch = batchSize

        for temperature in Self.tempSchedule(value: initialGap, count: maxIterations) {
            if energy <= targetEnergy {
                return
            }

            let deltas = generateIndependentDeltas(batch)
            for delta in await evaluateInParallel(deltas: deltas, temperature: temperature) {
                apply(delta: delta)
            }
        }
    }

    public func generateIndependentDeltas(_ count: Int) -> [Delta] {
        var batch: [Delta] = []
        batch.reserveCapacity(count)
        for _ in 0 ..< (count * 2) {
            if batch.count == count { break }
            let candidate = generateDelta()
            let hasConflict = batch.contains { conflict($0, candidate) }
            if !hasConflict {
                batch.append(candidate)
            }
        }
        return batch
    }

    private func evaluateInParallel(deltas: [Delta], temperature: Double) async -> [Delta] {
        return await withTaskGroup(of: Delta?.self) { group in
            for delta in deltas {
                group.addTask {
                    let deltaE = self.energyDelta(for: delta)
                    if Self.shouldAccept(deltaE: deltaE, temperature: temperature) {
                        return delta
                    }
                    return nil
                }
            }

            var results: [Delta] = []
            for await result in group {
                if let result {
                    results.append(result)
                }
            }
            return results
        }
    }
}
