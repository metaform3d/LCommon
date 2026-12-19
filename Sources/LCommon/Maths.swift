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

public enum maths {

    public static func sin(_ f: Float) -> Float {
#if canImport(Darwin)
        Darwin.sin(f)
#elseif canImport(Glibc)
        Glibc.sin(f)
#elseif canImport(Musl)
        Musl.sin(f)
#elseif canImport(Android)
        Android.sin(f)
#elseif canImport(ucrt)
        ucrt.sin(f)
#elseif canImport(WASILibc)
        WASILibc.sin(f)
#endif
    }

    public static func sin(_ f: Double) -> Double {
#if canImport(Darwin)
        Darwin.sin(f)
#elseif canImport(Glibc)
        Glibc.sin(f)
#elseif canImport(Musl)
        Musl.sin(f)
#elseif canImport(Android)
        Android.sin(f)
#elseif canImport(ucrt)
        ucrt.sin(f)
#elseif canImport(WASILibc)
        WASILibc.sin(f)
#endif
    }

    public static func cos(_ f: Float) -> Float {
#if canImport(Darwin)
        Darwin.cos(f)
#elseif canImport(Glibc)
        Glibc.cos(f)
#elseif canImport(Musl)
        Musl.cos(f)
#elseif canImport(Android)
        Android.cos(f)
#elseif canImport(ucrt)
        ucrt.cos(f)
#elseif canImport(WASILibc)
        WASILibc.cos(f)
#endif
    }

    public static func cos(_ f: Double) -> Double {
#if canImport(Darwin)
        Darwin.cos(f)
#elseif canImport(Glibc)
        Glibc.cos(f)
#elseif canImport(Musl)
        Musl.cos(f)
#elseif canImport(Android)
        Android.cos(f)
#elseif canImport(ucrt)
        ucrt.cos(f)
#elseif canImport(WASILibc)
        WASILibc.cos(f)
#endif
    }

    public static func sqrt(_ f: Float) -> Float {
#if canImport(Darwin)
        Darwin.sqrt(f)
#elseif canImport(Glibc)
        Glibc.sqrt(f)
#elseif canImport(Musl)
        Musl.sqrt(f)
#elseif canImport(Android)
        Android.sqrt(f)
#elseif canImport(ucrt)
        ucrt.sqrt(f)
#elseif canImport(WASILibc)
        WASILibc.sqrt(f)
#endif
    }

    public static func sqrt(_ f: Double) -> Double {
#if canImport(Darwin)
        Darwin.sqrt(f)
#elseif canImport(Glibc)
        Glibc.sqrt(f)
#elseif canImport(Musl)
        Musl.sqrt(f)
#elseif canImport(Android)
        Android.sqrt(f)
#elseif canImport(ucrt)
        ucrt.sqrt(f)
#elseif canImport(WASILibc)
        WASILibc.sqrt(f)
#endif
    }

    public static func log(_ f: Float) -> Float {
#if canImport(Darwin)
        Darwin.log(f)
#elseif canImport(Glibc)
        Glibc.log(f)
#elseif canImport(Musl)
        Musl.log(f)
#elseif canImport(Android)
        Android.log(f)
#elseif canImport(ucrt)
        ucrt.log(f)
#elseif canImport(WASILibc)
        WASILibc.log(f)
#endif
    }

    public static func log(_ f: Double) -> Double {
#if canImport(Darwin)
        Darwin.log(f)
#elseif canImport(Glibc)
        Glibc.log(f)
#elseif canImport(Musl)
        Musl.log(f)
#elseif canImport(Android)
        Android.log(f)
#elseif canImport(ucrt)
        ucrt.log(f)
#elseif canImport(WASILibc)
        WASILibc.log(f)
#endif
    }

    public static func exp2(_ f: Float) -> Float {
#if canImport(Darwin)
        Darwin.exp2(f)
#elseif canImport(Glibc)
        Glibc.exp2(f)
#elseif canImport(Musl)
        Musl.exp2(f)
#elseif canImport(Android)
        Android.exp2(f)
#elseif canImport(ucrt)
        ucrt.exp2(f)
#elseif canImport(WASILibc)
        WASILibc.exp2(f)
#endif
    }

