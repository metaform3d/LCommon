/**
 * Symbolic expressions built from named variables with `+` and `*`.
 *
 * Expressions can be simplified and differentiated, and a linear model (each term a weight times at
 * most one source) can be compiled to an `Evaluator` that runs over plain arrays. `LinearModel` also
 * derives the models for backpropagation, which is how `SymbolicLayer` gets its gradients.
 */
public indirect enum Symbolic: Hashable, Sendable, CustomStringConvertible {
    case zero
    case one
    case variable(String)
    case sum([Symbolic])
    case product([Symbolic])

    public var isLeaf: Bool {
        switch self {
        case .sum, .product: false
        default: true
        }
    }

    private var sumTerms: [Symbolic] {
        if case .sum(let terms) = self { return terms }
        return [self]
    }

    private var productFactors: [Symbolic] {
        if case .product(let factors) = self { return factors }
        return [self]
    }

    /// Sum, flattening nested sums. No simplification is done.
    public static func + (lhs: Symbolic, rhs: Symbolic) -> Symbolic {
        .sum(lhs.sumTerms + rhs.sumTerms)
    }

    /// Product, flattening nested products. No simplification is done.
    public static func * (lhs: Symbolic, rhs: Symbolic) -> Symbolic {
        .product(lhs.productFactors + rhs.productFactors)
    }

    public static func += (lhs: inout Symbolic, rhs: Symbolic) { lhs = lhs + rhs }
    public static func *= (lhs: inout Symbolic, rhs: Symbolic) { lhs = lhs * rhs }

    /// Remove zero terms and unit factors, collapse a product containing zero, and unwrap single terms.
    public func simplified() -> Symbolic {
        switch self {
        case .zero, .one, .variable:
            return self
        case .sum(let sub):
            let terms = sub.flatMap { $0.simplified().sumTerms }.filter { $0 != .zero }
            switch terms.count {
            case 0: return .zero
            case 1: return terms[0]
            default: return .sum(terms)
            }
        case .product(let sub):
            var factors: [Symbolic] = []
            for s in sub {
                let simp = s.simplified()
                if simp == .zero { return .zero }
                if simp != .one { factors.append(contentsOf: simp.productFactors) }
            }
            switch factors.count {
            case 0: return .one
            case 1: return factors[0]
            default: return .product(factors)
            }
        }
    }

    /// Partial derivative with respect to the named variable, using the product rule. The result is simplified.
    public func partialDerivative(_ name: String) -> Symbolic {
        switch self {
        case .zero, .one:
            return .zero
        case .variable(let symbol):
            return symbol == name ? .one : .zero
        case .sum(let sub):
            return Symbolic.sum(sub.map { $0.partialDerivative(name) }).simplified()
        case .product(let sub):
            var terms: [Symbolic] = []
            for (i, factor) in sub.enumerated() {
                let d = factor.partialDerivative(name)
                if d == .zero { continue }
                var factors = sub
                factors[i] = d
                terms.append(.product(factors))
            }
            return Symbolic.sum(terms).simplified()
        }
    }

    /// The expression expanded to a sum of monomials, each a list of variable names (empty for the constant 1).
    public func monomials() -> [[String]] {
        switch self {
        case .zero:
            return []
        case .one:
            return [[]]
        case .variable(let symbol):
            return [[symbol]]
        case .sum(let sub):
            return sub.flatMap { $0.monomials() }
        case .product(let sub):
            var result: [[String]] = [[]]
            for factor in sub {
                let fm = factor.monomials()
                result = result.flatMap { lhs in fm.map { lhs + $0 } }
            }
            return result
        }
    }

    /// Every variable name in the expression.
    public var symbolNames: Set<String> {
        switch self {
        case .zero, .one: []
        case .variable(let symbol): [symbol]
        case .sum(let sub), .product(let sub): sub.reduce(into: Set<String>()) { $0.formUnion($1.symbolNames) }
        }
    }

    public var description: String {
        switch self {
        case .zero: "0"
        case .one: "1"
        case .variable(let symbol): symbol
        case .sum(let sub): sub.map(\.description).joined(separator: "+")
        case .product(let sub):
            sub.map { s in
                if case .sum = s { "(\(s))" } else { s.description }
            }.joined(separator: "*")
        }
    }

    public static func elementwiseProduct(_ a: [Symbolic], _ b: [Symbolic]) -> [Symbolic] {
        precondition(a.count == b.count, "elementwiseProduct needs equal lengths")
        return zip(a, b).map { $0 * $1 }
    }

    public static func dotProduct(_ a: [Symbolic], _ b: [Symbolic]) -> Symbolic {
        Symbolic.sum(elementwiseProduct(a, b)).simplified()
    }
}

