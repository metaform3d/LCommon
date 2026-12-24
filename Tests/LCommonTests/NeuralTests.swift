import Testing
@testable import LCommon

@Suite struct SymbolicTests {
    let x = Symbolic.variable("x")
    let y = Symbolic.variable("y")
    let w = Symbolic.variable("w")

    @Test func simplification() {
        #expect((x * .one + .zero).simplified() == x)
        #expect((x * .zero + y).simplified() == y)
        #expect((Symbolic.zero + .zero).simplified() == .zero)
        #expect((Symbolic.one * .one).simplified() == .one)
        #expect((x + y).description == "x+y")
        #expect(((x + y) * w).description == "(x+y)*w")
    }

    @Test func derivatives() {
        let e = w * x + y
        #expect(e.partialDerivative("x") == w)
        #expect(e.partialDerivative("y") == .one)
        #expect(e.partialDerivative("z") == .zero)
        // product rule
        #expect((x * x).partialDerivative("x") == .sum([x, x]))
    }

    @Test func monomialsExpand() {
        let e = (x + .one) * (w + y)
        #expect(e.monomials() == [["x", "w"], ["x", "y"], ["w"], ["y"]])
    }

    @Test func fullyConnectedModel() {
        let m = Symbolic.LinearModel.fullyConnected(inputs: 2, outputs: 1)
        #expect(m.inputs == ["x(1)", "x(2)"])
        #expect(m.outputNames == ["y(1)"])
        #expect(m.parameterNames == ["b(1)", "w(1,1)", "w(1,2)"])

        let eval = m.makeEvaluator()
        let out = eval.evaluate(sources: [2, 3], weights: [10, 100, 1000])
        #expect(out == [10 + 200 + 3000])
    }

    @Test func derivativeModels() {
        let m = Symbolic.LinearModel.fullyConnected(inputs: 2, outputs: 2)
        let pd = m.parameterDerivatives()
        let dw = pd.outputs.first { $0.name == "w(2,1)" }!.expression
        #expect(dw.symbolNames == ["x(1)", "dE/dy(2)"])
        let db = pd.outputs.first { $0.name == "b(1)" }!.expression
        #expect(db == .variable("dE/dy(1)"))

        let id = m.inputDerivatives()
        let dx = id.outputs.first { $0.name == "x(1)" }!.expression
        #expect(dx.symbolNames == ["w(1,1)", "w(2,1)", "dE/dy(1)", "dE/dy(2)"])
    }

    @Test func convolution() {
        let m = Symbolic.LinearModel.convolutionValid(kernelWidth: 2, kernelHeight: 1, inputWidth: 3, inputHeight: 1)
        #expect(m.outputNames == ["y(1,1)", "y(1,2)"])
        let eval = m.makeEvaluator()
        #expect(eval.weightNames == ["k(1,1)", "k(1,2)"])
        // kernel [1, -1] gives differences of neighbours
        #expect(eval.evaluate(sources: [1, 4, 9], weights: [1, -1]) == [-3, -5])
    }

    @Test func accumulate() {
        let eval = Symbolic.LinearModel.fullyConnected(inputs: 1, outputs: 1).makeEvaluator()
        var result: [Float] = [5]
        eval.evaluate(sources: [2], weights: [1, 3], into: &result, accumulate: true)
        #expect(result == [12])
    }
}

@Suite struct NeuralTests {
    static let xor: [TrainingSample] = [
        .init(input: [0, 0], target: [0]),
        .init(input: [0, 1], target: [1]),
        .init(input: [1, 0], target: [1]),
        .init(input: [1, 1], target: [0]),
    ]

    @Test func shape() {
        let random = Random(seed: 1)
        let net = NeuralNetwork(layers: [
            SymbolicLayer.fullyConnected(2, 3, random: random),
            ActivationLayer(.tanh),
            SymbolicLayer.fullyConnected(3, 1, random: random),
        ])
        #expect(net.inputCount == 2)
        #expect(net.outputCount == 1)
        #expect(net.parameterCount == 9 + 4)
        #expect(net.evaluate([0.5, -0.5]).count == 1)
    }

