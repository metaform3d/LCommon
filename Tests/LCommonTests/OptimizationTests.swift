import Testing
@testable import LCommon

// MARK: - Gradient descent

private struct Bowl: ContinuousVectorModel {
    let center: [Double]
    var delta: Double { 1e-6 }
    func firstState() -> [Double] { center.map { _ in 0 } }
    func cost(_ vec: [Double]) -> Double {
        zip(vec, center).reduce(0) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) }
    }
}

@Suite struct ContinuousVectorModelTests {
    @Test func findsMinimumOfBowl() {
        let model = Bowl(center: [3, -1, 0.5])
        let result = model.optimize()
        for (r, c) in zip(result, model.center) {
            #expect(abs(r - c) < 1e-2)
        }
        #expect(model.cost(result) < model.cost(model.firstState()))
    }
}

// MARK: - Genetic selection

private struct Gene: Genotype {
    var value: Int
    static func createRandom() -> Gene { Gene(value: Int.random(in: 0 ..< 1000)) }
    func mutate() -> Gene { Gene(value: value + Int.random(in: -5 ... 5)) }
    var description: String { "\(value)" }
}

@Suite struct GenePoolTests {
    @Test(arguments: [3, 10, 25, 100])
    func selectKeepsSizeAndElite(size: Int) {
        let pool = GenePool<Gene>(populationSize: size)
        #expect(pool.population.count == size)
        let before = pool.population.map(\.value)
        let fitness = before.map(Float.init)
        pool.select(fitness: fitness)

        #expect(pool.population.count == size)
        // The top `cutoff` members are carried over first, best first.
        let cutoff = Int(pool.cuttoffFraction * Float(size))
        let elite = Array(before.sorted(by: >).prefix(cutoff))
        #expect(Array(pool.population.prefix(cutoff).map(\.value)) == elite)
        // The bottom `cutoff` members are never chosen directly as parents
        // (only reachable as an unlucky mutation), so the worst value can't improve the minimum.
        #expect(pool.population.map(\.value).min()! >= before.min()! - 5)
    }

    @Test func repeatedSelectionImprovesFitness() {
        let pool = GenePool<Gene>(populationSize: 50)
        let startMean = Double(pool.population.map(\.value).reduce(0, +)) / 50
        for _ in 0 ..< 20 {
            pool.select(fitness: pool.population.map { Float($0.value) })
        }
        let endMean = Double(pool.population.map(\.value).reduce(0, +)) / 50
        #expect(endMean > startMean)
    }
}

// MARK: - Simulated annealing

/// Integers that want to reach zero; each change nudges one entry by ±1.
private struct Counters: AnnealableState {
    struct Delta: Sendable {
        let index: Int
        let step: Int
    }

    var values: [Int]

    var energy: Double { Double(values.reduce(0) { $0 + $1 * $1 }) }

    func generateDelta() -> Delta {
        Delta(index: Int.random(in: values.indices), step: Bool.random() ? 1 : -1)
    }

    func conflict(_ a: Delta, _ b: Delta) -> Bool { a.index == b.index }

    func energyDelta(for delta: Delta) -> Double {
        let v = values[delta.index]
        return Double((v + delta.step) * (v + delta.step) - v * v)
    }

    mutating func apply(delta: Delta) {
        values[delta.index] += delta.step
    }
}

@Suite struct AnnealableStateTests {
    @Test func temperatureSchedule() {
        let temps = Array(Counters.tempSchedule(value: 8, count: 4, exponent: 1))
        #expect(temps == [8, 6, 4, 2])
        let cubic = Array(Counters.tempSchedule(value: 1, count: 2))
        #expect(cubic == [1, 0.125])
    }

    @Test func acceptance() {
        #expect(Counters.shouldAccept(deltaE: -1, temperature: 0))
        #expect(Counters.shouldAccept(deltaE: 0, temperature: 1))  // exp(0) = 1 > any draw
        #expect(!Counters.shouldAccept(deltaE: 1, temperature: 0))
        #expect(!Counters.shouldAccept(deltaE: 1e6, temperature: 1e-6))
    }

    @Test func independentDeltasDontConflict() {
        let state = Counters(values: Array(repeating: 0, count: 50))
        let batch = state.generateIndependentDeltas(10)
        #expect(batch.count <= 10)
        #expect(Set(batch.map(\.index)).count == batch.count)
    }

    @Test func optimizeReducesEnergy() {
        var state = Counters(values: [20, -15, 30, -25, 10])
        let start = state.energy
        state.optimize(targetEnergy: 0, maxIterations: 20_000)
        #expect(state.energy < start / 10)
    }

    @Test func optimizeParallelReducesEnergy() async {
        var state = Counters(values: (0 ..< 40).map { $0 % 2 == 0 ? 15 : -15 })
        let start = state.energy
        await state.optimizeParallel(targetEnergy: 0, maxIterations: 2_000, batchSize: 8)
        #expect(state.energy < start / 10)
    }
}
