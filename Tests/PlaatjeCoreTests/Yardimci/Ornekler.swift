import Foundation

/// `Tests/Ornekler/<goreli>` dosyasının baytları. Yol bu dosyanın `#filePath`'inden depo
/// köküne çıkılarak kurulur (`Tests/Ornekler` bir SwiftPM hedefi ya da kaynağı değildir).
func ornekVeri(_ goreli: String) throws -> Data {
    try Data(contentsOf: orneklerKoku().appendingPathComponent(goreli))
}

/// `Tests/Ornekler/<goreli>` dosyası UTF-8 metin olarak.
func ornekMetin(_ goreli: String) throws -> String {
    try String(decoding: ornekVeri(goreli), as: UTF8.self)
}

private func orneklerKoku() -> URL {
    URL(fileURLWithPath: #filePath)        // Tests/PlaatjeCoreTests/Yardimci/Ornekler.swift
        .deletingLastPathComponent()       // Yardimci
        .deletingLastPathComponent()       // PlaatjeCoreTests
        .deletingLastPathComponent()       // Tests
        .deletingLastPathComponent()       // depo kökü
        .appendingPathComponent("Tests/Ornekler")
}
