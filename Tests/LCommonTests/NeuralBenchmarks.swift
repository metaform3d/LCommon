import Testing
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif
@testable import LCommon

/// Timing comparisons, off by default. Run with: LCOMMON_BENCH=1 swift test -c release --filter NeuralBenchmarks
@Suite(.enabled(if: benchmarksEnabled)) struct NeuralBenchmarks {
    static func seconds(_ d: Duration) -> Double {
        Double(d.components.seconds) + Double(d.components.attoseconds) * 1e-18
    }

    static func time(_ body: () -> Void) -> Double {
        let clock = ContinuousClock()
        return seconds(clock.measure(body))
    }

    /// Mean seconds per call, repeating until at least `minimum` seconds have passed.
    static func perCall(minimum: Double = 0.3, _ body: () -> Void) -> Double {
        body()  // warm up
        var calls = 0
        var total = 0.0
        while total < minimum {
            total += time(body)
            calls += 1
        }
        return total / Double(calls)
    }

    static func format(_ t: Double) -> String {
        let (value, unit) = t >= 1 ? (t, "s") : t >= 1e-3 ? (t * 1e3, "ms") : (t * 1e6, "µs")
        let rounded = Double(Int(value * 10 + 0.5)) / 10
        return "\(rounded) \(unit)"
    }

    struct Timing {
        var build: Double
        var forward: Double
        var backward: Double
    }

    static func measure(_ makeLayer: () -> any NeuralLayer, size: Int) -> Timing {
        var layer: (any NeuralLayer)? = nil
        let build = time { layer = makeLayer() }
        let l = layer!
        let random = Random(seed: 2)
        let x = (0 ..< size).map { _ in random.centered() }
        let g = (0 ..< size).map { _ in random.centered() }
        let y = l.forward(x)
        var pg = [Float](repeating: 0, count: l.parameterCount)
        let forward = perCall { _ = l.forward(x) }
        let backward = perCall { _ = l.backward(input: x, output: y, outputGradient: g, parameterGradient: &pg) }
        return Timing(build: build, forward: forward, backward: backward)
    }

    @Test func fullyConnectedLayers() {
        print("BENCH | size | layer | build | forward | backward | forward ratio | backward ratio |")
        for n in [16, 64, 256, 512, 1024] {
            let d = Self.measure({ DenseLayer(inputs: n, outputs: n, random: Random(seed: 1)) }, size: n)
            print("BENCH | \(n) | dense | \(Self.format(d.build)) | \(Self.format(d.forward)) | \(Self.format(d.backward)) | | |")
            let s = Self.measure({ SymbolicLayer.fullyConnected(n, n, random: Random(seed: 1)) }, size: n)
            let fr = Double(Int(s.forward / d.forward * 10 + 0.5)) / 10
            let br = Double(Int(s.backward / d.backward * 10 + 0.5)) / 10
            print("BENCH | \(n) | symbolic | \(Self.format(s.build)) | \(Self.format(s.forward)) | \(Self.format(s.backward)) | \(fr)× | \(br)× |")
        }
    }
}

private let benchmarksEnabled = getenv("LCOMMON_BENCH") != nil
