import Testing
import Foundation
@testable import PlaatjeCore

@Suite struct ZipArsiviTests {
    private func arsiv(_ ad: String) throws -> ZipArsivi {
        try ZipArsivi(ornekVeri("zip/\(ad).zip"))
    }

    private func metin(_ a: ZipArsivi, _ ad: String) throws -> String {
        String(decoding: try a.veri(ad), as: UTF8.self)
    }

    @Test func adlarVeIcerik() throws {
        let a = try arsiv("basit")
        #expect(a.adlar == ["mimetype", "a.txt"])
        #expect(try metin(a, "mimetype") == "application/epub+zip")
        #expect(try a.veri("a.txt") == ornekVeri("zip/a.txt"))
        #expect(try a.veri("a.txt").count == 1000)
    }

    @Test func harfDuyarsizBulunur() throws {
        let a = try arsiv("basit")
        #expect(a.bul("A.TXT") == "a.txt")
        #expect(a.bul("a.txt") == "a.txt")
        #expect(a.bul("MimeType") == "mimetype")
        #expect(a.bul("b.txt") == nil)
    }

    @Test func veriTanimlayicisiOkunur() throws {
        let a = try arsiv("tanimlayici")
        #expect(a.adlar == ["mimetype", "a.txt"])
        #expect(try metin(a, "mimetype") == "application/epub+zip")
        #expect(try a.veri("a.txt") == ornekVeri("zip/a.txt"))
    }

    @Test func ekAlanFarkiOkunur() throws {
        let a = try arsiv("ekalan")
        #expect(try a.veri("a.txt") == ornekVeri("zip/a.txt"))
        #expect(try metin(a, "mimetype") == "application/epub+zip")
    }

    @Test func sifreliKayit() throws {
        let a = try arsiv("sifreli")
        #expect(throws: EpubHatasi.sifreli) { try a.veri("a.txt") }
        #expect(try metin(a, "mimetype") == "application/epub+zip")
    }

    @Test func yontem12Desteklenmez() throws {
        let a = try arsiv("yontem12")
        #expect(throws: EpubHatasi.desteklenmeyen) { try a.veri("a.txt") }
        #expect(try metin(a, "mimetype") == "application/epub+zip")
    }

    @Test func crcBozuksaKayitBozuk() throws {
        let a = try arsiv("crc")
        #expect(throws: EpubHatasi.bozuk) { try a.veri("a.txt") }
        #expect(try metin(a, "mimetype") == "application/epub+zip")
    }

    /// R4-7: Python zipfile'ın ZIP64 olarak açtığı gerçek bir arşiv.
    @Test func zip64Desteklenmez() throws {
        let veri = try ornekVeri("zip/zip64.zip")
        #expect(throws: EpubHatasi.desteklenmeyen) { try ZipArsivi(veri) }
    }

    /// Bulucu olmasa da EOCD'nin işaret değerleri (0xFFFF/0xFFFFFFFF) ZIP64'ü ele verir;
    /// çok diskli arşiv de desteklenmez.
    @Test func zip64IsaretiVeCokDisk() throws {
        var z = Array(try ornekVeri("zip/zip64.zip"))
        let eocd = z.count - 1000 - 22
        #expect(z[(eocd - 20)..<(eocd - 16)] == [0x50, 0x4B, 0x06, 0x07])
        z[eocd - 20] = 0
        #expect(throws: EpubHatasi.desteklenmeyen) { try ZipArsivi(Data(z)) }

        var b = Array(try ornekVeri("zip/basit.zip"))
        b[b.count - 1000 - 22 + 4] = 1     // bu diskin numarası
        #expect(throws: EpubHatasi.desteklenmeyen) { try ZipArsivi(Data(b)) }
    }

    /// R4-9: merkez dizin geçerli, ama kaydın yerel başlığı ya da verisi dosyanın dışında.
    @Test func yerelBaslikTasarsaBozuk() throws {
        for ad in ["ofset-tasar", "boyut-tasar"] {
            let a = try arsiv(ad)
            #expect(a.adlar == ["mimetype", "a.txt"])
            #expect(throws: EpubHatasi.bozuk, "\(ad)") { try a.veri("a.txt") }
            #expect(try metin(a, "mimetype") == "application/epub+zip")
        }
    }

    @Test func kayitYoksaBozuk() throws {
        #expect(throws: EpubHatasi.bozuk) { try arsiv("basit").veri("yok.txt") }
    }

    @Test func kayitSiniriAsinca() throws {
        let a = try arsiv("basit")
        #expect(throws: EpubHatasi.cokBuyuk) { try a.veri("a.txt", enCok: 999) }
        #expect(try a.veri("a.txt", enCok: 1000).count == 1000)
    }

