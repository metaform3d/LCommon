
struct RunningAverage: Codable {

    private(set) var count: Int
    private(set) var mean: Double
    private var sumOfSquaredDifferences: Double

    var standardDeviation: Double {
        guard count > 1 else { return 0.0 }
        // Assume we're always looking at a random subset
        let variance = sumOfSquaredDifferences / Double(count - 1)
        return maths.sqrt(variance)
    }

    init(count: Int = 0, mean: Double = 0, sumOfSquaredDifferences: Double = 0) {
        self.count = count
        self.mean = mean
        self.sumOfSquaredDifferences = sumOfSquaredDifferences
    }

    init(count: Int, mean: Double, sampleStandardDeviation: Double) {
        self.count = count
        self.mean = mean

        if count > 1 {
            let variance = sampleStandardDeviation * sampleStandardDeviation
            self.sumOfSquaredDifferences = variance * Double(count - 1)
        } else {
            self.sumOfSquaredDifferences = 0.0
        }
    }

    init<S>(_ values: S) where S: Sequence, S.Element == Double {
        self.init()
        for value in values {
            self.addSample(value)
        }
    }

    mutating func addSample(_ newValue: Double) {
        count += 1

        let delta = newValue - mean
        mean += delta / Double(count)

        let delta2 = newValue - mean
        sumOfSquaredDifferences += delta * delta2
    }

    static func fromScratch<C>(_ values: C) -> RunningAverage
        where C: Collection, C.Element == Double
    {
        guard !values.isEmpty else {
            return .init()
        }

        let sum = values.reduce(0, +)
        let mean = sum / Double(values.count)

        guard values.count > 1 else {
            return .init(count: values.count, mean: mean)
        }

        return .init(
            count: values.count,
            mean: mean,
            sumOfSquaredDifferences: values.reduce(0) { total, value in
                let difference = value - mean
                return total + (difference * difference)
            }
        )
    }
}

struct ExponentialMovingAverage: Codable {

    private(set) var count: Int
    private(set) var mean: Double
    private var variance: Double
    let alpha: Double

    var standardDeviation: Double {
        guard count > 1 else { return 0.0 }
        return maths.sqrt(variance)
    }

    init(alpha: Double = 0.1, count: Int = 0, mean: Double = 0, variance: Double = 0) {
        self.alpha = alpha
        self.count = count
        self.mean = mean
        self.variance = variance
    }

    init(alpha: Double = 0.1, count: Int, mean: Double, sampleStandardDeviation: Double) {
        self.alpha = alpha
        self.count = count
        self.mean = mean
        self.variance = sampleStandardDeviation * sampleStandardDeviation
    }

    init<S>(alpha: Double = 0.1, _ values: S) where S: Sequence, S.Element == Double {
        self.init(alpha: alpha)
        for value in values {
            self.addSample(value)
        }
    }

    mutating func addSample(_ newValue: Double) {
        count += 1

        if count == 1 {
            mean = newValue
            variance = 0.0
        } else {
            let delta = newValue - mean

            // 1. Update the Exponential Moving Average
            mean += alpha * delta

            // 2. Update the Exponentially Weighted Moving Variance (EWMV)
            variance = (1 - alpha) * (variance + alpha * delta * delta)
        }
    }
}
