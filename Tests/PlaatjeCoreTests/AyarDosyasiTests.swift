import Foundation
import Testing
@testable import PlaatjeCore

@Suite struct AyarDosyasiTests {
    private let adres = "http://100.64.0.10:8318"
    private let anahtar = "test-anahtar"

    private func coz(_ metin: String) throws -> AyarDosyasi {
        try AyarDosyasi.coz(Data(metin.utf8))
    }

    @Test func gecerliTamDosya() throws {
        let a = try coz(#"{"adres":"http://100.64.0.10:8318","anahtar":"test-anahtar","eszamanli":3,"gunlukSinir":80}"#)
        #expect(a.adres == adres)
        #expect(a.anahtar == anahtar)
        #expect(a.eszamanli == 3)
        #expect(a.gunlukSinir == 80)
    }

    @Test func yalnizAdres() throws {
        let a = try coz(#"{"adres":" http://100.64.0.10:8318 "}"#)
        #expect(a.adres == adres)
        #expect(a.anahtar == nil)
    }

    @Test func yalnizAnahtar() throws {
        let a = try coz(#"{"anahtar":"test-anahtar"}"#)
        #expect(a.adres == nil)
        #expect(a.anahtar == anahtar)
    }

    @Test func bosNesneReddedilir() {
        #expect(throws: AyarDosyasi.Hata.bos) { try coz("{}") }
        #expect(throws: AyarDosyasi.Hata.bos) { try coz(#"{"adres":"","anahtar":"  "}"#) }
        #expect(throws: AyarDosyasi.Hata.bos) { try coz(#"{"eszamanli":2}"#) }
        #expect(throws: AyarDosyasi.Hata.bos) { try AyarDosyasi.coz(Data()) }
    }

    @Test func bozukJSON() {
        #expect(throws: AyarDosyasi.Hata.bozuk) { try coz("{adres:") }
        #expect(throws: AyarDosyasi.Hata.bozuk) { try coz(#"["a"]"#) }
    }

    @Test func yanlisTur() {
        #expect(throws: AyarDosyasi.Hata.bozuk) { try coz(#"{"adres":5}"#) }
        #expect(throws: AyarDosyasi.Hata.bozuk) { try coz(#"{"anahtar":["x"]}"#) }
        #expect(throws: AyarDosyasi.Hata.bozuk) { try coz(#"{"adres":"http://a:1","eszamanli":"iki"}"#) }
        #expect(throws: AyarDosyasi.Hata.bozuk) { try coz(#"{"adres":"http://a:1","gunlukSinir":2.5}"#) }
        #expect(throws: AyarDosyasi.Hata.bozuk) { try coz(#"{"adres":"http://a:1","eszamanli":true}"#) }
    }

    @Test func gecersizAdresTumDosyayiReddeder() {
        #expect(throws: AyarDosyasi.Hata.adres) { try coz(#"{"adres":"ftp://sunucu","anahtar":"test-anahtar"}"#) }
        #expect(throws: AyarDosyasi.Hata.adres) { try coz(#"{"adres":"sunucu:8318"}"#) }
    }

    @Test func cokBuyukDosya() {
        let dolgu = String(repeating: "a", count: AyarDosyasi.enBuyukBoyut)
        #expect(throws: AyarDosyasi.Hata.buyuk) { try coz(#"{"anahtar":"\#(dolgu)"}"#) }
    }

    @Test func sinirlarSikistirilir() throws {
        let a = try coz(#"{"anahtar":"test-anahtar","eszamanli":99,"gunlukSinir":1}"#)
        #expect(a.eszamanli == AyarDosyasi.eszamanliAraligi.upperBound)
        #expect(a.gunlukSinir == AyarDosyasi.sinirAraligi.lowerBound)
        let b = try coz(#"{"anahtar":"test-anahtar","eszamanli":-4,"gunlukSinir":9999}"#)
        #expect(b.eszamanli == AyarDosyasi.eszamanliAraligi.lowerBound)
        #expect(b.gunlukSinir == AyarDosyasi.sinirAraligi.upperBound)
    }

    @Test func bilinmeyenAlanYokSayilir() throws {
        let a = try coz(#"{"anahtar":"test-anahtar","baska":{"x":1},"liste":[1]}"#)
        #expect(a.anahtar == anahtar)
    }

    @Test func anahtarHataIletisindeGecmez() {
        let sahte = "test-anahtar-GIZLI"
        let girdiler = [
            #"{"adres":"ftp://x","anahtar":"\#(sahte)"}"#,
            #"{"anahtar":"\#(sahte)","eszamanli":"x"}"#,
            #"{"anahtar":"\#(sahte)""#,
        ]
        for g in girdiler {
            do { _ = try coz(g); Issue.record("hata beklenirdi") } catch {
                #expect(!"\(error)".contains(sahte))
                #expect(!error.localizedDescription.contains(sahte))
            }
        }
        let ok = try? coz(#"{"anahtar":"\#(sahte)"}"#)
        #expect(ok.map { !"\($0)".contains(sahte) } == true)
        let tam = try? coz(#"{"adres":"http://100.64.0.10:8318","anahtar":"\#(sahte)"}"#)
        #expect(tam.map { !"\($0)".contains("100.64.0.10") } == true)
    }
}
