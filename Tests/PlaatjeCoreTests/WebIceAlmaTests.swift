import Foundation
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import PlaatjeCore

private let haberAdresi = URL(string: "https://nos.nl/artikel/1")!

private func indirHatasi(_ t: SahteWebTasiyici, _ url: URL = haberAdresi) async -> IceAlmaHatasi? {
    do {
        _ = try await WebIndirici.indir(url, tasiyici: t)
        return nil
    } catch {
        return error
    }
}

private func alHatasi(_ t: SahteWebTasiyici, gonderici: MesajGonderici? = nil) async -> IceAlmaHatasi? {
    do {
        _ = try await WebIceAlma.al(haberAdresi, tasiyici: t, gonderici: gonderici)
        return nil
    } catch {
        return error
    }
}

private func metniAl(_ s: WebSonucu) -> (baslik: String?, metin: String, adres: URL) {
    switch s { case .metin(let b, let m, let a): (b, m, a) }
}

@Suite struct WebIceAlmaTests {
    @Test func yalnizHttpKabul() {
        #expect(baglantiAdresi("nos.nl/artikel/1")?.absoluteString == "https://nos.nl/artikel/1")
        #expect(baglantiAdresi("  https://nos.nl/a \n")?.absoluteString == "https://nos.nl/a")
        #expect(baglantiAdresi("http://www.nu.nl")?.absoluteString == "http://www.nu.nl")
        #expect(baglantiAdresi("HTTPS://NOS.nl/x")?.host?.lowercased() == "nos.nl")
        for kotu in ["javascript:alert(1)", "file:///etc/passwd", "ftp://x.nl", "iets met spatie", "localhost",
                     "data:text/html,<p>x</p>", "mailto:a@b.nl", "JavaScript:alert(1)", "", "https://", "https://.nl",
                     "https://localhost:8080/x"] {
            #expect(baglantiAdresi(kotu) == nil, "\(kotu)")
        }
    }

    @Test func yapistirmaTuruAyrimi() {
        #expect(yapistirmaTuru("https://nos.nl/a") == .baglanti(URL(string: "https://nos.nl/a")!))
        #expect(yapistirmaTuru("  http://nu.nl/b\n") == .baglanti(URL(string: "http://nu.nl/b")!))
        #expect(yapistirmaTuru("Lees dit: https://nos.nl/a") == .metin)
        #expect(yapistirmaTuru("nos.nl/a") == .metin)
        #expect(yapistirmaTuru("Het regent vandaag.") == .metin)
    }

