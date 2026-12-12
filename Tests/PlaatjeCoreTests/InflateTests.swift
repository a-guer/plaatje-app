import Testing
import Foundation
@testable import PlaatjeCore

/// Ham DEFLATE akışı yazmak için LSB-önce bit yazıcı (elle kurulan bloklar).
private struct BitYazici {
    var baytlar: [UInt8] = []
    private var bitSayisi = 0

    /// `deger`in alt `n` biti, en düşük bit önce (başlık ve ek bitler).
    mutating func yaz(_ deger: Int, _ n: Int) {
        for i in 0..<n { bit((deger >> i) & 1) }
    }

    /// Huffman kodu: en anlamlı bit önce.
    mutating func kod(_ deger: Int, _ n: Int) {
        for i in stride(from: n - 1, through: 0, by: -1) { bit((deger >> i) & 1) }
    }

    private mutating func bit(_ b: Int) {
        if bitSayisi % 8 == 0 { baytlar.append(0) }
        baytlar[baytlar.count - 1] |= UInt8(b) << UInt8(bitSayisi % 8)
        bitSayisi += 1
    }
}

/// Sabit Huffman bloğu: "a", sonra (uzunluk 3, mesafe kodu `mesafeKodu`), sonra blok sonu.
/// Mesafe kodu 0 → mesafe 1, 1 → mesafe 2.
private func sabitBlok(mesafeKodu: Int) -> [UInt8] {
    var y = BitYazici()
    y.yaz(1, 1)              // BFINAL
    y.yaz(0b01, 2)           // BTYPE sabit
    y.kod(0x30 + 0x61, 8)    // 'a' (0–143: 8 bit, 0x30 + değer)
    y.kod(1, 7)              // 257: uzunluk 3 (256–279: 7 bit, sembol − 256)
    y.kod(mesafeKodu, 5)     // mesafe kodu (5 bit)
    y.kod(0, 7)              // 256: blok sonu
    return y.baytlar
}

/// Yalnız harf (0–143 aralığı) ve blok sonu içeren sabit Huffman bloğu.
private func sabitHarfler(_ metin: String) -> [UInt8] {
    var y = BitYazici()
    y.yaz(1, 1)
    y.yaz(0b01, 2)
    for b in metin.utf8 { y.kod(0x30 + Int(b), 8) }
    y.kod(0, 7)
    return y.baytlar
}

@Suite struct InflateTests {
    private func ac(_ ad: String, enCok: Int = 1 << 20) throws -> [UInt8] {
        try Inflate.ac(Array(ornekVeri("inflate/\(ad).bin")), enCok: enCok)
    }

    @Test func crcVektoru() {
        #expect(crc32(Array("123456789".utf8)) == 0xCBF4_3926)
        #expect(crc32([]) == 0)
    }

    @Test func depolanmis() throws {
        #expect(try ac("depolanmis") == Array(ornekVeri("inflate/depolanmis.txt")))
    }

    @Test func sabitHuffman() throws {
        #expect(try ac("sabit") == Array(ornekVeri("inflate/sabit.txt")))
    }

    /// 120 KB; 32.000 baytlık parça yinelenir, eşleşmeler ~32 KB geriye uzanır.
    @Test func dinamikUzakMesafe() throws {
        let beklenen = Array(try ornekVeri("inflate/dinamik.txt"))
        #expect(beklenen.count == 120 * 1024)
        #expect(try ac("dinamik") == beklenen)
    }

    /// zlib seviye 0, 1, 6, 9: boş, çok tekrarlı, rastgele, çarpık dağılımlı harfler.
    @Test(arguments: ["bos", "tekrar", "rastgele", "harfler"])
    func seviyeler(kaynak: String) throws {
        let beklenen = Array(try ornekVeri("inflate/\(kaynak).ham"))
        for seviye in [0, 1, 6, 9] {
            #expect(try ac("\(kaynak)-\(seviye)") == beklenen, "seviye \(seviye)")
        }
    }

    @Test func elleKurulanSabitBlok() throws {
        #expect(try Inflate.ac(sabitBlok(mesafeKodu: 0), enCok: 100) == Array("aaaa".utf8))
        #expect(try Inflate.ac(sabitHarfler("ab"), enCok: 100) == Array("ab".utf8))
    }

