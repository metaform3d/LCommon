#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Android)
import Android
#elseif canImport(ucrt)
import ucrt
#elseif canImport(WASILibc)
import WASILibc
#endif

// File-scope forwarders: unqualified names here resolve to the C library
// imported above, not to the `maths` members of the same name.
@inline(__always) private func c_sin(_ x: Float) -> Float { sin(x) }
@inline(__always) private func c_sin(_ x: Double) -> Double { sin(x) }
@inline(__always) private func c_cos(_ x: Float) -> Float { cos(x) }
@inline(__always) private func c_cos(_ x: Double) -> Double { cos(x) }
@inline(__always) private func c_sqrt(_ x: Float) -> Float { sqrt(x) }
@inline(__always) private func c_sqrt(_ x: Double) -> Double { sqrt(x) }
@inline(__always) private func c_log(_ x: Float) -> Float { log(x) }
@inline(__always) private func c_log(_ x: Double) -> Double { log(x) }
@inline(__always) private func c_log2(_ x: Float) -> Float { log2(x) }
@inline(__always) private func c_log2(_ x: Double) -> Double { log2(x) }
@inline(__always) private func c_exp(_ x: Float) -> Float { exp(x) }
@inline(__always) private func c_exp(_ x: Double) -> Double { exp(x) }
@inline(__always) private func c_exp2(_ x: Float) -> Float { exp2(x) }
@inline(__always) private func c_exp2(_ x: Double) -> Double { exp2(x) }
@inline(__always) private func c_floor(_ x: Float) -> Float { floor(x) }
@inline(__always) private func c_floor(_ x: Double) -> Double { floor(x) }
@inline(__always) private func c_ceil(_ x: Float) -> Float { ceil(x) }
@inline(__always) private func c_ceil(_ x: Double) -> Double { ceil(x) }
@inline(__always) private func c_pow(_ b: Float, _ e: Float) -> Float { pow(b, e) }
@inline(__always) private func c_pow(_ b: Double, _ e: Double) -> Double { pow(b, e) }
@inline(__always) private func c_atan2(_ a: Float, _ b: Float) -> Float { atan2(a, b) }
@inline(__always) private func c_atan2(_ a: Double, _ b: Double) -> Double { atan2(a, b) }

public enum maths {
    public static func sin(_ f: Float) -> Float { c_sin(f) }
    public static func sin(_ f: Double) -> Double { c_sin(f) }

    public static func cos(_ f: Float) -> Float { c_cos(f) }
    public static func cos(_ f: Double) -> Double { c_cos(f) }

    public static func sqrt(_ f: Float) -> Float { c_sqrt(f) }
    public static func sqrt(_ f: Double) -> Double { c_sqrt(f) }

    public static func log(_ f: Float) -> Float { c_log(f) }
    public static func log(_ f: Double) -> Double { c_log(f) }

    public static func log2(_ f: Float) -> Float { c_log2(f) }
    public static func log2(_ f: Double) -> Double { c_log2(f) }

    public static func exp(_ f: Float) -> Float { c_exp(f) }
    public static func exp(_ f: Double) -> Double { c_exp(f) }

    public static func exp2(_ f: Float) -> Float { c_exp2(f) }
    public static func exp2(_ f: Double) -> Double { c_exp2(f) }

    public static func floor(_ f: Float) -> Float { c_floor(f) }
    public static func floor(_ f: Double) -> Double { c_floor(f) }

    public static func ceil(_ f: Float) -> Float { c_ceil(f) }
    public static func ceil(_ f: Double) -> Double { c_ceil(f) }

    public static func pow(_ b: Float, _ e: Float) -> Float { c_pow(b, e) }
    public static func pow(_ b: Double, _ e: Double) -> Double { c_pow(b, e) }

    public static func atan2(_ a: Float, _ b: Float) -> Float { c_atan2(a, b) }
    public static func atan2(_ a: Double, _ b: Double) -> Double { c_atan2(a, b) }
}
