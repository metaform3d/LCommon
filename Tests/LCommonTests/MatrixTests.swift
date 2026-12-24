import Testing
@testable import LCommon

@Suite struct MatrixTests {
    let a = MatrixF([[1, 2, 3],
                     [4, 5, 6]])
    let b = MatrixF([[1, 2],
                     [3, 4],
                     [5, 6]])

    @Test func basics() {
        #expect(a.rows == 2 && a.columns == 3)
        #expect(a[1, 2] == 6)
        #expect(a.row(1) == [4, 5, 6])
        #expect(a.column(0) == [1, 4])
        #expect(MatrixF.identity(2) == MatrixF([[1, 0], [0, 1]]))
        #expect(MatrixF.oneHot(size: 3, index: 1).values == [0, 1, 0])
        #expect(MatrixF.column([1, 2]).rows == 2)
        #expect(MatrixF.row([1, 2]).columns == 2)
    }

    @Test func transposeIsAView() {
        let t = a.transposed()
        #expect(t.rows == 3 && t.columns == 2)
        #expect(t == MatrixF([[1, 4], [2, 5], [3, 6]]))
        #expect(t[2, 1] == 6)
        #expect(t.transposed() == a)
        #expect(t.values == [1, 4, 2, 5, 3, 6])
        #expect(t.contiguous() == t)

        // writing to the view doesn't affect the original
        var w = t
        w[0, 1] = 40
        #expect(w[0, 1] == 40)
        #expect(a[1, 0] == 4)
    }

    @Test func elementwise() {
        #expect(a + a == a * 2)
        #expect(a - a == MatrixF(rows: 2, columns: 3))
        #expect(-a == a * -1)
        #expect(a.elementwiseProduct(a) == MatrixF([[1, 4, 9], [16, 25, 36]]))
        // mixed layouts
        #expect(a + b.transposed() == MatrixF([[2, 5, 8], [6, 9, 12]]))
    }

    @Test func products() {
        let ab = MatrixF([[22, 28],
                          [49, 64]])
        #expect(a * b == ab)
        // every combination of transposed storage gives the same answer
        let at = MatrixF([[1, 4], [2, 5], [3, 6]]).transposed()
        let bt = MatrixF([[1, 3, 5], [2, 4, 6]]).transposed()
        #expect(at * b == ab)
        #expect(a * bt == ab)
        #expect(at * bt == ab)
        #expect((a * b).transposed() == b.transposed() * a.transposed())
        #expect(a * MatrixF.identity(3) == a)
    }

    /// Sizes that aren't multiples of the SIMD width, checked against plain loops.
    @Test(arguments: [(37, 29, 23), (1, 40, 17), (16, 16, 16), (9, 7, 33)])
    func largeProductsMatchNaive(_ size: (Int, Int, Int)) {
        let (m, k, n) = size
        let random = Random(seed: 4)
        let a = MatrixD.random(rows: m, columns: k, random: random)
        let b = MatrixD.random(rows: k, columns: n, random: random)
        var naive = MatrixD(rows: m, columns: n)
        for i in 0 ..< m {
            for j in 0 ..< n {
                naive[i, j] = (0 ..< k).reduce(0) { $0 + a[i, $1] * b[$1, j] }
            }
        }
        func close(_ x: MatrixD, _ y: MatrixD) -> Bool {
            zip(x.values, y.values).allSatisfy { abs($0 - $1) < 1e-12 }
        }
        #expect(close(a * b, naive))
        #expect(close(a * b.transposed().contiguous().transposed(), naive))
        #expect(close(a.transposed().contiguous().transposed() * b, naive))

        let v = (0 ..< k).map { _ in Double(random.centered()) }
        let av = a * v
        let at = a.transposed().contiguous().transposed()
        for i in 0 ..< m {
            let expected = (0 ..< k).reduce(0) { $0 + a[i, $1] * v[$1] }
            #expect(abs(av[i] - expected) < 1e-12)
            #expect(abs((at * v)[i] - expected) < 1e-12)
        }

        let u = (0 ..< m).map { _ in Double(random.centered()) }
        var outer = a
        outer.addOuterProduct(u, v, scale: 0.5)
        for i in 0 ..< m {
            for j in 0 ..< k {
                #expect(abs(outer[i, j] - (a[i, j] + 0.5 * u[i] * v[j])) < 1e-12)
            }
        }
    }

