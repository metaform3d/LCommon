/**
 * A small feed-forward neural network. Layers are value types; the network can be trained by gradient
 * descent on batches of samples, or mutated for use in an evolutionary search.
 */
public protocol NeuralLayer: Sendable {
    /// Number of inputs, or nil if the layer takes any width (like an activation).
    var inputCount: Int? { get }
    /// Number of outputs, or nil if it matches the input width.
    var outputCount: Int? { get }
    /// Trainable parameters, in the layer's own order.
    var parameters: [Float] { get set }

    /// The forward pass for inference.
    func forward(_ input: [Float]) -> [Float]

    /**
     * The forward pass during training, for layers that behave differently then (such as dropout).
     * Returns the output and any per-sample state `backward` needs. The default calls `forward` and
     * returns no state.
     */
    func trainingForward(_ input: [Float], random: Random) -> (output: [Float], state: [Float])

    /**
     * Backpropagate through the layer. `input`, `output` and `state` are from the forward pass; `state`
     * is empty if it was `forward` rather than `trainingForward`. `outputGradient` is dE/d(output).
     * Add dE/d(parameter) to `parameterGradient` and return dE/d(input).
     */
    func backward(input: [Float], output: [Float], state: [Float], outputGradient: [Float],
                  parameterGradient: inout [Float]) -> [Float]

    /// Subtract `rate * gradient` from the parameters. The default goes through `parameters`.
    mutating func applyGradient(_ gradient: [Float], rate: Float)
}

extension NeuralLayer {
    public var parameterCount: Int { parameters.count }

    public func trainingForward(_ input: [Float], random: Random) -> (output: [Float], state: [Float]) {
        (forward(input), [])
    }

    /// Backpropagate after an inference-mode `forward`, with no state.
    public func backward(input: [Float], output: [Float], outputGradient: [Float],
                         parameterGradient: inout [Float]) -> [Float] {
        backward(input: input, output: output, state: [], outputGradient: outputGradient,
                 parameterGradient: &parameterGradient)
    }

    public mutating func applyGradient(_ gradient: [Float], rate: Float) {
        var params = parameters
        precondition(gradient.count == params.count, "gradient has the wrong size")
        for j in params.indices {
            params[j] -= rate * gradient[j]
        }
        parameters = params
    }
}

// MARK: - Layers

/// A layer whose outputs are a `Symbolic.LinearModel` of its inputs, such as a fully connected layer.
public struct SymbolicLayer: NeuralLayer {
    public let parameterNames: [String]
    public var parameters: [Float]
    private let forwardEval: Symbolic.Evaluator
    private let parameterGradientEval: Symbolic.Evaluator
    private let inputGradientEval: Symbolic.Evaluator

    /**
     * Compile the model and its derivative models. Parameters start uniform in ±`scale`, which defaults
     * to `sqrt(3 / inputs)` so each output starts with roughly unit variance.
     */
    public init(_ model: Symbolic.LinearModel, random: Random = Random(), scale: Float? = nil) {
        let params = model.parameterNames
        let gradients = model.gradientNames
        parameterNames = params
        forwardEval = model.makeEvaluator()
        parameterGradientEval = Symbolic.Evaluator(
            expressions: model.parameterDerivatives().outputs,
            sources: model.inputs, weights: gradients, results: params)
        inputGradientEval = Symbolic.Evaluator(
            expressions: model.inputDerivatives().outputs,
            sources: params, weights: gradients, results: model.inputs)
        let s = scale ?? maths.sqrt(3 / Float(max(model.inputs.count, 1)))
        parameters = params.map { _ in random.centered(s) }
    }

    /// A dense layer: each output is a bias plus a weighted sum of all inputs.
    public static func fullyConnected(_ inputs: Int, _ outputs: Int, random: Random = Random()) -> SymbolicLayer {
        SymbolicLayer(.fullyConnected(inputs: inputs, outputs: outputs), random: random)
    }

    public var inputCount: Int? { forwardEval.sourceNames.count }
    public var outputCount: Int? { forwardEval.resultNames.count }