    /// Sınır her yazma yolunda tam: harf, eşleşme ve depolanmış blok.
    @Test func sinirHerYoldaTam() throws {
        #expect(try Inflate.ac(sabitHarfler("ab"), enCok: 2) == Array("ab".utf8))
        #expect(throws: EpubHatasi.cokBuyuk) { try Inflate.ac(sabitHarfler("ab"), enCok: 1) }
        #expect(try Inflate.ac(sabitBlok(mesafeKodu: 0), enCok: 4) == Array("aaaa".utf8))
        #expect(throws: EpubHatasi.cokBuyuk) { try Inflate.ac(sabitBlok(mesafeKodu: 0), enCok: 3) }
        let depo: [UInt8] = [0b0000_0001, 3, 0, 0xFC, 0xFF, 0x61, 0x62, 0x63]
        #expect(throws: EpubHatasi.cokBuyuk) { try Inflate.ac(depo, enCok: 2) }
        #expect(try Inflate.ac([0b0000_0011, 0], enCok: 0) == [])   // boş sabit blok
    }

    @Test func bozukGirdi() throws {
        let dinamik = Array(try ornekVeri("inflate/dinamik.bin"))
        #expect(throws: EpubHatasi.bozuk) {
            try Inflate.ac(Array(dinamik[..<(dinamik.count / 2)]), enCok: 1 << 20)
        }
        #expect(throws: EpubHatasi.bozuk) { try Inflate.ac([0b0000_0111], enCok: 100) }
        // Mesafe 2, ama çıktıda yalnız bir bayt var.
        #expect(throws: EpubHatasi.bozuk) { try Inflate.ac(sabitBlok(mesafeKodu: 1), enCok: 100) }
        #expect(throws: EpubHatasi.bozuk) { try Inflate.ac([], enCok: 100) }
    }

    @Test func depolanmisUzunlukDenetimi() throws {
        // BFINAL 1, BTYPE 00; LEN = 3, NLEN tümleyen değil.
        #expect(throws: EpubHatasi.bozuk) {
            try Inflate.ac([0b0000_0001, 3, 0, 0, 0, 0x61, 0x62, 0x63], enCok: 100)
        }
        // Doğru NLEN; ama yalnız iki veri baytı var.
        #expect(throws: EpubHatasi.bozuk) {
            try Inflate.ac([0b0000_0001, 3, 0, 0xFC, 0xFF, 0x61, 0x62], enCok: 100)
        }
        #expect(try Inflate.ac([0b0000_0001, 3, 0, 0xFC, 0xFF, 0x61, 0x62, 0x63], enCok: 3)
                == Array("abc".utf8))
    }

    /// R4-8: süre denetimi yok; sınır yalnız çıktı boyutuyla sınanır.
    @Test func inflateSiniriAsinca() throws {
        #expect(throws: EpubHatasi.cokBuyuk) { try ac("bomba", enCok: 1 << 20) }
        let tam = try ac("bomba", enCok: 21 << 20)
        #expect(tam.count == 20 << 20)
        #expect(!tam.contains { $0 != 0 })
    }

    @Test func sinirTamOturur() throws {
        let beklenen = Array(try ornekVeri("inflate/sabit.txt"))
        #expect(try ac("sabit", enCok: beklenen.count) == beklenen)
        #expect(throws: EpubHatasi.cokBuyuk) { try ac("sabit", enCok: beklenen.count - 1) }
        #expect(throws: EpubHatasi.cokBuyuk) {
            try Inflate.ac(Array(ornekVeri("inflate/depolanmis.bin")), enCok: 1000)
        }
    }

    /// Rastgele bayt çevirmeleri: ya bir `EpubHatasi` ya da sınır içinde bir çıktı; çökme yok.
    @Test func bozukAkisCokmez() throws {
        var u = SabitUretec(tohum: 11)
        for kaynak in ["dinamik", "sabit", "harfler-9"] {
            let asil = Array(try ornekVeri("inflate/\(kaynak).bin"))
            for _ in 0..<100 {
                var b = asil
                for _ in 0...Int.random(in: 0..<4, using: &u) {
                    b[Int.random(in: 0..<b.count, using: &u)] ^= UInt8.random(in: 1...255, using: &u)
                }
                if let cikti = try? Inflate.ac(b, enCok: 200_000) { #expect(cikti.count <= 200_000) }
            }
        }
    }
}
