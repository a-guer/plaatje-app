import Foundation
import Testing
@testable import PlaatjeCore

@Suite struct SVGTemizleyiciTests {
    @Test func scriptVeOlayAtilir() throws {
        let c = try svgTemizle(#"<svg viewBox="0 0 512 512"><script>x()</script><circle cx="1" cy="1" r="2" onload="y()"/></svg>"#)
        #expect(!c.contains("script"))
        #expect(!c.contains("onload"))
        #expect(c.contains("<circle"))
        #expect(c.contains(#"xmlns="http://www.w3.org/2000/svg""#))
    }

    @Test func disBaglantiAtilir() throws {
        let c = try svgTemizle(##"<svg viewBox="0 0 1 1"><defs><g id="a"/></defs><use href="https://x/y.svg#a"/><image href="https://x/i.png"/><use href="#a"/><use xlink:href="javascript:x()"/><use xlink:href="#a"/></svg>"##)
        #expect(!c.contains("https://"))
        #expect(!c.contains("<image"))
        #expect(!c.contains("javascript"))
        #expect(c.contains(##"<use href="#a"/>"##))
        // xmlns:xlink atıldığı için xlink:href SVG 2 biçimine (href) çevrilir; çıktı iyi biçimli kalır.
        #expect(!c.contains("xlink"))
        #expect(c.components(separatedBy: ##"<use href="#a"/>"##).count - 1 == 2)
    }

    @Test func xlinkHrefHrefOlur() throws {
        let c = try svgTemizle(##"<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 1 1"><path id="a" d="M0 0h1"/><use xlink:href="#a"/><use href="#a" xlink:href="#b"/></svg>"##)
        #expect(!c.contains("xlink"))
        #expect(c.contains(##"<use href="#a"/>"##))
        // İkisi birden varsa yalnız href kalır (yinelenen öznitelik XML'i bozardı).
        #expect(!c.contains("#b"))
        #expect(c.components(separatedBy: "href=").count - 1 == 2)
        // Çıktı yeniden temizlenebilir (iyi biçimli).
        #expect(throws: Never.self) { try svgTemizle(c) }
    }

    @Test func foreignObjectAtilir() throws {
        let c = try svgTemizle(#"<svg viewBox="0 0 1 1"><foreignObject><div>merhaba<circle r="1"/></div></foreignObject><rect width="1" height="1"/></svg>"#)
        #expect(!c.contains("foreignObject"))
        #expect(!c.contains("div"))
        #expect(!c.contains("circle"))
        #expect(c.contains("<rect"))
    }

    @Test func disUrlAtilir() throws {
        let c = try svgTemizle(##"<svg viewBox="0 0 1 1"><rect fill="url(https://x)" stroke="url(#g)" width="1"/></svg>"##)
        #expect(!c.contains("fill="))
        #expect(!c.contains("https"))
        #expect(c.contains(##"stroke="url(#g)""##))
    }

    @Test func viewBoxYoksaHata() {
        #expect(throws: YZHatasi.bicim) { try svgTemizle(#"<svg><rect width="1"/></svg>"#) }
    }

    @Test func kokSvgDegilseHata() {
        #expect(throws: YZHatasi.bicim) { try svgTemizle(#"<g viewBox="0 0 1 1"/>"#) }
    }

    @Test func bozukXmlHata() {
        #expect(throws: YZHatasi.bicim) { try svgTemizle(#"<svg viewBox="0 0 1 1"><rect></svg>"#) }
    }

    @Test func dengesizXmlHata() {
        for ham in [#"<svg viewBox="0 0 1 1"><g><rect/></svg>"#,
                    #"<svg viewBox="0 0 1 1"><rect/>"#,
                    #"<svg viewBox="0 0 1 1"><script><b></script></svg>"#,
                    #"<svg viewBox="0 0 1 1"><rect></svg>"#] {
            #expect(throws: YZHatasi.bicim, "\(ham)") { try svgTemizle(ham) }
        }
    }

    @Test func buyukGirdiReddedilir() {
        let dolgu = String(repeating: "a", count: 205_000)
        #expect(throws: YZHatasi.bicim) {
            try svgTemizle(#"<svg viewBox="0 0 1 1"><rect id="\#(dolgu)"/></svg>"#)
        }
    }

    @Test func degerlerKacirilirVeSirayaUyulur() throws {
        let c = try svgTemizle(#"<svg viewBox="0 0 1 1"><!-- yorum --><g transform="a&amp;b&quot;c" id="a&amp;b"><circle r="1"/><rect width="2"/></g><style>x{}</style></svg>"#)
        #expect(c.contains(#"transform="a&amp;b&quot;c""#))
        #expect(!c.contains("id="))  // düz olmayan kimlik atılır (R29)
        #expect(!c.contains("yorum"))
        #expect(!c.contains("style"))
        let ic = c.range(of: "<circle")!.lowerBound
        let dik = c.range(of: "<rect")!.lowerBound
        #expect(ic < dik)
    }

    @Test func buyukKucukHarfDuyarli() throws {
        let c = try svgTemizle(#"<svg viewBox="0 0 1 1"><defs><clipPath id="k"><rect width="1" height="1"/></clipPath></defs><g clip-path="url(#k)" CLASS="x" onclick="y"/></svg>"#)
        #expect(c.contains("<clipPath"))
        #expect(c.contains("</clipPath>"))
        #expect(c.contains(##"clip-path="url(#k)""##))
        #expect(!c.contains("CLASS"))
        #expect(!c.contains("onclick"))
    }

    private func oznitelikler(_ nitelik: String, _ deger: String) throws -> String {
        var c = "<svg viewBox=\"0 0 1 1\"><rect "
        c += nitelik + "=\"" + deger + "\"/></svg>"
        return try svgTemizle(c)
    }

    @Test func cssKacisiylaUrlAtilir() throws {
        #expect(!(try oznitelikler("fill", #"\75 rl(http://evil/x.svg#g)"#)).contains("fill="))
        #expect(!(try oznitelikler("fill", #"u\rl(http://evil/x.svg#g)"#)).contains("fill="))
        #expect(!(try oznitelikler("clip-path", #"\55 RL(https://evil/c.svg#c)"#)).contains("clip-path="))
        #expect(!(try oznitelikler("id", #"a\b"#)).contains("id="))
    }

    @Test func gecerliBoyaDegerleriKalir() throws {
        for (ad, d) in [("fill", "url(#g1)"), ("fill", "url(#g1) #fff"), ("fill", "#A0b"),
                        ("fill", "rgb(10, 20%, 30)"), ("stroke", "none"), ("fill", "currentColor"),
                        ("stroke", "#23302A"), ("fill", "RGBA(1,2,3,0.5)"), ("fill", " red ")] {
            let c = try oznitelikler(ad, d)
            #expect(c.contains("\(ad)=\""), "\(ad)=\(d)")
        }
    }

    @Test func gecersizBoyaDegerleriAtilir() throws {
        for (ad, d) in [("fill", "src(http://x)"), ("fill", "image-set('a' 1x)"), ("fill", "url(#g) url(http://x)"),
                        ("fill", "#12"), ("fill", "rgb(1,2,var(--x))"), ("stroke", "url(#a b)"),
                        ("fill", "expression(x)"), ("fill", "url(#g) src(x)")] {
            let c = try oznitelikler(ad, d)
            #expect(!c.contains("\(ad)=\""), "\(ad)=\(d)")
        }
    }

    @Test func gercekCizimlerTemizlenir() throws {
        let klasor = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/tasarim/ornek-svg")
        let dosyalar = try FileManager.default.contentsOfDirectory(atPath: klasor.path)
            .filter { $0.hasSuffix(".svg") }.sorted()
        #expect(dosyalar.count >= 29)
        var oranlar: [Double] = []
        var enCokSayilan = 0
        for ad in dosyalar {
            let ham = try String(contentsOf: klasor.appendingPathComponent(ad), encoding: .utf8)
            let c = try svgTemizle(ham)
            #expect(c.contains("<path") || c.contains("<circle") || c.contains("<rect"), "\(ad)")
            let oran = Double(c.count) / Double(ham.count)
            #expect(oran >= 0.5, "\(ad) oran \(oran)")
            oranlar.append(oran)
            enCokSayilan = max(enCokSayilan, c.components(separatedBy: "<").count - 1 - c.components(separatedBy: "</").count + 1)
            #expect(!c.contains("<use"), "\(ad)")
        }
        print("OLCUM en çok öğe=\(enCokSayilan) (sınır \(enCokOge))")
        print("OLCUM oran min=\(oranlar.min() ?? 0) ort=\(oranlar.reduce(0, +) / Double(max(oranlar.count, 1))) n=\(oranlar.count)")
    }

    // MARK: <use> sınırı: iç içe başvuru üstel çizim işi yaratamaz (yerel çözücü ve WebKit).

    private func kullanimlar(_ n: Int) -> String {
        let u = String(repeating: ##"<use href="#a"/>"##, count: n)
        return ##"<svg viewBox="0 0 1 1"><defs><path id="a" d="M0 0h1"/></defs>"## + u + "</svg>"
    }

    @Test func useSayisiSinirli() throws {
        _ = try svgTemizle(kullanimlar(64))
        #expect(throws: YZHatasi.bicim) { try svgTemizle(kullanimlar(65)) }
    }

    @Test func useHedefindeUseOlamaz() {
        // Üstel yelpaze: her katman bir öncekini iki kez çağırır.
        let yelpaze = ##"<svg viewBox="0 0 1 1"><defs><path id="a" d="M0 0h1"/><g id="b"><use href="#a"/><use href="#a"/></g><g id="c"><use href="#b"/><use href="#b"/></g></defs><use href="#c"/></svg>"##
        #expect(throws: YZHatasi.bicim) { try svgTemizle(yelpaze) }
        // Hedef doğrudan bir <use>.
        let zincir = ##"<svg viewBox="0 0 1 1"><path id="a" d="M0 0h1"/><use id="b" href="#a"/><use xlink:href="#b"/></svg>"##
        #expect(throws: YZHatasi.bicim) { try svgTemizle(zincir) }
        // Kendini içeren grup (döngü).
        let dongu = ##"<svg viewBox="0 0 1 1"><g id="a"><use href="#a"/></g></svg>"##
        #expect(throws: YZHatasi.bicim) { try svgTemizle(dongu) }
        // Aynı kimlik iki kez: herhangi biri <use> içeriyorsa red (çözücü hangisini seçerse seçsin).
        let ikiz = ##"<svg viewBox="0 0 1 1"><path id="a" d="M0 0h1"/><g id="a"><use href="#x"/></g><use href="#a"/></svg>"##
        #expect(throws: YZHatasi.bicim) { try svgTemizle(ikiz) }
    }

    @Test func duzUseKalir() throws {
        // Hedefi <use> içermeyen grup: tek katman, doğrusal iş.
        let c = try svgTemizle(##"<svg viewBox="0 0 1 1"><defs><g id="a"><path d="M0 0h1"/><circle r="1"/></g></defs><use href="#a"/><use href="#a" x="1"/></svg>"##)
        #expect(c.components(separatedBy: "<use").count - 1 == 2)
    }

    @Test func atilanAgactakiUseSayilmaz() throws {
        // foreignObject altındaki <use> çıktıya girmez; ne sayılır ne hedef denetlenir.
        let atilan = String(repeating: ##"<use href="#a"/>"##, count: 80)
        _ = try svgTemizle(##"<svg viewBox="0 0 1 1"><path id="a" d="M0 0h1"/><foreignObject>"## + atilan + "</foreignObject></svg>")
    }

    @Test func yuzdeKodluHedefAtilir() throws {
        // `#%61` bazı çözücülerde `#a` olur; düz kimlik dışındaki parçalar bağlantısız bırakılır.
        let c = try svgTemizle(##"<svg viewBox="0 0 1 1"><g id="a"><use href="#b"/></g><path id="b" d="M0 0h1"/><use href="#%61"/><use href="#a b"/></svg>"##)
        #expect(!c.contains("%61"))
        #expect(!c.contains(##"href="#a b""##))
    }

    // MARK: clipPath zinciri ve öğe sınırı (R29). Girdiler gözden geçirenin yoklama paketinden.

    /// use → g → rect[clip-path] → clipPath → use → … (20 katman, yelpaze 2).
    private func clipYelpazesi(_ n: Int) -> String {
        var z = "<svg viewBox='0 0 1 1'><defs><path id='g0' d='M0 0h1'/>"
        for k in 1...n {
            z += "<clipPath id='c\(k-1)'><use href='#g\(k-1)'/></clipPath>"
            z += "<g id='g\(k)'><rect width='1' height='1' clip-path='url(#c\(k-1))'/><rect width='1' height='1' clip-path='url(#c\(k-1))'/></g>"
        }
        return z + "</defs><use href='#g\(n)'/></svg>"
    }

    /// <use>'suz zincir: her clipPath bir öncekiyle kırpılmış iki dikdörtgen taşır.
    private func clipZinciri(_ n: Int) -> String {
        var y = "<svg viewBox='0 0 1 1'><defs><clipPath id='k0'><rect width='1' height='1'/></clipPath>"
        for k in 1...n {
            y += "<clipPath id='k\(k)'><rect width='1' height='1' clip-path='url(#k\(k-1))'/><rect width='1' height='1' clip-path='url(#k\(k-1))'/></clipPath>"
        }
        return y + "</defs><rect width='1' height='1' clip-path='url(#k\(n))'/></svg>"
    }

    @Test func clipPathIcindeUseReddedilir() {
        #expect(throws: YZHatasi.bicim) { try svgTemizle(clipYelpazesi(20)) }
        #expect(throws: YZHatasi.bicim) { try svgTemizle(clipYelpazesi(1)) }
        // Doğrudan: tek katman bile.
        let tek = ##"<svg viewBox="0 0 1 1"><path id="a" d="M0 0h1"/><clipPath id="c"><g><use href="#a"/></g></clipPath><rect width="1" clip-path="url(#c)"/></svg>"##
        #expect(throws: YZHatasi.bicim) { try svgTemizle(tek) }
    }

    @Test func clipPathZinciriKoparilir() throws {
        // clipPath alt ağacında (kendisi dahil) clip-path atılır: zincir tek katmana iner.
        let c = try svgTemizle(clipZinciri(20))
        #expect(c.components(separatedBy: "clip-path=").count - 1 == 1)
        #expect(c.hasSuffix(##"<rect clip-path="url(#k20)" height="1" width="1"/></svg>"##))
        let oz = try svgTemizle(##"<svg viewBox="0 0 1 1"><clipPath id="a"><rect width="1"/></clipPath><clipPath id="b" clip-path="url(#a)"><rect width="1"/></clipPath><rect width="1" clip-path="url(#b)"/></svg>"##)
        #expect(!oz.contains(##"id="b" clip-path"##) && !oz.contains(##"clip-path="url(#a)""##))
        // clipPath dışındaki kırpma ve clipPath'ten sonraki öğeler etkilenmez.
        #expect(oz.contains(##"<rect clip-path="url(#b)""##))
    }

    @Test func ogeSayisiSinirli() throws {
        func belge(_ n: Int) -> String {  // kök dahil n öğe
            ##"<svg viewBox="0 0 1 1">"## + String(repeating: "<rect/>", count: n - 1) + "</svg>"
        }
        _ = try svgTemizle(belge(enCokOge))
        #expect(throws: YZHatasi.bicim) { try svgTemizle(belge(enCokOge + 1)) }
        // Atılan alt ağaç sayılmaz.
        let atilan = String(repeating: "<rect/>", count: enCokOge)
        _ = try svgTemizle(##"<svg viewBox="0 0 1 1"><foreignObject>"## + atilan + "</foreignObject><rect/></svg>")
    }

    @Test func duzOlmayanKimlikAtilir() throws {
        let c = try svgTemizle(##"<svg viewBox="0 0 1 1"><g id="a b"><rect width="1"/></g><g id="a "><use href="#x"/></g><use href="#a"/><rect id="ok-1.x:y_z" width="1"/></svg>"##)
        #expect(!c.contains(##"id="a b""##))
        #expect(!c.contains(##"id="a ""##))
        #expect(c.contains(##"id="ok-1.x:y_z""##))
    }

    // MARK: clip-path hedefi (Görev 10 incelemesi M1)

    @Test func clipPathHedefiClipPathOlmali() throws {
        // Hedef bir <g>, bir <rect>, yok ya da sonradan tanımlanan bir clipPath.
        let c = try svgTemizle(##"<svg viewBox="0 0 1 1"><g id="g"><rect id="r" width="1"/></g><rect width="1" clip-path="url(#g)"/><rect width="1" clip-path="url(#r)"/><rect width="1" clip-path="url(#yok)"/><rect height="1" clip-path="url(#sonra)"/><clipPath id="sonra"><rect width="1"/></clipPath></svg>"##)
        #expect(!c.contains("url(#g)"))
        #expect(!c.contains("url(#r)"))
        #expect(!c.contains("url(#yok)"))
        #expect(c.contains(##"<rect clip-path="url(#sonra)" height="1"/>"##))
        #expect(c.components(separatedBy: "clip-path=").count - 1 == 1)
        // Atılan öğe sonrası kalan çıktı bozulmaz: kalan öznitelikler ve kapanışlar yerinde.
        #expect(c.contains(##"<rect width="1"/><rect width="1"/><rect width="1"/>"##))
        // Hedef id'si atılan alt ağaçta olan clipPath sayılmaz.
        let d = try svgTemizle(##"<svg viewBox="0 0 1 1"><foreignObject><clipPath id="f"><rect/></clipPath></foreignObject><rect clip-path="url(#f)"/></svg>"##)
        #expect(!d.contains("clip-path"))
        // "none" geçerlidir; boya değeri clip-path olamaz.
        let e = try svgTemizle(##"<svg viewBox="0 0 1 1"><rect clip-path="none"/><rect clip-path="red"/></svg>"##)
        #expect(e.contains(##"<rect clip-path="none"/>"##))
        #expect(!e.contains("red"))
        // Aynı kimlik hem clipPath hem başka öğedeyse hedef belirsizdir: atılır.
        let f = try svgTemizle(##"<svg viewBox="0 0 1 1"><g id="c"/><clipPath id="c"><rect/></clipPath><rect clip-path="url(#c)"/></svg>"##)
        #expect(!f.contains("clip-path"))
    }
}