    public func forward(_ input: [Float]) -> [Float] {
        forwardEval.evaluate(sources: input, weights: parameters)
    }

    public func backward(input: [Float], output: [Float], state: [Float], outputGradient: [Float],
                         parameterGradient: inout [Float]) -> [Float] {
        parameterGradientEval.evaluate(sources: input, weights: outputGradient,
                                       into: &parameterGradient, accumulate: true)
        return inputGradientEval.evaluate(sources: parameters, weights: outputGradient)
    }
}

/**
 * A fully connected layer stored as a weight matrix (outputs × inputs) and a bias vector:
 * `y = W x + b`. Computes the same function as `SymbolicLayer.fullyConnected`, much faster for
 * large layers. Parameters are ordered as the bias, then the weights in row-major order.
 */
public struct DenseLayer: NeuralLayer {
    public var weights: Matrix<Float>
    public var bias: [Float]

    public init(weights: Matrix<Float>, bias: [Float]) {
        precondition(bias.count == weights.rows, "bias needs one value per output")
        self.weights = weights.contiguous()
        self.bias = bias
    }

    /// Parameters start uniform in ±`scale`, which defaults to `sqrt(3 / inputs)`.
    public init(inputs: Int, outputs: Int, random: Random = Random(), scale: Float? = nil) {
        let s = scale ?? maths.sqrt(3 / Float(max(inputs, 1)))
        let bias = (0 ..< outputs).map { _ in random.centered(s) }
        self.init(weights: .random(rows: outputs, columns: inputs, scale: s, random: random), bias: bias)
    }

    public var inputCount: Int? { weights.columns }
    public var outputCount: Int? { weights.rows }

    public var parameters: [Float] {
        get { bias + weights.values }
        set {
            precondition(newValue.count == bias.count + weights.count, "expected \(bias.count + weights.count) parameters")
            bias = Array(newValue[0 ..< bias.count])
            weights = Matrix(rows: weights.rows, columns: weights.columns, values: Array(newValue[bias.count...]))
        }
    }

    public func forward(_ input: [Float]) -> [Float] {
        var y = weights * input
        for i in y.indices { y[i] += bias[i] }
        return y
    }

    public func backward(input: [Float], output: [Float], state: [Float], outputGradient: [Float],
                         parameterGradient: inout [Float]) -> [Float] {
        let n = bias.count, m = weights.columns
        precondition(parameterGradient.count == n + n * m, "parameterGradient has the wrong size")
        parameterGradient.withUnsafeMutableBufferPointer { pg in
            input.withUnsafeBufferPointer { x in
                for i in 0 ..< n {
                    let g = outputGradient[i]
                    pg[i] += g
                    Matrix<Float>.axpy(pg.baseAddress! + n + i * m, x.baseAddress!, g, m)
                }
            }
        }
        return weights.transposed() * outputGradient
    }

    public mutating func applyGradient(_ gradient: [Float], rate: Float) {
        let n = bias.count
        precondition(gradient.count == n + weights.count, "gradient has the wrong size")
        for i in 0 ..< n { bias[i] -= rate * gradient[i] }
        weights.storage.withUnsafeMutableBufferPointer { w in
            for k in w.indices { w[k] -= rate * gradient[n + k] }
        }
    }
}

/// An elementwise activation function.
public struct ActivationLayer: NeuralLayer {
    public enum Function: Sendable {
        case tanh
        case sigmoid
        case relu

        public func value(_ x: Float) -> Float {
            switch self {
            case .tanh:
                // written so large |x| doesn't overflow
                let e = maths.exp(-2 * abs(x))
                let t = (1 - e) / (1 + e)
                return x < 0 ? -t : t
            case .sigmoid:
                return 1 / (1 + maths.exp(-x))
            case .relu:
                return max(x, 0)
            }
        }

        public func derivative(_ x: Float) -> Float {
            switch self {
            case .tanh:
                let t = value(x)
                return 1 - t * t
            case .sigmoid:
                let s = value(x)
                return s * (1 - s)
            case .relu:
                return x > 0 ? 1 : 0
            }
        }
    }

    public let function: Function

    public init(_ function: Function) {
        self.function = function
    }