    @Test func activations() {
        let tanh = ActivationLayer.Function.tanh
        #expect(abs(tanh.value(0.5) - 0.46211716) < 1e-6)
        #expect(tanh.value(100) == 1)
        #expect(tanh.value(-100) == -1)
        let sigmoid = ActivationLayer.Function.sigmoid
        #expect(sigmoid.value(0) == 0.5)
        #expect(sigmoid.derivative(0) == 0.25)
    }

    /// Backpropagated gradients should match finite differences of the loss.
    @Test(arguments: [ActivationLayer.Function.tanh, .sigmoid])
    func gradientMatchesNumeric(_ function: ActivationLayer.Function) {
        let random = Random(seed: 7)
        let net = NeuralNetwork(layers: [
            SymbolicLayer.fullyConnected(3, 4, random: random),
            ActivationLayer(function),
            SymbolicLayer.fullyConnected(4, 2, random: random),
        ])
        let batch = (0 ..< 5).map { _ in
            TrainingSample(input: (0 ..< 3).map { _ in random.centered() },
                           target: (0 ..< 2).map { _ in random.centered() })
        }
        let (loss, gradients) = net.gradient(for: batch)
        #expect(abs(loss - net.loss(on: batch)) < 1e-5)

        let analytic = gradients.flatMap { $0 }
        let params = net.parameters
        let eps: Float = 1e-2
        for i in params.indices {
            var plus = net, minus = net
            var p = params
            p[i] += eps
            plus.parameters = p
            p[i] -= 2 * eps
            minus.parameters = p
            let numeric = (plus.loss(on: batch) - minus.loss(on: batch)) / (2 * eps)
            #expect(abs(numeric - analytic[i]) < 2e-3, "parameter \(i): \(numeric) vs \(analytic[i])")
        }
    }

    @Test func trainingReducesLoss() {
        let random = Random(seed: 3)
        var net = NeuralNetwork(layers: [SymbolicLayer.fullyConnected(1, 1, random: random)])
        let samples = stride(from: Float(-1), through: 1, by: 0.25).map {
            TrainingSample(input: [$0], target: [3 * $0 - 1])
        }
        let before = net.loss(on: samples)
        net.train(samples: samples, epochs: 200, batchSize: 4, rate: 0.1, random: random)
        #expect(net.loss(on: samples) < before * 1e-3)
        // learned y = 3x - 1; parameters are [b, w]
        let p = net.parameters
        #expect(abs(p[0] + 1) < 0.01)
        #expect(abs(p[1] - 3) < 0.01)
    }

    @Test(arguments: [UInt64(1), 2, 3, 4, 5])
    func learnsXOR(seed: UInt64) {
        let random = Random(seed: seed)
        var net = NeuralNetwork(layers: [
            SymbolicLayer.fullyConnected(2, 4, random: random),
            ActivationLayer(.tanh),
            SymbolicLayer.fullyConnected(4, 1, random: random),
        ])
        let loss = net.train(samples: Self.xor, epochs: 2000, batchSize: 4, rate: 0.2, random: random)
        #expect(loss < 0.01)
        for sample in Self.xor {
            let out = net.evaluate(sample.input)[0]
            #expect(abs(out - sample.target[0]) < 0.2, "\(sample.input) -> \(out)")
        }
    }

    @Test func mutationChangesOneLayer() {
        let random = Random(seed: 11)
        let net = NeuralNetwork(layers: [
            SymbolicLayer.fullyConnected(2, 3, random: random),
            ActivationLayer(.tanh),
            SymbolicLayer.fullyConnected(3, 1, random: random),
        ])
        let child = net.mutated(rate: 0.1, random: random)
        let changed = net.layers.indices.filter { net.layers[$0].parameters != child.layers[$0].parameters }
        #expect(changed.count == 1)
    }
}