// MARK: - Named vectors and matrices

extension Symbolic {
    /// A vector of variables named `base(1)`, `base(2)`, ...
    public struct Vector: Sendable {
        public let base: String
        public let count: Int

        public init(_ base: String, count: Int) {
            self.base = base
            self.count = count
        }

        public subscript(index: Int) -> Symbolic {
            precondition(index >= 0 && index < count, "index out of range")
            return .variable("\(base)(\(index + 1))")
        }

        public var names: [String] { (0 ..< count).map { "\(base)(\($0 + 1))" } }
        public var elements: [Symbolic] { (0 ..< count).map { self[$0] } }
    }

    /// A matrix of variables named `base(row,column)`, one-based.
    public struct Matrix: Sendable {
        public let base: String
        public let width: Int
        public let height: Int

        public init(_ base: String, width: Int, height: Int) {
            self.base = base
            self.width = width
            self.height = height
        }

        public subscript(x: Int, y: Int) -> Symbolic {
            precondition(x >= 0 && x < width && y >= 0 && y < height, "index out of range")
            return .variable("\(base)(\(y + 1),\(x + 1))")
        }

        /// Names in row order.
        public var names: [String] {
            (0 ..< height).flatMap { y in (0 ..< width).map { x in "\(base)(\(y + 1),\(x + 1))" } }
        }
    }
}

// MARK: - Evaluator

extension Symbolic {
    /**
     * A compiled set of expressions. Each result is a sum of terms, and each term is a product of at most
     * one weight and at most one source: `result[r] = Σ weight[w] * source[s]`.
     */
    public struct Evaluator: Sendable {
        public let sourceNames: [String]
        public let weightNames: [String]
        public let resultNames: [String]

        private struct Term: Sendable {
            var result: Int
            var weight: Int     // -1 for none
            var source: Int     // -1 for none
        }

        private let terms: [Term]

        /**
         * Compile `expressions`, given as (result name, expression) pairs. Every variable must be one of
         * `sources` or `weights`, and every result name one of `results`.
         */
        public init(expressions: [(name: String, expression: Symbolic)],
                    sources: [String], weights: [String], results: [String]) {
            func indexMap(_ names: [String], _ kind: String) -> [String: Int] {
                var map: [String: Int] = [:]
                for (i, n) in names.enumerated() {
                    precondition(map[n] == nil, "duplicate \(kind) name \(n)")
                    map[n] = i
                }
                return map
            }
            let sourceMap = indexMap(sources, "source")
            let weightMap = indexMap(weights, "weight")
            let resultMap = indexMap(results, "result")
            precondition(Set(sources).isDisjoint(with: weights), "a name can't be both source and weight")

            var terms: [Term] = []
            for (name, expression) in expressions {
                guard let r = resultMap[name] else { preconditionFailure("unknown result \(name)") }
                for monomial in expression.monomials() {
                    var term = Term(result: r, weight: -1, source: -1)
                    for symbol in monomial {
                        if let w = weightMap[symbol] {
                            precondition(term.weight == -1, "term in \(name) has more than one weight")
                            term.weight = w
                        } else if let s = sourceMap[symbol] {
                            precondition(term.source == -1, "term in \(name) has more than one source")
                            term.source = s
                        } else {
                            preconditionFailure("unknown symbol \(symbol) in \(name)")
                        }
                    }
                    terms.append(term)
                }
            }
            self.sourceNames = sources
            self.weightNames = weights
            self.resultNames = results
            self.terms = terms
        }

        /// Evaluate into `result`, which must have `resultNames.count` elements. Results with no terms are
        /// set to zero, or left alone when `accumulate` is true, in which case every result is added to.
        public func evaluate(sources: [Float], weights: [Float], into result: inout [Float], accumulate: Bool = false) {
            precondition(sources.count == sourceNames.count, "expected \(sourceNames.count) sources")
            precondition(weights.count == weightNames.count, "expected \(weightNames.count) weights")
            precondition(result.count == resultNames.count, "expected \(resultNames.count) results")
            if !accumulate {
                for i in result.indices { result[i] = 0 }
            }
            sources.withUnsafeBufferPointer { src in
                weights.withUnsafeBufferPointer { wts in
                    result.withUnsafeMutableBufferPointer { res in
                        for t in terms {
                            let w: Float = t.weight >= 0 ? wts[t.weight] : 1
                            let s: Float = t.source >= 0 ? src[t.source] : 1
                            res[t.result] += w * s
                        }
                    }
                }
            }
        }

        public func evaluate(sources: [Float], weights: [Float]) -> [Float] {
            var result = [Float](repeating: 0, count: resultNames.count)
            evaluate(sources: sources, weights: weights, into: &result)
            return result
        }
    }
}