    /// Yorumun içinde sığmayan sahte bir EOCD imzası: sondan aranırken atlanır; yorum
    /// uzunluğu dosyanın sonuna oturan son EOCD seçilir.
    @Test func yorumdakiSahteEocdAtlanir() throws {
        var b = Array(try ornekVeri("zip/basit.zip"))
        let sahte: [UInt8] = [0x50, 0x4B, 0x05, 0x06] + [UInt8](repeating: 0, count: 18)
        b.replaceSubrange((b.count - 500)..<(b.count - 500 + sahte.count), with: sahte)
        let a = try ZipArsivi(Data(b))
        #expect(a.adlar == ["mimetype", "a.txt"])
        #expect(try a.veri("a.txt") == ornekVeri("zip/a.txt"))
    }

    /// R4-9 bulandırma: kesilmiş ya da bayt çevrilmiş arşivler. Her biri ya bir `EpubHatasi`
    /// fırlatır ya da veri döner; hiçbiri çökmez.
    @Test func bozukArsivCokmez() throws {
        let asil = Array(try ornekVeri("zip/basit.zip"))
        var sonuc = (acilan: 0, hata: 0)
        func dene(_ b: [UInt8]) {
            do {
                let a = try ZipArsivi(Data(b))
                sonuc.acilan += 1
                for ad in a.adlar {
                    do { _ = try a.veri(ad) } catch { sonuc.hata += 1 }
                }
            } catch {
                sonuc.hata += 1
            }
        }
        for n in stride(from: 0, to: asil.count, by: 37) { dene(Array(asil[..<n])) }
        var u = SabitUretec(tohum: 4)
        for _ in 0..<300 {
            var b = asil
            for _ in 0..<Int.random(in: 1...8, using: &u) {
                b[Int.random(in: 0..<b.count, using: &u)] ^= UInt8.random(in: 1...255, using: &u)
            }
            dene(b)
        }
        // Çevrilen baytların çoğu yorumdadır: o kopyalar açılır; ötekiler hata verir.
        #expect(sonuc.acilan > 0)
        #expect(sonuc.hata > 0)
    }

    /// Kesilmiş kopyaların hiçbiri açılmaz (EOCD'nin yorumu dosyaya sığmaz).
    @Test func kesilmisArsivAcilmaz() throws {
        let asil = Array(try ornekVeri("zip/basit.zip"))
        for n in stride(from: 0, to: asil.count, by: 37) {
            #expect(throws: EpubHatasi.zipDegil) { try ZipArsivi(Data(asil[..<n])) }
        }
    }

    @Test func zipDegil() throws {
        #expect(throws: EpubHatasi.zipDegil) { try arsiv("metin") }
        #expect(throws: EpubHatasi.zipDegil) { try ZipArsivi(Data()) }
    }

    @Test func toplamSinir() throws {
        let a = try ZipArsivi(ornekVeri("zip/basit.zip"), toplamSinir: 1500)
        #expect(try a.veri("a.txt").count == 1000)
        #expect(throws: EpubHatasi.cokBuyuk) { try a.veri("a.txt") }
    }

    /// basit.zip'te aynı uzunluktaki bayt dizilerini değiştirir (yerel ve merkez adlar).
    private func adDegistir(_ eski: [UInt8], _ yeni: [UInt8]) throws -> ZipArsivi {
        var b = Array(try ornekVeri("zip/basit.zip"))
        var i = 0
        while i + eski.count <= b.count {
            if Array(b[i..<(i + eski.count)]) == eski { b.replaceSubrange(i..<(i + eski.count), with: yeni) }
            i += 1
        }
        return try ZipArsivi(Data(b))
    }

    @Test func adlarNormallesir() throws {
        let a = try adDegistir(Array("mimetype".utf8), Array("/imetype".utf8))
        #expect(a.adlar == ["imetype", "a.txt"])
        let b = try adDegistir(Array("a.txt".utf8), Array("a\\txt".utf8))
        #expect(b.adlar == ["mimetype", "a/txt"])
        #expect(try b.veri("a/txt") == ornekVeri("zip/a.txt"))
    }

    /// Bayrak 11 yok ve ad geçerli UTF-8 değil: ISO Latin-1.
    @Test func latin1Ad() throws {
        let a = try adDegistir(Array("a.txt".utf8), [0xE9] + Array(".txt".utf8))
        #expect(a.adlar == ["mimetype", "é.txt"])
        #expect(a.bul("É.TXT") == "é.txt")
        #expect(try a.veri("é.txt") == ornekVeri("zip/a.txt"))
    }
}