    @Test func istekBasliklari() {
        let r = WebIndirici.istek(haberAdresi)
        #expect(r.httpMethod == "GET")
        #expect(r.url == haberAdresi)
        #expect(r.timeoutInterval == 20)
        #expect(r.value(forHTTPHeaderField: "User-Agent")
                == "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15")
        #expect(r.value(forHTTPHeaderField: "Accept-Language") == "nl,en;q=0.5")
        #expect(r.value(forHTTPHeaderField: "Cookie") == nil)
        #expect(r.httpShouldHandleCookies == false)
        #expect(r.allHTTPHeaderFields?.count == 2)
        #expect(WebIndirici.enBuyukBayt == 5_000_000)
        #expect(WebIndirici.zamanAsimi == 20)
    }

    @Test func boyutSayaciKeser() {
        var s = BoyutSayaci(enFazla: 5_000_000)
        #expect(s.basliktaKabul(9_000_000) == false)
        #expect(s.basliktaKabul(nil) == true)
        #expect(s.basliktaKabul(5_000_000) == true)
        #expect(s.basliktaKabul(-1) == true)  // URLSession: bilinmeyen uzunluk
        for _ in 0..<5 { #expect(s.ekle(1_000_000) == true) }
        #expect(s.ekle(1_000_000) == false)
    }

    @Test func buyukGovdeKesilir() async {
        let yalanci = SahteWebTasiyici(basliklar: ["Content-Type": "text/html", "Content-Length": "9000000"],
                                       govde: Data("<p>kort</p>".utf8))
        #expect(await indirHatasi(yalanci) == .cokBuyuk)
        #expect(yalanci.okunan == 0)

        let basliksiz = SahteWebTasiyici(basliklar: ["Content-Type": "text/html"],
                                         govde: Data(repeating: 0x61, count: 6_000_000), parcaBoyutu: 1_000_000)
        #expect(await indirHatasi(basliksiz) == .cokBuyuk)
        #expect(basliksiz.okunan <= 5_000_000 + 1_000_000)
        #expect(basliksiz.istekler.first?.value(forHTTPHeaderField: "Accept-Language") == "nl,en;q=0.5")
    }

    @Test func urlSessionTasiyiciBaslikSinirindaKeser() async {
        // Ağsız: data: adresi URLSession'ın temsilci yolundan geçer ve uzunluğunu baştan bildirir.
        let govde = String(repeating: "a", count: 4000)
        let r = URLRequest(url: URL(string: "data:text/plain;charset=utf-8,\(govde)")!)
        do {
            _ = try await URLSessionWebTasiyici().indir(r, enFazla: 1000)
            Issue.record("sınır aşıldı ama hata yok")
        } catch {
            #expect(error as? WebTasiyiciHatasi == .cokBuyuk)
        }
    }

    @Test func yonlendirmeKarari() {
        let https = URL(string: "https://nos.nl/a")!
        #expect(URLSessionWebTasiyici.enFazlaYonlendirme == 5)
        #expect(URLSessionWebTasiyici.yonlendirmeyeIzin(hedef: https, izlenen: 0))
        #expect(URLSessionWebTasiyici.yonlendirmeyeIzin(hedef: URL(string: "https://nu.nl/b")!, izlenen: 4))
        // N1: http hedefe yönlendirme hiç izlenmez (ATS istisnası olan yerel adres dahil); ayrı bir kararla
        // `.guvenliDegil` olur, `.gecersizAdres` değil.
        for http in ["http://nos.nl/b", "http://192.168.1.1/a", "HTTP://printer.local/"] {
            #expect(!URLSessionWebTasiyici.yonlendirmeyeIzin(hedef: URL(string: http), izlenen: 0), "\(http)")
            #expect(URLSessionWebTasiyici.yonlendirmeKarari(hedef: URL(string: http), izlenen: 0) == .guvensiz,
                    "\(http)")
        }
        #expect(URLSessionWebTasiyici.yonlendirmeKarari(hedef: URL(string: "file:///x"), izlenen: 0) == .reddet)
        #expect(URLSessionWebTasiyici.yonlendirmeKarari(hedef: https, izlenen: 5) == .reddet)
        #expect(URLSessionWebTasiyici.yonlendirmeKarari(hedef: https, izlenen: 0) == .izin)
        #expect(!URLSessionWebTasiyici.yonlendirmeyeIzin(hedef: https, izlenen: 5))
        for kotu in ["file:///etc/hostname", "data:text/html,<p>x</p>", "ftp://nos.nl/a", "javascript:alert(1)"] {
            #expect(!URLSessionWebTasiyici.yonlendirmeyeIzin(hedef: URL(string: kotu), izlenen: 0), "\(kotu)")
        }
        #expect(!URLSessionWebTasiyici.yonlendirmeyeIzin(hedef: nil, izlenen: 0))

        func yanit(_ kod: Int, _ yer: String?) -> HTTPURLResponse {
            HTTPURLResponse(url: URL(string: "https://nos.nl/a")!, statusCode: kod, httpVersion: "HTTP/1.1",
                            headerFields: yer.map { ["Location": $0] } ?? [:])!
        }
        #expect(URLSessionWebTasiyici.yonlendirmeYanitiReddedilir(yanit(302, "file:///etc/hostname")))
        #expect(URLSessionWebTasiyici.yonlendirmeYanitiReddedilir(yanit(301, "data:text/html,x")))
        #expect(!URLSessionWebTasiyici.yonlendirmeYanitiReddedilir(yanit(302, "/b")))  // göreli: https://nos.nl/b
        #expect(URLSessionWebTasiyici.yonlendirmeYanitiReddedilir(yanit(302, "http://nu.nl/")))
        #expect(URLSessionWebTasiyici.yonlendirmeYanitiKarari(yanit(302, "http://nu.nl/")) == .guvensiz)
        #expect(URLSessionWebTasiyici.yonlendirmeYanitiKarari(yanit(302, "file:///x")) == .reddet)
        #expect(URLSessionWebTasiyici.yonlendirmeYanitiKarari(yanit(302, "/b")) == .izin)
        #expect(!URLSessionWebTasiyici.yonlendirmeYanitiReddedilir(yanit(200, "file:///x")))
        #expect(!URLSessionWebTasiyici.yonlendirmeYanitiReddedilir(yanit(302, nil)))
    }

    @Test func yonlendirmeHatalariGecersizAdres() async {
        for kod in [URLError.Code.unsupportedURL, .httpTooManyRedirects, .redirectToNonExistentLocation] {
            #expect(await indirHatasi(SahteWebTasiyici(hata: URLError(kod))) == .gecersizAdres, "\(kod)")
        }
        // İzlenmeyen yönlendirme son yanıt olarak gelirse.
        #expect(await indirHatasi(SahteWebTasiyici(kod: 302, basliklar: ["Location": "file:///etc/hostname"])) == .gecersizAdres)
    }

    @Test func turAyrimi() async throws {
        #expect(await indirHatasi(SahteWebTasiyici(basliklar: ["Content-Type": "application/pdf"],
                                                   govde: Data("%PDF-1.7".utf8))) == .desteklenmeyenTur)
        #expect(await indirHatasi(SahteWebTasiyici(basliklar: [:], govde: Data("%PDF-1.7\n%âãÏÓ".utf8)))
                == .desteklenmeyenTur)
        #expect(await indirHatasi(SahteWebTasiyici(basliklar: ["Content-Type": "image/png"],
                                                   govde: Data([0x89, 0x50, 0x4E, 0x47]))) == .desteklenmeyenTur)
        #expect(await indirHatasi(SahteWebTasiyici(basliklar: [:], govde: Data([0x89, 0x50, 0x4E, 0x47, 0, 0])))
                == .desteklenmeyenTur)
        #expect(await indirHatasi(SahteWebTasiyici(kod: 404, govde: Data("<p>weg</p>".utf8))) == .sunucu(404))
        #expect(await indirHatasi(SahteWebTasiyici(hata: URLError(.notConnectedToInternet))) == .baglantiYok)
        #expect(await indirHatasi(SahteWebTasiyici(hata: URLError(.timedOut))) == .baglantiYok)
        #expect(await indirHatasi(SahteWebTasiyici(hata: URLError(.unsupportedURL))) == .gecersizAdres)
        #expect(await indirHatasi(SahteWebTasiyici(govde: Data("<p>x</p>".utf8),
                                                   sonAdres: URL(string: "ftp://nos.nl/a")!)) == .gecersizAdres)
        #expect(await indirHatasi(SahteWebTasiyici(), URL(string: "file:///etc/passwd")!) == .gecersizAdres)

        let html = try await WebIndirici.indir(haberAdresi, tasiyici: SahteWebTasiyici(
            basliklar: ["content-type": "application/xhtml+xml"], govde: Data("<p>één</p>".utf8)))
        #expect(html.icerik == .html("<p>één</p>"))
        #expect(html.sonAdres == haberAdresi)
        let duz = try await WebIndirici.indir(haberAdresi, tasiyici: SahteWebTasiyici(
            basliklar: ["Content-Type": "text/plain; charset=utf-8"], govde: Data("Het regent.".utf8),
            sonAdres: URL(string: "https://nos.nl/yeni")!))
        #expect(duz.icerik == .duz("Het regent."))
        #expect(duz.sonAdres == URL(string: "https://nos.nl/yeni")!)
        let turusuz = try await WebIndirici.indir(haberAdresi, tasiyici: SahteWebTasiyici(
            basliklar: [:], govde: Data("\n  <!doctype html><p>x</p>".utf8)))
        #expect(turusuz.icerik == .html("\n  <!doctype html><p>x</p>"))
    }

    @Test func meta1252Cozulur() async throws {
        var veri = Data(#"<html><head><meta charset="windows-1252"></head><body><p>Twee"#.utf8)
        veri.append(0xEB)
        veri.append(contentsOf: Array("n en drie</p>".utf8))
        #expect(metniCoz(veri, karakterKumesi: nil)?.contains("Tweeën en drie") == true)

        var httpEquiv = Data(#"<meta http-equiv="Content-Type" content="text/html; charset=ISO-8859-1"><p>"#.utf8)
        httpEquiv.append(contentsOf: [0xE9, 0x80])
        #expect(metniCoz(httpEquiv, karakterKumesi: nil)?.hasSuffix("é€") == true)

        // Başlıktaki charset=utf-8 metaya üstün gelir.
        let utf8 = Data(#"<meta charset="windows-1252"><p>Tweeën</p>"#.utf8)
        let cozulen = metniCoz(utf8, karakterKumesi: "utf-8")
        #expect(cozulen?.contains("Tweeën") == true)
        #expect(cozulen?.contains("Ã") == false)

        // Bildirimsiz: UTF-8, olmazsa Windows-1252.
        #expect(metniCoz(Data("één".utf8), karakterKumesi: nil) == "één")
        #expect(metniCoz(Data([0x63, 0x61, 0x66, 0xE9]), karakterKumesi: nil) == "café")

        let indirilen = try await WebIndirici.indir(haberAdresi, tasiyici: SahteWebTasiyici(
            basliklar: ["Content-Type": "text/html"], govde: veri))
        guard case .html(let h) = indirilen.icerik else { Issue.record("html değil"); return }
        #expect(h.contains("Tweeën en drie"))
    }

    @Test func cerezDuvariAtlanir() async {
        let t = SahteWebTasiyici(html: WebOrnekleri.cerezDuvari)
        let g = SahteGonderici([.success(#"{"bloklar":[0]}"#)])
        #expect(await alHatasi(t, gonderici: g) == .metinYok)
    }

    @Test func jsSayfasiMetinYok() async {
        let g = SahteGonderici([.success(#"{"bloklar":[0]}"#)])
        #expect(await alHatasi(SahteWebTasiyici(html: WebOrnekleri.jsSayfasi), gonderici: g) == .metinYok)
        #expect(g.cagri == 0)
        #expect(HTMLAyiklayici.ayikla(WebOrnekleri.jsSayfasi).bloklar.isEmpty)
    }

    @Test func haberAlinir() async throws {
        let g = SahteGonderici([.success(#"{"bloklar":[0]}"#)])
        let s = metniAl(try await WebIceAlma.al(haberAdresi, tasiyici: SahteWebTasiyici(html: WebOrnekleri.haber),
                                                 gonderici: g))
        #expect(s.baslik == "Kinderen fietsen vaker naar school")
        #expect(s.metin == WebOrnekleri.haberParagraflari.joined(separator: "\n\n"))
        #expect(s.adres == haberAdresi)
        #expect(g.cagri == 0)  // güvenli sayfada Haiku'ya gidilmez
    }

    @Test func duzMetinAlinir() async throws {
        let duz = WebOrnekleri.haberParagraflari.joined(separator: "\r\n\r\n")
        let t = SahteWebTasiyici(basliklar: ["Content-Type": "text/plain"], govde: Data(duz.utf8))
        let s = metniAl(try await WebIceAlma.al(haberAdresi, tasiyici: t, gonderici: nil))
        #expect(s.baslik == nil)
        #expect(s.metin == WebOrnekleri.haberParagraflari.joined(separator: "\n\n"))

        let kisa = SahteWebTasiyici(basliklar: ["Content-Type": "text/plain"], govde: Data("Te kort.".utf8))
        #expect(await alHatasi(kisa) == .metinYok)
    }

    @Test func haikuMetinUyduramaz() async throws {
        let sayfa = HTMLAyiklayici.ayikla(WebOrnekleri.guvensiz)
        #expect(sayfa.guvenli == false)
        #expect(sayfa.bloklar.map(\.metin) == WebOrnekleri.guvensizBloklar)

        let uydurma = "Verzonnen zin die nergens op de pagina staat."
        let g = SahteGonderici([.success(#"{"bloklar":[2,0,99,2],"baslik":"Verzonnen titel","metin":"\#(uydurma)"}"#)])
        let s = metniAl(try await WebIceAlma.al(haberAdresi, tasiyici: SahteWebTasiyici(html: WebOrnekleri.guvensiz),
                                                 gonderici: g))
        #expect(g.cagri == 1)
        #expect(s.metin == sayfa.bloklar[0].metin + "\n\n" + sayfa.bloklar[2].metin)
        #expect(!s.metin.contains("Verzonnen"))
        #expect(s.baslik == "Nieuwe stallingen in de stad")
        #expect(s.baslik?.contains("Verzonnen") == false)
        #expect(try WebTemizlemeIstemi.ayristir(#"{"bloklar":[2,0,99,2]}"#, blokSayisi: 3) == [0, 2])
    }

    @Test func haikuHatasindaSezgisel() async throws {
        let sezgisel = HTMLAyiklayici.ayikla(WebOrnekleri.guvensiz).metin
        #expect(sezgisel == WebOrnekleri.guvensizBloklar.joined(separator: "\n\n"))

        let g = SahteGonderici(varsayilan: .failure(YZHatasi.baglantiYok))
        let a = metniAl(try await WebIceAlma.al(haberAdresi, tasiyici: SahteWebTasiyici(html: WebOrnekleri.guvensiz),
                                                 gonderici: g))
        #expect(a.metin == sezgisel)
        #expect(g.cagri == 1)

        let bozuk = SahteGonderici(varsayilan: .success(#"{"bloklar":[]}"#))
        let b = metniAl(try await WebIceAlma.al(haberAdresi, tasiyici: SahteWebTasiyici(html: WebOrnekleri.guvensiz),
                                                 gonderici: bozuk))
        #expect(b.metin == sezgisel)
        #expect(bozuk.cagri == 2)  // .bicim bir kez yeniden denenir

        let c = metniAl(try await WebIceAlma.al(haberAdresi, tasiyici: SahteWebTasiyici(html: WebOrnekleri.guvensiz),
                                                 gonderici: nil))
        #expect(c.metin == sezgisel)
        #expect(c.baslik == "Nieuwe stallingen in de stad")
    }

    @Test func temizlemeIstegi() throws {
        let bloklar = (0..<400).map { i in
            MetinBlogu(tur: i % 7 == 0 ? .baslik : .paragraf,
                       metin: "Blok \(i) " + String(repeating: "lange zin met woorden ", count: 12),
                       baglantiOrani: 0, kap: 1)
        }
        let i = WebTemizlemeIstemi.istek(bloklar: bloklar)
        #expect(i.model == "claude-haiku-5-5")
        #expect(i.maxTokens == 4000)
        #expect(i.dusunme == true)
        #expect(i.efor == "low")
        #expect(i.zamanAsimi == Cozumleme.zamanAsimi)
        guard case .nesne(let s)? = i.jsonSema, case .dizi(let gerekli)? = s["required"],
              case .nesne(let ozellikler)? = s["properties"] else {
            Issue.record("şema nesne değil"); return
        }
        #expect(gerekli == [.yazi("bloklar")])
        #expect(s["additionalProperties"] == .mantik(false))
        #expect(Set(ozellikler.keys) == ["bloklar"])
        #expect(ozellikler["baslik"] == nil)
        #expect(ozellikler["bloklar"] == .nesne(["type": .yazi("array"), "items": .nesne(["type": .yazi("integer")])]))
        for cumle in [
            "Sen bir web sayfasından ana metni seçen bir yardımcısın.",
            "Menü, çerez uyarısı, reklam, paylaşım düğmeleri, yorumlar ve ilgili haber bağlantıları ana metin değildir.",
            "Metni değiştirme; yalnız ana metne ait blokların numaralarını sırayla döndür.",
            "Yalnızca şemaya uyan JSON döndür.",
        ] { #expect(i.system.contains(cumle), "\(cumle)") }

        let satirlar = i.kullanici.split(separator: "\n").filter { $0.first?.isNumber == true }
        #expect(satirlar.count == 300)
        #expect(satirlar.first == "0|b|" + bloklar[0].metin.prefix(160))
        #expect(satirlar[1].hasPrefix("1|p|Blok 1 "))
        for satir in satirlar {
            let parcalar = satir.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
            #expect(parcalar.count == 3)
            #expect(parcalar[2].count <= 160)
        }
        let kisa = WebTemizlemeIstemi.istek(bloklar: [MetinBlogu(tur: .liste, metin: "Een | twee", baglantiOrani: 1, kap: 0),
                                                      MetinBlogu(tur: .alinti, metin: "Drie", baglantiOrani: 0, kap: 0)])
        #expect(kisa.kullanici.contains("0|l|Een | twee"))
        #expect(kisa.kullanici.contains("1|a|Drie"))
    }

    @Test func temizlemeAyristirma() throws {
        #expect(try WebTemizlemeIstemi.ayristir(#"{"bloklar":[5,1,3]}"#, blokSayisi: 6) == [1, 3, 5])
        #expect(throws: YZHatasi.bicim) { try WebTemizlemeIstemi.ayristir(#"{"bloklar":[]}"#, blokSayisi: 3) }
        #expect(throws: YZHatasi.bicim) { try WebTemizlemeIstemi.ayristir(#"{"bloklar":[7,-1]}"#, blokSayisi: 3) }
        #expect(throws: YZHatasi.bicim) { try WebTemizlemeIstemi.ayristir("geen json", blokSayisi: 3) }
        #expect(throws: YZHatasi.bicim) { try WebTemizlemeIstemi.ayristir(#"{"metin":"x"}"#, blokSayisi: 3) }
    }

    @Test func notMetinleri() {
        #expect(iceAlmaNotu(.gecersizAdres) == "Bu bir web adresine benzemiyor. https:// ile başlayan bir bağlantı yapıştır.")
        #expect(iceAlmaNotu(.baglantiYok) == "Bağlantı yok; internet gelince sayfayı indiririm.")
        #expect(iceAlmaNotu(.sunucu(503)) == "Sayfa açılamadı (sunucu yanıtı 503). Bağlantıyı kontrol et.")
        #expect(iceAlmaNotu(.desteklenmeyenTur) == "Bu bağlantı bir web sayfası değil.")
        #expect(iceAlmaNotu(.cokBuyuk) == "Sayfa çok büyük; metni kopyalayıp yapıştırmayı dene.")
        #expect(iceAlmaNotu(.metinYok) == "Bu sayfadan okunacak metin çıkaramadım. Metni kopyalayıp yapıştırmayı dene.")
        #expect(iceAlmaNotu(.guvenliDegil) == "Bu sayfa güvenli bağlantı sunmuyor.")
        #expect(iceAlmaNotu(.adresBulunamadi) == "Bu adres bulunamadı; yazımını kontrol et.")
        #expect(iceAlmaNotu(.acilamadi) == "Sayfa açılamadı. Bağlantıyı kontrol et.")
        #expect(ornekKitaplikNotu == "Örnek kitaplıkta kapalı")
    }

    // MARK: Yalnız https (R3-43)

    @Test func httpOnceHttpsDenenir() async throws {
        let t = SahteWebTasiyici(html: "<p>Het regent.</p>")
        let s = try await WebIndirici.indir(URL(string: "http://nos.nl/a?b=1#c")!, tasiyici: t)
        #expect(t.istekler.count == 1)
        #expect(t.istekler.first?.url == URL(string: "https://nos.nl/a?b=1#c")!)
        #expect(s.sonAdres == URL(string: "https://nos.nl/a?b=1#c")!)
        // Açık 80 kapısı https'te anlamsızdır: düşer. Başka kapı kalır.
        let k = SahteWebTasiyici(html: "<p>x</p>")
        _ = try await WebIndirici.indir(URL(string: "HTTP://nos.nl:80/a")!, tasiyici: k)
        #expect(k.istekler.first?.url == URL(string: "https://nos.nl/a")!)
        let p = SahteWebTasiyici(html: "<p>x</p>")
        _ = try await WebIndirici.indir(URL(string: "http://nos.nl:8080/a")!, tasiyici: p)
        #expect(p.istekler.first?.url == URL(string: "https://nos.nl:8080/a")!)
        // https olduğu gibi gider.
        let h = SahteWebTasiyici(html: "<p>x</p>")
        _ = try await WebIndirici.indir(haberAdresi, tasiyici: h)
        #expect(h.istekler.first?.url == haberAdresi)
    }

    @Test func httpsYoksaSakinNot() async {
        let http = URL(string: "http://school.nl/brief")!
        // Yükseltilmiş denemede TLS hatası ya da 443'te dinleyen yok: düz http'ye düşülmez, tek istek.
        for kod in [URLError.Code.secureConnectionFailed, .serverCertificateUntrusted, .cannotConnectToHost,
                    .appTransportSecurityRequiresSecureConnection] {
            let t = SahteWebTasiyici(hata: URLError(kod))
            #expect(await indirHatasi(t, http) == .guvenliDegil, "\(kod)")
            #expect(t.istekler.count == 1, "\(kod)")
            #expect(t.istekler.first?.url?.scheme == "https", "\(kod)")
        }
        // İnternet yoksa yükseltilmiş denemede de bağlantı yok (kendiliğinden yeniden denenir).
        #expect(await indirHatasi(SahteWebTasiyici(hata: URLError(.notConnectedToInternet)), http) == .baglantiYok)
    }

    @Test func httpYonlendirmesiGuvenliDegil() async {
        let t = SahteWebTasiyici(govde: Data("<p>x</p>".utf8), sonAdres: URL(string: "http://nos.nl/oud")!)
        #expect(await indirHatasi(t) == .guvenliDegil)
        // N1: taşıyıcı http yönlendirmesini izlemeden reddederse de `.guvenliDegil` (`.gecersizAdres` değil).
        #expect(await indirHatasi(SahteWebTasiyici(hata: WebTasiyiciHatasi.guvensizYonlendirme)) == .guvenliDegil)
        #expect(await indirHatasi(SahteWebTasiyici(hata: WebTasiyiciHatasi.cokBuyuk)) == .cokBuyuk)
    }

    @Test func httpsAdresiHttpyeDusmez() throws {
        // N1 nit: https biçimi kurulamazsa http'ye düşülmez, `.gecersizAdres` atılır.
        let (a, y) = try WebIndirici.httpsAdresi(URL(string: "http://nos.nl:80/a?b=1")!)
        #expect(a.absoluteString == "https://nos.nl/a?b=1" && y)
        let (b, z) = try WebIndirici.httpsAdresi(URL(string: "https://nos.nl/a")!)
        #expect(b.absoluteString == "https://nos.nl/a" && !z)
        #expect(throws: IceAlmaHatasi.gecersizAdres) {
            try WebIndirici.httpsAdresi(URL(string: "http://nos.nl/a")!, kur: { _ in nil })
        }
    }

    @Test func agHatalariSiniflanir() async {
        func sinif(_ kod: URLError.Code) async -> IceAlmaHatasi? {
            await indirHatasi(SahteWebTasiyici(hata: URLError(kod)))
        }
        // Yalnız geçici ağ hataları "Bağlantı yok" olur (kendiliğinden yeniden denenir).
        for kod in [URLError.Code.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotConnectToHost,
                    .dataNotAllowed, .internationalRoamingOff, .callIsActive] {
            #expect(await sinif(kod) == .baglantiYok, "\(kod)")
        }
        // TLS, sertifika ve ATS: güvenli bağlantı yok.
        for kod in [URLError.Code.secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
                    .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid, .clientCertificateRejected,
                    .clientCertificateRequired, .appTransportSecurityRequiresSecureConnection] {
            #expect(await sinif(kod) == .guvenliDegil, "\(kod)")
        }
        // Bilinmeyen sunucu: yazım.
        for kod in [URLError.Code.cannotFindHost, .dnsLookupFailed] {
            #expect(await sinif(kod) == .adresBulunamadi, "\(kod)")
        }
        // Geri kalanlar yeniden denemeyle düzelmez: sakin, kendiliğinden yinelenmeyen not.
        for kod in [URLError.Code.badServerResponse, .cannotParseResponse, .zeroByteResource,
                    .cannotDecodeContentData, .userAuthenticationRequired, .resourceUnavailable] {
            #expect(await sinif(kod) == .acilamadi, "\(kod)")
        }
    }
}