// MARK: - Linear models

extension Symbolic {
    /**
     * Named outputs, each an expression over the named inputs and some parameters. Any symbol that is not
     * an input is a parameter.
     */
    public struct LinearModel: Sendable, CustomStringConvertible {
        public var inputs: [String]
        public var outputs: [(name: String, expression: Symbolic)]

        public init(inputs: [String], outputs: [(name: String, expression: Symbolic)] = []) {
            self.inputs = inputs
            self.outputs = outputs
        }

        public var outputNames: [String] { outputs.map(\.name) }

        /// Parameters in sorted order, which is the order `makeEvaluator` expects its weights in.
        public var parameterNames: [String] {
            var symbols = outputs.reduce(into: Set<String>()) { $0.formUnion($1.expression.symbolNames) }
            symbols.subtract(inputs)
            return symbols.sorted()
        }

        /// Names for the error gradient of each output, used as weights by the derivative models.
        public var gradientNames: [String] { outputNames.map { "dE/d\($0)" } }

        /// Inputs as sources, parameters as weights.
        public func makeEvaluator() -> Evaluator {
            Evaluator(expressions: outputs, sources: inputs, weights: parameterNames, results: outputNames)
        }

        /// dE/dp = Σ dy/dp * dE/dy for each name, built in one pass over the expanded outputs: each
        /// occurrence of p in a monomial contributes the rest of that monomial times dE/dy. Differentiating
        /// every output by every name instead takes time proportional to the fourth power of a dense layer's width.
        private func errorGradients(for names: [String]) -> [(name: String, expression: Symbolic)] {
            let wanted = Set(names)
            var terms: [String: [Symbolic]] = [:]
            for (output, gradient) in zip(outputs, gradientNames) {
                for monomial in output.expression.monomials() {
                    for (i, symbol) in monomial.enumerated() where wanted.contains(symbol) {
                        var factors = monomial.map { Symbolic.variable($0) }
                        factors[i] = .variable(gradient)
                        terms[symbol, default: []].append(.product(factors))
                    }
                }
            }
            return names.map { (name: $0, expression: Symbolic.sum(terms[$0] ?? []).simplified()) }
        }

        /// One output per parameter: dE/dp = Σ dy/dp * dE/dy. Inputs stay inputs; the gradients are its parameters.
        public func parameterDerivatives() -> LinearModel {
            LinearModel(inputs: inputs, outputs: errorGradients(for: parameterNames))
        }

        /// One output per input: dE/dx = Σ dy/dx * dE/dy. The parameters become its inputs.
        public func inputDerivatives() -> LinearModel {
            LinearModel(inputs: parameterNames, outputs: errorGradients(for: inputs))
        }

        public var description: String {
            (["in: " + inputs.joined(separator: ", ")] + outputs.map { "  \($0.name) = \($0.expression)" })
                .joined(separator: "\n")
        }

        /// A dense layer: `y(i) = b(i) + Σ w(i,j) * x(j)`.
        public static func fullyConnected(inputs inCount: Int, outputs outCount: Int) -> LinearModel {
            let x = Vector("x", count: inCount)
            let y = Vector("y", count: outCount)
            let b = Vector("b", count: outCount)
            let w = Matrix("w", width: inCount, height: outCount)
            var result = LinearModel(inputs: x.names)
            for i in 0 ..< outCount {
                var expression = b[i]
                for j in 0 ..< inCount {
                    expression += w[j, i] * x[j]
                }
                result.outputs.append((name: y.names[i], expression: expression))
            }
            return result
        }

        /// A 2D convolution with no padding, so the output is smaller than the input by the kernel size less one.
        public static func convolutionValid(kernelWidth: Int, kernelHeight: Int,
                                            inputWidth: Int, inputHeight: Int) -> LinearModel {
            let outWidth = inputWidth - kernelWidth + 1
            let outHeight = inputHeight - kernelHeight + 1
            precondition(outWidth > 0 && outHeight > 0, "kernel larger than input")
            let k = Matrix("k", width: kernelWidth, height: kernelHeight)
            let x = Matrix("x", width: inputWidth, height: inputHeight)
            let y = Matrix("y", width: outWidth, height: outHeight)
            var result = LinearModel(inputs: x.names)
            for yy in 0 ..< outHeight {
                for yx in 0 ..< outWidth {
                    var expression = Symbolic.zero
                    for ky in 0 ..< kernelHeight {
                        for kx in 0 ..< kernelWidth {
                            expression += x[yx + kx, yy + ky] * k[kx, ky]
                        }
                    }
                    result.outputs.append((name: y.names[yy * outWidth + yx], expression: expression.simplified()))
                }
            }
            return result
        }
    }
}