    public var inputCount: Int? { nil }
    public var outputCount: Int? { nil }
    public var parameters: [Float] {
        get { [] }
        set { precondition(newValue.isEmpty, "activation layers have no parameters") }
    }

    public func forward(_ input: [Float]) -> [Float] {
        input.map(function.value)
    }

    public func backward(input: [Float], output: [Float], state: [Float], outputGradient: [Float],
                         parameterGradient: inout [Float]) -> [Float] {
        zip(input, outputGradient).map { function.derivative($0) * $1 }
    }
}

/**
 * Dropout: while training, each unit is zeroed with probability `rate` and the survivors are scaled by
 * `1 / (1 - rate)`, so the expected output equals the input. At inference it passes values through.
 * Discourages units from depending on each other, which reduces overfitting.
 */
public struct DropoutLayer: NeuralLayer {
    /// Fraction of units dropped on each training pass.
    public let rate: Float

    public init(rate: Float) {
        precondition(rate >= 0 && rate < 1, "dropout rate must be in 0..<1")
        self.rate = rate
    }

    public var inputCount: Int? { nil }
    public var outputCount: Int? { nil }
    public var parameters: [Float] {
        get { [] }
        set { precondition(newValue.isEmpty, "dropout layers have no parameters") }
    }

    public func forward(_ input: [Float]) -> [Float] { input }

    /// The state is the mask: 0 for a dropped unit, `1 / (1 - rate)` for a kept one.
    public func trainingForward(_ input: [Float], random: Random) -> (output: [Float], state: [Float]) {
        let scale = 1 / (1 - rate)
        let mask = input.map { _ in random.uniform() < rate ? 0 : scale }
        return (zip(input, mask).map(*), mask)
    }

    public func backward(input: [Float], output: [Float], state: [Float], outputGradient: [Float],
                         parameterGradient: inout [Float]) -> [Float] {
        guard !state.isEmpty else { return outputGradient }
        precondition(state.count == outputGradient.count, "dropout mask has the wrong size")
        return zip(outputGradient, state).map(*)
    }
}

// MARK: - Network

/// One input and the output the network should produce for it.
public struct TrainingSample: Sendable {
    public var input: [Float]
    public var target: [Float]

    public init(input: [Float], target: [Float]) {
        self.input = input
        self.target = target
    }
}

public struct NeuralNetwork: Sendable {
    public private(set) var layers: [any NeuralLayer]

    public init(layers: [any NeuralLayer] = []) {
        self.layers = []
        for layer in layers {
            add(layer)
        }
    }

    /// Append a layer. Its input width must match the network's current output width, where both are known.
    public mutating func add(_ layer: any NeuralLayer) {
        if let out = outputCount, let inp = layer.inputCount {
            precondition(out == inp, "layer takes \(inp) inputs but the network produces \(out)")
        }
        layers.append(layer)
    }

    public var inputCount: Int? { layers.lazy.compactMap(\.inputCount).first }
    public var outputCount: Int? { layers.reversed().lazy.compactMap { $0.outputCount ?? $0.inputCount }.first }
    public var parameterCount: Int { layers.reduce(0) { $0 + $1.parameterCount } }

    /// All parameters, layer by layer.
    public var parameters: [Float] {
        get { layers.flatMap(\.parameters) }
        set {
            precondition(newValue.count == parameterCount, "expected \(parameterCount) parameters")
            var start = 0
            for i in layers.indices {
                let n = layers[i].parameterCount
                layers[i].parameters = Array(newValue[start ..< start + n])
                start += n
            }
        }
    }

    public func evaluate(_ input: [Float]) -> [Float] {
        layers.reduce(input) { $1.forward($0) }
    }

    /// Mean squared error over all samples and outputs.
    public func loss(on samples: [TrainingSample]) -> Float {
        guard !samples.isEmpty else { return 0 }
        var total: Float = 0
        var count = 0
        for sample in samples {
            let y = evaluate(sample.input)
            precondition(y.count == sample.target.count, "target has the wrong width")
            for (a, t) in zip(y, sample.target) {
                total += (a - t) * (a - t)
            }
            count += y.count
        }
        return total / Float(count)
    }

