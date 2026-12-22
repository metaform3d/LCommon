
public struct Mandelbrot {
    public typealias Cx = Complex<Double>

    public static func value(_ c: Cx, _ iterations: Int) -> Float {
        var z = Cx(0, 0)
        for i in 1...iterations {
            z = z * z + c
            if z.magnitude > 2 {
                return maths.pow(Float(i) / Float(iterations), 0.21)
            }
        }
        return 0
    }

    public struct Focus: Sendable {
        public let c0: Cx
        public let scale: Double

        public init(c0: Cx, scale: Double) {
            self.c0 = c0
            self.scale = scale
        }

        public func transform(spot: Square) -> Cx {
            let f2 = spot.asDouble * scale
            let p0 = Cx(f2.x, f2.y)
            return p0 + c0
        }

        public func adjustedTo(width: Int) -> Focus {
            .init(c0: c0, scale: scale / Double(width))
        }
    }

    private final class PixelWorker1: Worker, @unchecked Sendable {
        typealias Job = Square.GridField<Square.OffsetGrid, Cx>

        let image: PixelImage
        let iterations: Int
        let update: (PixelImage) -> Void
        var result: Square.GridField<Square.OffsetGrid, Float>

        init(image: PixelImage, iterations: Int, _ update: @escaping (PixelImage) -> Void) {
            self.image = image
            self.iterations = iterations
            self.update = update
            self.result = .init(grid: .init(base: .empty, offset: .zero), value: 0)
        }

        func spawn() -> Self {
            .init(image: image, iterations: iterations, update)
        }

        func process(_ job: Job) {
            result = job.map { _, c in
                Mandelbrot.value(c, iterations)
            }
        }

        func combine() -> [Job] {
            for (spot, value) in result.enumerated() {
                image[spot] = .init(grey: value)
            }
            update(image)
            return []
        }
    }

    public func testMandlebrotJobsite1() async {
        let grid = Square.Grid(square: width)
        let img = PixelImage(grid)
        let bins = grid.subgrids(chunkSize: [17, 17])
        let focus = self.focus.adjustedTo(width: width)

        let proto = PixelWorker1(image: img, iterations: 1000, update)
        let gang = WorkGang(proto, count: 8)
        for bin in bins.values {
            let job = bin.field(focus.transform)
            await gang.addWork(job)
        }
        await gang.awaitCompletion()
    }

    private final class PixelWorker2: Worker, @unchecked Sendable {
        class Common {
            let focus: Focus
            let iterations: Int
            let image: PixelImage
            let update: (PixelImage) -> Void
            let bins: Square.GridField<Square.Grid, Square.OffsetGrid>
            var scheduled: Set<Square> = []

            init(
                focus: Focus,
                iterations: Int,
                image: PixelImage,
                bins: Square.GridField<Square.Grid, Square.OffsetGrid>,
                update: @escaping (PixelImage) -> Void,
            ) {
                self.focus = focus
                self.iterations = iterations
                self.image = image
                self.update = update
                self.bins = bins
            }
        }

        typealias Job = Square

        let common: Common
        var result: Square.GridField<Square.OffsetGrid, Float>
        var more: [Job] = []
        init(common: Common) {
            self.common = common
            self.result = .init(grid: .init(base: .empty, offset: .zero), value: 0)
        }

        func spawn() -> Self {
            .init(common: common)
        }

        func process(_ job: Job) {
            guard let bin = common.bins[job] else { return }
            result = bin.field { spot in
                Mandelbrot.value(common.focus.transform(spot: spot), common.iterations)
            }
            more = [job + .up, job + .down, job + .left, job + .right]
        }

        func combine() -> [Job] {
            for (spot, value) in result.enumerated() {
                common.image[spot] = .init(grey: value)
            }
            common.update(common.image)
            var result: [Job] = []
            for spot in more {
                guard !common.scheduled.contains(spot) else { continue }
                common.scheduled.insert(spot)
                result.append(spot)
            }
            return result
        }
    }

    public func testMandlebrotJobsite2() async {
        let width = 1000
        let grid = Square.Grid(square: width)
        let image = PixelImage(grid)

        let common = PixelWorker2.Common(
            focus: focus.adjustedTo(width: width),
            iterations: 1000,
            image: image,
            bins: grid.subgrids(chunkSize: [17, 17]),
            update: update
        )
        let proto = PixelWorker2(common: common)
        let gang = WorkGang(proto, count: 8)
        let size = common.bins.grid.size
        let seed = Square(x: size.x / 2, y: size.y / 2)
        common.scheduled.insert(seed)
        await gang.addWork(seed)
        await gang.awaitCompletion()
    }

    public let width: Int
    public let focus: Focus
    public let update: (PixelImage) -> Void

    public init(width: Int, focus: Focus, update: @escaping (PixelImage) -> Void) {
        self.width = width
        self.focus = focus
        self.update = update
    }
}
