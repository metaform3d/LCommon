import Foundation

extension Float {
    func clamped(to: Range<Float>) -> Float {
        if self > to.upperBound {
            return to.upperBound
        }
        if self < to.lowerBound {
            return to.lowerBound
        }
        return self
    }

    var clampedByte: UInt8 {
        let int = Int((self * 255).rounded())
        if int < 0 {
            return 0
        }
        if int > 255 {
            return 255
        }
        return .init(int)
    }
}

public enum ColorF: Sendable {
    case rgb(r: Float, g: Float, b: Float)
    case hsv(h: Float, s: Float, v: Float)

    public init(rgb red: Float, _ green: Float, _ blue: Float) {
        self = .rgb(r: red, g: green, b: blue)
    }

    public init(hsv hue: Float, _ sat: Float, val: Float) {
        self = .hsv(h: hue, s: sat, v: val)
    }

    public var asRGB: Self {
        switch self {
        case .rgb: return self
        case .hsv(let h, let s, let v):
            if s == 0.0 {
                return .rgb(r: v, g: v, b: v)
            }

            let hue = h.truncatingRemainder(dividingBy: 1.0) * 6.0

            let i = Int(floor(hue))
            let f = hue - Float(i)

            let p = v * (1.0 - s)
            let q = v * (1.0 - s * f)
            let t = v * (1.0 - s * (1.0 - f))

            switch i % 6 {
            case 0: return .rgb(r: v, g: t, b: p)
            case 1: return .rgb(r: q, g: v, b: p)
            case 2: return .rgb(r: p, g: v, b: t)
            case 3: return .rgb(r: p, g: q, b: v)
            case 4: return .rgb(r: t, g: p, b: v)
            default: return .rgb(r: v, g: p, b: q)
            }
        }
    }

    public var asHSV: Self {
        switch self {
        case .hsv: return self
        case .rgb(let r, let g, let b):
            let maxVal = max(r, g, b)
            let minVal = min(r, g, b)
            let delta = maxVal - minVal

            let v = maxVal
            let s = maxVal == 0.0 ? 0.0 : delta / maxVal

            var h: Float = 0.0
            if delta != 0.0 {
                if maxVal == r {
                    h = (g - b) / delta
                } else if maxVal == g {
                    h = 2.0 + (b - r) / delta
                } else { // maxVal == b
                    h = 4.0 + (r - g) / delta
                }

                h /= 6.0
                if h < 0.0 {
                    h += 1.0
                }
            }

            return .hsv(h: h, s: s, v: v)
        }
    }

    public var clamped: Self {
        switch self {
        case .rgb(let r, let g, let b):
            return .rgb(r: r.clamped(to: 0..<1), g: g.clamped(to: 0..<1), b: b.clamped(to: 0..<1))

        case .hsv(let h, let s, let v):
            return .hsv(h: h, s: s.clamped(to: 0..<1), v: v.clamped(to: 0..<1))
        }
    }

    public var compRGB: (r: Float, g: Float, b: Float) {
        switch self {
        case .rgb(let r, let g, let b): return (r, g, b)
        default: return asRGB.compRGB
        }
    }

    public var compHSV: (h: Float, s: Float, v: Float) {
        switch self {
        case .hsv(let h, let s, let v): return (h, s, v)
        default: return asHSV.compHSV
        }
    }

    public var compRGBu8: (r: UInt8, g: UInt8, b: UInt8) {
        let rgb = compRGB
        return (rgb.r.clampedByte, rgb.g.clampedByte, rgb.b.clampedByte)
    }

    public func deltaRGB(dRed: Float = 0, dGreen: Float = 0, dBlue: Float = 0) -> Self {
        let (r, g, b) = compRGB
        return .rgb(r: r + dRed, g: g + dGreen, b: b + dBlue).clamped
    }

    public func deltaHSV(dHue: Float = 0, dSat: Float = 0, dVal: Float = 0) -> Self {
        let (h, s, v) = compHSV
        return .hsv(h: h + dHue, s: s + dSat, v: v + dVal).clamped
    }

    public func lerp(to other: ColorF, _ f: Float) -> ColorF {
        let rgb = asRGB
        let (r0, g0, b0) = rgb.compRGB
        let (r1, g1, b1) = other.compRGB
        return rgb.deltaRGB(dRed: (r1 - r0) * f, dGreen: (g1 - g0) * f, dBlue: (b1 - b0) * f)
    }

    public enum Tone {
        case light2
        case light1
        case neutral
        case dark1
        case dark2
    }

    public func tone(_ tone: Tone) -> Self {
        let ds: Float = 0.1
        let dv: Float = 0.1
        switch tone {
        case .light2:
            return deltaHSV(dSat: 2 * ds, dVal: 2 * dv)
        case .light1:
            return deltaHSV(dSat: ds, dVal: dv)
        case .neutral:
            return self
        case .dark1:
            return deltaHSV(dSat: -ds, dVal: -dv)
        case .dark2:
            return deltaHSV(dSat: -2 * ds, dVal: -2 * dv)
        }
    }
}

public struct ColorFA {
    public let color: ColorF
    public let alpha: Float

    public init(_ col: ColorF, alpha: Float = 1.0) {
        self.color = col
        self.alpha = alpha
    }

    public var compRGBA: (r: Float, g: Float, b: Float, a: Float) {
        let rgb = color.compRGB
        return (rgb.r, rgb.g, rgb.b, alpha)
    }

    public var compRGBu8: (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
        let rgb = color.compRGBu8
        return (rgb.r, rgb.g, rgb.b, alpha.clampedByte)
    }
}

public extension ColorF {

    static let white = ColorF(rgb: 1.0, 1.0, 1.0)
    static let gray = ColorF(rgb: 0.5, 0.5, 0.5)
    static let black = ColorF(rgb: 0, 0, 0)
    static let red = ColorF(rgb: 0.8, 0.2, 0.1)
    static let green = ColorF(rgb: 0.1, 0.8, 0.2)
    static let blue = ColorF(rgb: 0.1, 0.2, 0.8)
    static let yellow = ColorF(rgb: 0.7, 0.8, 0.2)
    static let magenta = ColorF(rgb: 0.8, 0.2, 0.8)
    static let cyan = ColorF(rgb: 0.1, 0.7, 0.8)
    static let pink = ColorF(rgb: 1.0, 0.08, 0.58)
}
