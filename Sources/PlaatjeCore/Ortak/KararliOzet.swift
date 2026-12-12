import Foundation

/// FNV-1a 64 (UTF-8 bayt): süreçler arasında kararlı özet. `hashValue` her açılışta değişir.
public func kararliOzet(_ s: String) -> UInt64 { fnv1a(s.utf8) }

/// FNV-1a 64, baytlar üstünde: `kararliOzet(String)` ile aynı değerler (UTF-8 baytlarında).
public func kararliOzet(_ veri: Data) -> UInt64 { fnv1a(veri) }

private func fnv1a<S: Sequence>(_ baytlar: S) -> UInt64 where S.Element == UInt8 {
    var h: UInt64 = 0xcbf2_9ce4_8422_2325
    for bayt in baytlar {
        h ^= UInt64(bayt)
        h = h &* 0x0000_0100_0000_01b3
    }
    return h
}

/// Özetin dosyalarda saklanan biçimi: 16 haneli, küçük harfli onaltılık.
public func ozetMetni(_ x: UInt64) -> String {
    let h = String(x, radix: 16)
    return String(repeating: "0", count: 16 - h.count) + h
}

/// SplitMix64: aynı tohumla aynı dizi.
public struct SabitUretec: RandomNumberGenerator, Sendable {
    private var durum: UInt64

    public init(tohum: UInt64) {
        durum = tohum
    }

    public mutating func next() -> UInt64 {
        durum = durum &+ 0x9E37_79B9_7F4A_7C15
        var z = durum
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
