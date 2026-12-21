
class PixelImage {
    typealias Spot = Square

    struct Color32 {
        var a: UInt8
        var r: UInt8
        var g: UInt8
        var b: UInt8

        init(r: UInt8, g: UInt8, b: UInt8, a: UInt8 = 255) {
            self.a = a
            self.r = r
            self.g = g
            self.b = b
        }

        static func byte(_ v: Float) -> UInt8 {
            let scaled = v * 255
            if scaled <= 0 {
                return 0
            }
            if scaled > 255 {
                return 255
            }
            return UInt8(scaled)
        }
        
        static func floating(_ b: UInt8) -> Float {
            Float(b) / 255
        }

        var red: Float { Self.floating(r) }
        var green: Float { Self.floating(g) }
        var blue: Float { Self.floating(b) }
        var alpha: Float { Self.floating(a) }
        
        var vec3: SIMD3<Float> { [red, green, blue] }

        init(grey: Float) {
            self.init(floatRGB: grey, grey, grey)
        }

        init(floatRGB r: Float, _ g: Float, _ b: Float, alpha: Float = 1.0) {
            self.r = Self.byte(r)
            self.g = Self.byte(g)
            self.b = Self.byte(b)
            self.a = Self.byte(alpha)
        }

        init(_ col: ColorF) {
            let comp = col.compRGBA
            self.init(floatRGB: comp.r, comp.g, comp.b, alpha: comp.a)
        }

        init(float3 array: [Float]) {
            self.init(floatRGB: array[0], array[1], array[2])
        }

        init(vec3 vector: SIMD3<Float>, alpha: Float = 1.0) {
            self.init(floatRGB: vector.x, vector.y, vector.z, alpha: alpha)
        }

        func withOpacity(_ alpha: Float) -> Color32 {
            .init(r: r, g: g, b: b, a: Self.byte(alpha))
        }
    }

    var pixels: Square.GridField<Square.Grid, Color32>

    var grid: Square.Grid { pixels.grid }

    init(_ grid: Square.Grid, fill: Color32 = Color32(r: 128, g: 255, b: 64)) {
        self.pixels = .init(grid: grid, value: fill)
    }

    init(protoType: PixelImage) {
        self.pixels = .init(grid: protoType.grid, values: protoType.pixels.values)
    }

    convenience init(width: Int, height: Int, fill: Color32 = Color32(r: 128, g: 255, b: 64)) {
        self.init(.init(width: width, height: height), fill: fill)
    }

    subscript(pos: Spot) -> Color32? {
        get { return pixels[pos] }
        set { pixels[pos] = newValue }
    }

    func location(index: Int) -> Spot {
        grid.square(index)
    }
    
    func apply(_ color: Color32, at pos: Spot) {
        guard let original = self[pos] else { return }
        let rgb0 = original.vec3
        let rgb1 = rgb0 + (color.vec3 - rgb0) * color.alpha
        self[pos] = .init(vec3: rgb1, alpha: original.alpha)
    }
    
    func line(_ p0: Spot, _ p1: Spot, color: Color32) {
        let diag = (p1 - p0).abs
        let len = max(diag.x, diag.y)
        guard len > 0 else { return }
        let f0 = p0.asFloat
        let f1 = p1.asFloat
        for i in 0 ... len {
            let t = Float(i) / Float(len)
            let p = Spot(f0.lerp(to: f1, t))
            if grid.contains(p) {
                self[p] = color
            }
        }
    }
    
    func clear(to fill: Color32 = Color32(r: 128, g: 255, b: 64)) {
        pixels.values = .init(repeating: fill, count: grid.count)
    }

    func fill(using generate: (Spot) -> Color32) {
        var values: [Color32] = []
        values.reserveCapacity(grid.count)
        for i in (0 ..< grid.count) {
            values.append(generate(grid.square(i)))
        }
        setPixels(values)
    }

    func setPixels(_ newPixels: [Color32]) {
        assert(newPixels.count == grid.count)
        pixels.values = newPixels
    }
}