@Suite struct DropoutTests {
    @Test func inferencePassesThrough() {
        let layer = DropoutLayer(rate: 0.5)
        let x: [Float] = [1, -2, 0, 3]
        #expect(layer.forward(x) == x)
        var pg: [Float] = []
        #expect(layer.backward(input: x, output: x, outputGradient: [1, 2, 3, 4], parameterGradient: &pg) == [1, 2, 3, 4])
    }

    @Test func trainingDropsAndScales() {
        let layer = DropoutLayer(rate: 0.25)
        let x = [Float](repeating: 2, count: 10_000)
        let (y, mask) = layer.trainingForward(x, random: Random(seed: 3))
        let dropped = y.filter { $0 == 0 }.count
        #expect(abs(Float(dropped) / Float(x.count) - 0.25) < 0.02)
        // survivors scaled so the mean is preserved
        #expect(y.allSatisfy { $0 == 0 || abs($0 - 2 / 0.75) < 1e-5 })
        let mean = y.reduce(0, +) / Float(y.count)
        #expect(abs(mean - 2) < 0.05)
        #expect(zip(y, mask).allSatisfy { $0 == 2 * $1 })
    }

    /// The mask, not the output, decides the gradient, so a kept input of exactly zero still passes it.
    @Test func backwardUsesMask() {
        let layer = DropoutLayer(rate: 0.5)
        let x: [Float] = [0, 0, 1, 1]
        let mask: [Float] = [0, 2, 0, 2]
        let y = zip(x, mask).map(*)
        var pg: [Float] = []
        let g = layer.backward(input: x, output: y, state: mask, outputGradient: [1, 1, 1, 1], parameterGradient: &pg)
        #expect(g == [0, 2, 0, 2])
    }

    @Test func zeroRateIsIdentity() {
        let layer = DropoutLayer(rate: 0)
        let x: [Float] = [1, 2, 3]
        #expect(layer.trainingForward(x, random: Random(seed: 1)).output == x)
    }

    /// With a seeded random source the masks are fixed, so the training loss is a smooth function of the
    /// parameters and backprop should match its finite differences.
    @Test func gradientWithDropoutMatchesNumeric() {
        let random = Random(seed: 8)
        let net = NeuralNetwork(layers: [
            DenseLayer(inputs: 3, outputs: 6, random: random),
            ActivationLayer(.tanh),
            DropoutLayer(rate: 0.3),
            DenseLayer(inputs: 6, outputs: 2, random: random),
        ])
        let batch = (0 ..< 4).map { _ in
            TrainingSample(input: (0 ..< 3).map { _ in random.centered() },
                           target: (0 ..< 2).map { _ in random.centered() })
        }
        func trainingLoss(_ n: NeuralNetwork) -> Float { n.gradient(for: batch, random: Random(seed: 99)).loss }

        let analytic = net.gradient(for: batch, random: Random(seed: 99)).gradients.flatMap { $0 }
        // dropout really is active: training and inference gradients differ
        #expect(analytic != net.gradient(for: batch).gradients.flatMap { $0 })

        let params = net.parameters
        let eps: Float = 1e-2
        for i in params.indices {
            var plus = net, minus = net
            var p = params
            p[i] += eps
            plus.parameters = p
            p[i] -= 2 * eps
            minus.parameters = p
            let numeric = (trainingLoss(plus) - trainingLoss(minus)) / (2 * eps)
            #expect(abs(numeric - analytic[i]) < 2e-3, "parameter \(i): \(numeric) vs \(analytic[i])")
        }
    }

    @Test func trainsWithDropout() {
        let random = Random(seed: 2)
        var net = NeuralNetwork(layers: [
            DenseLayer(inputs: 2, outputs: 16, random: random),
            ActivationLayer(.tanh),
            DropoutLayer(rate: 0.1),
            DenseLayer(inputs: 16, outputs: 1, random: random),
        ])
        net.train(samples: NeuralTests.xor, epochs: 3000, batchSize: 4, rate: 0.1, random: random)
        // judged at inference, with dropout off
        #expect(net.loss(on: NeuralTests.xor) < 0.02)
        for sample in NeuralTests.xor {
            #expect(abs(net.evaluate(sample.input)[0] - sample.target[0]) < 0.25)
        }
    }
}