    @Test func matrixVector() {
        #expect(a * [1, 0, -1] == [-2, -2])
        #expect(a.transposed() * [1, 1] == [5, 7, 9])
    }

    @Test func outerProduct() {
        var m = MatrixF(rows: 2, columns: 3)
        m.addOuterProduct([1, 2], [1, 10, 100])
        #expect(m == MatrixF([[1, 10, 100], [2, 20, 200]]))
        var t = MatrixF(rows: 3, columns: 2).transposed()
        t.addOuterProduct([1, 2], [1, 10, 100], scale: 2)
        #expect(t == m * 2)
    }

    @Test func mutation() {
        let random = Random(seed: 5)
        let m = MatrixF.random(rows: 10, columns: 10, random: random)
        let child = m.mutated(rate: 0.05, random: random)
        let changed = zip(m.values, child.values).filter { $0 != $1 }.count
        #expect(changed >= 1 && changed < 20)
    }

    @Test func description() {
        #expect(MatrixF([[1, -2], [10, 3]]).description == "|  1.0 -2.0 |\n| 10.0  3.0 |")
    }
}

@Suite struct DenseLayerTests {
    /// Copy a dense layer's parameters into the order a symbolic fully connected layer uses.
    static func symbolicParameters(from dense: DenseLayer, names: [String]) -> [Float] {
        names.map { name in
            let inside = name.dropFirst(2).dropLast()
            let indices = inside.split(separator: ",").map { Int($0)! - 1 }
            return name.hasPrefix("b") ? dense.bias[indices[0]] : dense.weights[indices[0], indices[1]]
        }
    }

    @Test func matchesSymbolicLayer() {
        let random = Random(seed: 9)
        let dense = DenseLayer(inputs: 12, outputs: 5, random: random)
        var symbolic = SymbolicLayer.fullyConnected(12, 5, random: random)
        symbolic.parameters = Self.symbolicParameters(from: dense, names: symbolic.parameterNames)

        let x = (0 ..< 12).map { _ in random.centered() }
        let g = (0 ..< 5).map { _ in random.centered() }
        let yd = dense.forward(x), ys = symbolic.forward(x)
        for (a, b) in zip(yd, ys) { #expect(abs(a - b) < 1e-5) }

        var pgd = [Float](repeating: 0, count: dense.parameterCount)
        var pgs = [Float](repeating: 0, count: symbolic.parameterCount)
        let gxd = dense.backward(input: x, output: yd, outputGradient: g, parameterGradient: &pgd)
        let gxs = symbolic.backward(input: x, output: ys, outputGradient: g, parameterGradient: &pgs)
        for (a, b) in zip(gxd, gxs) { #expect(abs(a - b) < 1e-5) }

        // parameter gradients line up once reordered the same way
        var gradLayer = dense
        gradLayer.parameters = pgd
        let reordered = Self.symbolicParameters(from: gradLayer, names: symbolic.parameterNames)
        for (a, b) in zip(reordered, pgs) { #expect(abs(a - b) < 1e-5) }
    }

    @Test func parametersRoundTrip() {
        var layer = DenseLayer(inputs: 3, outputs: 2, random: Random(seed: 1))
        let p: [Float] = [1, 2, 3, 4, 5, 6, 7, 8]
        layer.parameters = p
        #expect(layer.bias == [1, 2])
        #expect(layer.weights == MatrixF([[3, 4, 5], [6, 7, 8]]))
        #expect(layer.parameters == p)
    }

    @Test func learnsXOR() {
        let random = Random(seed: 1)
        var net = NeuralNetwork(layers: [
            DenseLayer(inputs: 2, outputs: 4, random: random),
            ActivationLayer(.tanh),
            DenseLayer(inputs: 4, outputs: 1, random: random),
        ])
        let loss = net.train(samples: NeuralTests.xor, epochs: 2000, batchSize: 4, rate: 0.2, random: random)
        #expect(loss < 0.01)
    }
}