    /**
     * The mean squared error over `batch` and its gradient with respect to each layer's parameters.
     * With a `random` source the layers run in training mode (dropout active), and the loss is the
     * training loss; without one they run as at inference, which is deterministic.
     */
    public func gradient(for batch: [TrainingSample], random: Random? = nil) -> (loss: Float, gradients: [[Float]]) {
        var gradients = layers.map { [Float](repeating: 0, count: $0.parameterCount) }
        guard !batch.isEmpty else { return (0, gradients) }
        let outputs = Float(batch.count * batch[0].target.count)
        var total: Float = 0

        for sample in batch {
            // forward, keeping each layer's input and state
            var activations = [sample.input]
            var states: [[Float]] = []
            activations.reserveCapacity(layers.count + 1)
            states.reserveCapacity(layers.count)
            for layer in layers {
                if let random {
                    let (output, state) = layer.trainingForward(activations.last!, random: random)
                    activations.append(output)
                    states.append(state)
                } else {
                    activations.append(layer.forward(activations.last!))
                    states.append([])
                }
            }
            let y = activations.last!
            precondition(y.count == sample.target.count, "target has the wrong width")

            // E = Σ (y - t)² / outputs, so dE/dy = 2 (y - t) / outputs
            var grad = zip(y, sample.target).map { a, t in
                total += (a - t) * (a - t)
                return 2 * (a - t) / outputs
            }
            for i in layers.indices.reversed() {
                grad = layers[i].backward(input: activations[i], output: activations[i + 1], state: states[i],
                                          outputGradient: grad, parameterGradient: &gradients[i])
            }
        }
        return (total / outputs, gradients)
    }

    /**
     * One step of gradient descent on `batch`, with layers in training mode. Returns the training loss
     * before the step.
     */
    @discardableResult
    public mutating func train(batch: [TrainingSample], rate: Float, random: Random = Random()) -> Float {
        let (loss, gradients) = gradient(for: batch, random: random)
        for i in layers.indices where !gradients[i].isEmpty {
            layers[i].applyGradient(gradients[i], rate: rate)
        }
        return loss
    }

    /**
     * Train for some number of passes over `samples`, shuffled into batches of `batchSize` each epoch.
     * Returns the mean batch training loss of the last epoch.
     */
    @discardableResult
    public mutating func train(samples: [TrainingSample], epochs: Int, batchSize: Int = 32,
                               rate: Float, random: Random = Random()) -> Float {
        precondition(batchSize > 0, "batchSize must be positive")
        var lastLoss: Float = 0
        for _ in 0 ..< epochs {
            let order = batchSize >= samples.count ? samples : random.shuffled(from: samples)
            var total: Float = 0
            var batches = 0
            var start = 0
            while start < order.count {
                let end = min(start + batchSize, order.count)
                total += train(batch: Array(order[start ..< end]), rate: rate, random: random)
                batches += 1
                start = end
            }
            lastLoss = batches > 0 ? total / Float(batches) : 0
        }
        return lastLoss
    }

    /**
     * A copy with some parameters of one randomly chosen layer perturbed. On average `rate` of that
     * layer's parameters change, and always at least one: each is reset to uniform in ±1 (10%),
     * nudged by up to ±`rate` (40%), or scaled by up to ±`rate` (50%).
     */
    public func mutated(rate: Float, random: Random = Random()) -> NeuralNetwork {
        var copy = self
        let candidates = layers.indices.filter { layers[$0].parameterCount > 0 }
        guard let index = random.choice(from: candidates) else { return copy }
        var params = copy.layers[index].parameters
        let count = max(random.poisson(lambda: rate * Float(params.count)), 1)
        for _ in 0 ..< count {
            let k = random.integer(params.count)
            let p = random.uniform()
            if p < 0.1 {
                params[k] = random.centered()
            } else if p < 0.5 {
                params[k] += random.centered(rate)
            } else {
                params[k] *= 1 - random.centered(rate)
            }
        }
        copy.layers[index].parameters = params
        return copy
    }
}