    public static func exp2(_ f: Double) -> Double {
#if canImport(Darwin)
        Darwin.exp2(f)
#elseif canImport(Glibc)
        Glibc.exp2(f)
#elseif canImport(Musl)
        Musl.exp2(f)
#elseif canImport(Android)
        Android.exp2(f)
#elseif canImport(ucrt)
        ucrt.exp2(f)
#elseif canImport(WASILibc)
        WASILibc.exp2(f)
#endif
    }

    public static func exp(_ f: Float) -> Float {
#if canImport(Darwin)
        Darwin.exp(f)
#elseif canImport(Glibc)
        Glibc.exp(f)
#elseif canImport(Musl)
        Musl.exp(f)
#elseif canImport(Android)
        Android.exp(f)
#elseif canImport(ucrt)
        ucrt.exp(f)
#elseif canImport(WASILibc)
        WASILibc.exp(f)
#endif
    }

    public static func exp(_ f: Double) -> Double {
#if canImport(Darwin)
        Darwin.exp(f)
#elseif canImport(Glibc)
        Glibc.exp(f)
#elseif canImport(Musl)
        Musl.exp(f)
#elseif canImport(Android)
        Android.exp(f)
#elseif canImport(ucrt)
        ucrt.exp(f)
#elseif canImport(WASILibc)
        WASILibc.exp(f)
#endif
    }

    public static func floor(_ f: Float) -> Float {
#if canImport(Darwin)
        Darwin.floor(f)
#elseif canImport(Glibc)
        Glibc.floor(f)
#elseif canImport(Musl)
        Musl.floor(f)
#elseif canImport(Android)
        Android.floor(f)
#elseif canImport(ucrt)
        ucrt.floor(f)
#elseif canImport(WASILibc)
        WASILibc.floor(f)
#endif
    }

    public static func floor(_ f: Double) -> Double {
#if canImport(Darwin)
        Darwin.floor(f)
#elseif canImport(Glibc)
        Glibc.floor(f)
#elseif canImport(Musl)
        Musl.floor(f)
#elseif canImport(Android)
        Android.floor(f)
#elseif canImport(ucrt)
        ucrt.floor(f)
#elseif canImport(WASILibc)
        WASILibc.floor(f)
#endif
    }

    public static func ceil(_ f: Float) -> Float {
#if canImport(Darwin)
        Darwin.ceil(f)
#elseif canImport(Glibc)
        Glibc.ceil(f)
#elseif canImport(Musl)
        Musl.ceil(f)
#elseif canImport(Android)
        Android.ceil(f)
#elseif canImport(ucrt)
        ucrt.ceil(f)
#elseif canImport(WASILibc)
        WASILibc.ceil(f)
#endif
    }

    public static func ceil(_ f: Double) -> Double {
#if canImport(Darwin)
        Darwin.ceil(f)
#elseif canImport(Glibc)
        Glibc.ceil(f)
#elseif canImport(Musl)
        Musl.ceil(f)
#elseif canImport(Android)
        Android.ceil(f)
#elseif canImport(ucrt)
        ucrt.ceil(f)
#elseif canImport(WASILibc)
        WASILibc.ceil(f)
#endif
    }

    public static func atan2(_ a: Float,_ b: Float) -> Float {
#if canImport(Darwin)
        Darwin.atan2(a,b)
#elseif canImport(Glibc)
        Glibc.atan2(a,b)
#elseif canImport(Musl)
        Musl.atan2(a,b)
#elseif canImport(Android)
        Android.atan2(a,b)
#elseif canImport(ucrt)
        ucrt.atan2(a,b)
#elseif canImport(WASILibc)
        WASILibc.atan2(a,b)
#endif
    }

    public static func atan2(_ a: Double,_ b: Double) -> Double {
#if canImport(Darwin)
        Darwin.atan2(a,b)
#elseif canImport(Glibc)
        Glibc.atan2(a,b)
#elseif canImport(Musl)
        Musl.atan2(a,b)
#elseif canImport(Android)
        Android.atan2(a,b)
#elseif canImport(ucrt)
        ucrt.atan2(a,b)
#elseif canImport(WASILibc)
        WASILibc.atan2(a,b)
#endif
    }
}