import Foundation
import Testing
@testable import PlaatjeCore

private func sozcukSayisi(_ s: String) -> Int { s.split(whereSeparator: \.isWhitespace).count }

@Suite struct HTMLAyiklayiciTests {
    @Test func haberAyiklanir() {
        let a = HTMLAyiklayici.ayikla(WebOrnekleri.haber)
        #expect(a.metin == WebOrnekleri.haberParagraflari.joined(separator: "\n\n"))
        for yok in ["Accepteer cookies", "cookies", "Lees ook", "Nieuws", "Sport", "Weerbericht", "uitzendingen",
                    "Copyright", "Deel dit artikel", "script", "stijl", "Commentaar", "&nbsp;", "&#x27;", "<"] {
            #expect(!a.metin.contains(yok), "\(yok)")
        }
        #expect(a.baslik == "Kinderen fietsen vaker naar school")
        #expect(a.guvenli == true)
        #expect(a.bloklar.first?.tur == .baslik)
        #expect(a.secilen == Array(0...5))
        #expect(a.bloklar.allSatisfy { $0.baglantiOrani == 0 })  // paylaşım kutusu Haiku'ya da gitmez
        #expect(sozcukSayisi(a.metin) >= 150)
    }

    @Test func makalesizBlog() {
        let a = HTMLAyiklayici.ayikla(WebOrnekleri.blog)
        #expect(a.metin == WebOrnekleri.blogTekst.joined(separator: "\n\n"))
        #expect(!a.metin.contains("Gent"))
        #expect(!a.metin.contains("Archief"))
        let secilenKaplar = Set(a.secilen.map { a.bloklar[$0].kap })
        #expect(secilenKaplar.count == 1)
        // Kenar çubuğunun blokları da var ama seçilmedi; bağlantı oranları yüksek.
        let kenar = a.bloklar.indices.filter { !a.secilen.contains($0) }
        #expect(!kenar.isEmpty)
        #expect(kenar.allSatisfy { a.bloklar[$0].baglantiOrani > 0.9 })
        #expect(a.guvenli == false)  // < 150 sözcük
    }

    @Test func baslikSirasi() {
        let govde = "<body><h1>Kop uit de pagina</h1><p>Een korte tekst met wat woorden.</p></body>"
        let og = #"<html><head><meta property="og:title" content="Titel &amp; meer | NOS"><title>Ander - Site</title></head>"#
        #expect(HTMLAyiklayici.ayikla(og + govde).baslik == "Titel & meer")
        let ogSonra = #"<html><head><title>Ander</title><meta content="Eerst og" property="og:title"></head>"#
        #expect(HTMLAyiklayici.ayikla(ogSonra + govde).baslik == "Eerst og")
        #expect(HTMLAyiklayici.ayikla("<html><head><title>Alleen titel</title></head>" + govde).baslik == "Alleen titel")
        #expect(HTMLAyiklayici.ayikla("<html><head><title>  </title></head>" + govde).baslik == "Kop uit de pagina")
        #expect(HTMLAyiklayici.ayikla(govde).baslik == "Kop uit de pagina")
        // Başlık atlanan bir kapta da olsa sayfanındır; svg içindeki <title> sayılmaz.
        let svg = "<svg><title>Logo</title></svg><header><h1>Kop in header</h1></header><p>Tekst van drie woorden.</p>"
        #expect(HTMLAyiklayici.ayikla(svg).baslik == "Kop in header")
        #expect(HTMLAyiklayici.ayikla("<p>Geen kop hier wel tekst.</p>").baslik == nil)
    }

    @Test func sayfaBasligi() {
        #expect(HTMLAyiklayici.sayfaBasligi("Kinderen fietsen vaker naar school | NOS") == "Kinderen fietsen vaker naar school")
        #expect(HTMLAyiklayici.sayfaBasligi("Weer - Het weer in Nederland vandaag") == "Weer - Het weer in Nederland vandaag")
        #expect(HTMLAyiklayici.sayfaBasligi("Fietsen - Nieuws | De Volkskrant") == "Fietsen - Nieuws")
        #expect(HTMLAyiklayici.sayfaBasligi("Een dag — Mijn blog") == "Een dag")
        #expect(HTMLAyiklayici.sayfaBasligi("  Gewoon  een   titel ") == "Gewoon een titel")
        #expect(HTMLAyiklayici.sayfaBasligi(" | NOS") == "| NOS")
    }

    @Test func varliklarCozulur() {
        #expect(HTMLAyiklayici.varliklariCoz("&euml;&#233;&#x27;&hellip;&nbsp;") == "ëé'… ")
        #expect(HTMLAyiklayici.varliklariCoz("a &amp; b &lt;c&gt; &quot;d&quot; &apos;e&apos;") == "a & b <c> \"d\" 'e'")
        #expect(HTMLAyiklayici.varliklariCoz("&mdash;&ndash;&lsquo;&rsquo;&ldquo;&rdquo;&bdquo;&eacute;&iuml;&ouml;&uuml;")
                == "—–‘’“”„éïöü")
        #expect(HTMLAyiklayici.varliklariCoz("&onbekend; &amp &#0; &#xD800; &#99999999; &#;") == "&onbekend; &amp \u{FFFD} \u{FFFD} \u{FFFD} &#;")
        #expect(HTMLAyiklayici.varliklariCoz("&#X41;&#65;") == "AA")
    }

    @Test func hosgoruluTarama() {
        let html = """
        <div><p>Eerste alinea zonder sluittag <b>vet</b> en <i>schuin
        <p>Tweede alinea na een open tag, nog steeds goed.
        <ul><li>Eerste punt van de lijst<li>Tweede punt van de lijst</ul>
        <blockquote><p>Een citaat van een bekende schrijver.</p></blockquote>
        <p>Tekst met <a href="x">een link erin</a> en meer.</p>
        <p>Te kort.</p><p>a <br> b</p>
        <p>Kapotte < tag en 3 < 4 > 2 blijft tekst.</p>
        <p>Woord&shy;afbreking en&#8203;nul hier</p>
        <textarea>Formulier tekst die niet telt</textarea>
        <noscript><p>Zet JavaScript aan om dit te lezen.</p></noscript>
        <template><p>Sjabloon tekst die niet telt.</p></template>
        <iframe src="x"><p>Iframe tekst die niet telt.</p></iframe>
        <div hidden><p>Verborgen tekst die niet telt.</p></div>
        <p>Laatste alinea zonder einde
        """
        let a = HTMLAyiklayici.ayikla(html)
        #expect(a.bloklar.map(\.metin) == [
            "Eerste alinea zonder sluittag vet en schuin",
            "Tweede alinea na een open tag, nog steeds goed.",
            "Eerste punt van de lijst", "Tweede punt van de lijst",
            "Een citaat van een bekende schrijver.",
            "Tekst met een link erin en meer.",
            "Kapotte < tag en 3 < 4 > 2 blijft tekst.",
            "Woordafbreking ennul hier",
            "Laatste alinea zonder einde",
        ])
        #expect(a.bloklar.map(\.tur) == [.paragraf, .paragraf, .liste, .liste, .alinti, .paragraf, .paragraf, .paragraf,
                                         .paragraf])
        let link = a.bloklar[5]
        #expect(link.baglantiOrani > 0.3 && link.baglantiOrani < 0.5)
    }

    @Test func gevseMetinBlokOlur() {
        let a = HTMLAyiklayici.ayikla("<div>Losse tekst in een div zonder alinea.<div>Nog een stuk losse tekst hier.</div></div>")
        #expect(a.bloklar.map(\.metin) == ["Losse tekst in een div zonder alinea.", "Nog een stuk losse tekst hier."])
        #expect(a.bloklar.allSatisfy { $0.tur == .paragraf })
    }

    @Test func atlananKaplar() {
        let html = """
        <body class="met-sidebar-layout"><article>
        <p>Dit is de echte tekst van het artikel hier.</p>
        <div id="comments"><p>Een reactie van een lezer op het artikel.</p></div>
        <div class="newsletter-blok"><p>Schrijf je in voor de nieuwsbrief vandaag.</p></div>
        <div class="advertentie advert"><p>Koop nu de nieuwste schoenen online.</p></div>
        <div class="breadcrumb"><p>Home naar Nieuws naar Binnenland.</p></div>
        <div role="navigation"><p>Ga naar de volgende pagina hier.</p></div>
        <form><p>Vul hier je naam en adres in.</p></form>
        <div class="inhoud"><p>Nog een echte alinea van het artikel.</p></div>
        </article></body>
        """
        let a = HTMLAyiklayici.ayikla(html)
        #expect(a.metin == "Dit is de echte tekst van het artikel hier.\n\nNog een echte alinea van het artikel.")
        // İşaretli kutular, rol ve form: blokları hiç çıkmaz.
        #expect(a.bloklar.map(\.metin) == ["Dit is de echte tekst van het artikel hier.",
                                           "Nog een echte alinea van het artikel."])
    }

    private static let govde = (1...8).map {
        "Alinea \($0) van het echte artikel, met genoeg woorden om goed mee te tellen in de keuze."
    }
    private static var govdeP: String { govde.map { "<p>\($0)</p>" }.joined() }

    @Test func sarmalayiciAnaMetniSilmez() {
        let kenar = #"<div class="sidebar"><p><a href="/a">Meer lezen over fietsen</a> <a href="/b">Archief</a></p></div>"#
        let deel = #"<div class="share-knoppen"><p>Deel dit artikel met je vrienden nu.</p></div>"#
        // Sarmalayıcı işaretli ama ana metni sarıyor: yok sayılır; içteki paylaşım kutusu düşer.
        let makale = #"<div class="layout-with-sidebar"><article>\#(Self.govdeP)\#(deel)</article>\#(kenar)</div>"#
        let a = HTMLAyiklayici.ayikla(makale)
        #expect(a.metin == Self.govde.joined(separator: "\n\n"))
        #expect(!a.bloklar.contains { $0.metin.contains("Deel dit") || $0.metin.contains("Archief") })

        // Sarmalayıcı dışında işaretsiz bir paragraf ya da teaser makale da olsa gövde seçilir (R3-37) ve
        // gövdenin blokları `bloklar`dan hiç düşmez.
        let telif = #"<div class="site-info"><p>Copyright 2026 Bakkerij Jansen, alle rechten voorbehouden.</p></div>"#
        let promo = #"<div class="promo"><p>Gratis verzending vanaf 20 euro.</p></div>"#
        let teaser = #"<div class="meer-verhalen"><article><h3>Ander verhaal</h3><p>Een korte samenvatting van een ander verhaal op de site.</p></article></div>"#
        let duzenler = [
            "telif": makale + telif,
            "genesis": promo + #"<div class="content-sidebar-wrap"><main class="content"><article>\#(Self.govdeP)</article></main>"#
                + #"<aside class="sidebar"><p>Over mij en deze blog.</p></aside></div>"#,
            "teaser": makale + teaser,
        ]
        for (ad, html) in duzenler {
            let b = HTMLAyiklayici.ayikla(html)
            #expect(b.metin == Self.govde.joined(separator: "\n\n"), "\(ad)")
            for p in Self.govde { #expect(b.bloklar.contains { $0.metin == p }, "\(ad)") }
        }
    }

    @Test func sarmalayicidaMakalesizTeaserMetinYok() async {
        // Genesis sarmalayıcısı, <article> yok; kenar çubuğunda teaser: sarılmış gövde aday olamaz, teaser de.
        let teaser = #"<article><h3>Ander nieuws</h3><p>Een korte samenvatting van een ander verhaal op de site.</p></article>"#
        let genesis = #"<div class="content-sidebar-wrap"><div class="content">\#(Self.govdeP)</div>"#
            + #"<div class="sidebar">\#(teaser)</div></div>"#
        // Sayfanın tek metni kenar çubuğundaki kısa bir teaser.
        let yalnizTeaser = #"<div class="app"></div><div class="sidebar">\#(teaser)</div>"#
        for html in [genesis, yalnizTeaser] {
            #expect(HTMLAyiklayici.ayikla(html).metin == "")
            do {
                _ = try await WebIceAlma.al(URL(string: "https://example.nl/a")!,
                                            tasiyici: SahteWebTasiyici(html: html), gonderici: nil)
                Issue.record("metin bekleniyordu: yok")
            } catch {
                #expect(error == .metinYok)
            }
        }
    }

    @Test func bilesikSinifAdlariDuser() {
        // K1 "içeren" (R3-36): alt dize, büyük/küçük harf duyarsız.
        let adlar = ["navigation", "navbar", "subnav", "submenu", "mainmenu", "navigatie", "post-navigation",
                     "commentlist", "cookiebar", "cookiewall", "CybotCookiebotDialog", "relatedposts",
                     "jp-relatedposts", "sharebar", "socialshare", "advertentie"]
        #expect(adlar.count == 16)
        for ad in adlar {
            let html = #"<article>\#(Self.govdeP)<div class="\#(ad)"><p>Dit hoort niet bij het artikel zelf.</p></div></article>"#
            let a = HTMLAyiklayici.ayikla(html)
            #expect(a.metin == Self.govde.joined(separator: "\n\n"), "\(ad)")
            #expect(!a.bloklar.contains { $0.metin.contains("hoort niet") }, "\(ad)")
        }
    }

    @Test func isaretliKutudakiMakaleAdayDegil() {
        let teaser = #"<article><h3>Ander nieuws</h3><p>Een korte samenvatting van een ander verhaal op de site.</p></article>"#
        let beklenen = Self.govde.joined(separator: "\n\n")
        // <main> içinde ilgili haberler kutusundaki teaser <article>.
        let ic = HTMLAyiklayici.ayikla("<main>\(Self.govdeP)<div class=\"related\">\(teaser)</div></main>")
        #expect(ic.metin == beklenen)
        // <main> dışında kenar çubuğundaki teaser <article>.
        let dis = HTMLAyiklayici.ayikla("<main>\(Self.govdeP)</main><div class=\"sidebar\">\(teaser)</div>")
        #expect(dis.metin == beklenen)
        // Ne article ne main: metin kabı, kenar çubuğundaki uzun bir parçacığı yener.
        let yazi = ["Vandaag fietste ik naar de markt in de stad.", "Het was koud maar zonnig en heel rustig."]
        let bio = String(repeating: "Ik schrijf al jaren over fietsen en reizen door heel Europa. ", count: 5)
        let blog = HTMLAyiklayici.ayikla(#"<div class="post">\#(yazi.map { "<p>\($0)</p>" }.joined())</div>"#
            + #"<div class="sidebar"><div class="widget"><p>\#(bio)</p></div></div>"#)
        #expect(blog.metin == yazi.joined(separator: "\n\n"))
    }

    @Test func nosBenzeriSayfa() {
        let a = HTMLAyiklayici.ayikla(WebOrnekleri.nosBenzeri)
        #expect(a.baslik == "Brand bij fabriek in Delfzijl")
        #expect(a.metin == WebOrnekleri.nosMetni)
        for yok in ["opent in nieuw venster", "WhatsApp", "Slide 1 van", "Vorige", "Volgende", "Nieuws", "Sport"] {
            #expect(!a.metin.contains(yok), "\(yok)")
            #expect(!a.bloklar.contains { $0.metin.contains(yok) }, "\(yok)")
        }
    }

    @Test func wikipediaBenzeriSayfa() {
        let a = HTMLAyiklayici.ayikla(WebOrnekleri.wikipediaBenzeri)
        #expect(a.baslik == "Fiets")
        for p in WebOrnekleri.wikiParagraflari { #expect(a.metin.contains(p)) }
        #expect(a.metin.contains("Geschiedenis"))
        for yok in ["Overgenomen van", "oldid", "Hoofdmenu", "Mobiele weergave"] {
            #expect(!a.metin.contains(yok), "\(yok)")
        }
    }

    @Test func kotuNiyetliDerinlikHizli() {
        // Kapsam sınırı (button, td) altında açık kalan <p>/<li> her yeni etikette yığını yeniden yürütmemeli.
        let bas = "<article><p>Een echte zin met genoeg woorden erin.</p><p><button>"
        let girdiler = [
            bas + String(repeating: "<div>", count: 400_000),                              // 2 MB
            "<article><p>Een echte zin met genoeg woorden erin.</p><ul><li><table><td>"
                + String(repeating: "<li>", count: 500_000),                               // 2 MB
            "<article><p>Een echte zin met genoeg woorden erin.</p>"
                + String(repeating: "<span>", count: 330_000) + "</nope>",                 // derin satır içi
        ]
        for girdi in girdiler {
            let saat = ContinuousClock()
            var a: WebAyiklama?
            let sure = saat.measure { a = HTMLAyiklayici.ayikla(girdi) }
            // Cömert sınır (R4-8): doğrusal tarama yerelde < 1 sn; ikinci dereceden olsa dakikalar sürer. Paylaşılan
            // CI makinesinde (Linux, swift:6.2, paralel testler) doğrusal hâli 12 sn ölçüldü (`tas-3b`).
            #expect(sure < .seconds(30), "\(sure)")
            #expect(a?.metin == "Een echte zin met genoeg woorden erin.")
        }
        // Derinlik sınırı: 512'den derin öğeler açılmaz ama metinleri kalır.
        let derin = String(repeating: "<div>", count: 2000) + "<p>Diep in de boom staat tekst.</p>"
        #expect(HTMLAyiklayici.ayikla(derin).metin == "Diep in de boom staat tekst.")
    }

    @Test func iptalEdilenTaramaDurur() async {
        let buyuk = String(repeating: "<div><p>Een zin met wat woorden erin.</p></div>", count: 50_000)
        let gorev = Task { () -> WebAyiklama in
            while !Task.isCancelled { await Task.yield() }
            return HTMLAyiklayici.ayikla(buyuk)
        }
        gorev.cancel()
        let a = await gorev.value
        #expect(a.bloklar.isEmpty && a.metin.isEmpty && a.guvenli == false)
        #expect(!HTMLAyiklayici.ayikla(buyuk).bloklar.isEmpty)  // iptalsiz tam tarar
    }

    @Test func makaleVeAnaBolum() {
        let html = """
        <main><p>Inleiding van de hoofdsectie met genoeg woorden.</p>
        <article><p>Korte teaser over iets anders hier.</p></article>
        <article><p>Het lange artikel begint hier met veel woorden en zinnen die de lezer bezighouden.</p>
        <p>En het gaat nog verder met nog meer woorden voor de lezer.</p></article></main>
        <div><p>Buiten de hoofdsectie staat ook nog wat tekst.</p></div>
        """
        let a = HTMLAyiklayici.ayikla(html)
        #expect(a.secilen.map { a.bloklar[$0].metin } == [
            "Het lange artikel begint hier met veel woorden en zinnen die de lezer bezighouden.",
            "En het gaat nog verder met nog meer woorden voor de lezer."])
        let anaBolum = HTMLAyiklayici.ayikla(html.replacingOccurrences(of: "article", with: "section"))
        #expect(anaBolum.secilen.count == 4)
        #expect(!anaBolum.metin.contains("Buiten"))
    }

    @Test func baslikIlkBloktaYinelenmez() {
        let govde = String(repeating: "Een zin met een paar woorden. ", count: 8)
        let a = HTMLAyiklayici.ayikla("<title>Mijn titel - Site</title><article><h1>Mijn  titel</h1><p>\(govde)</p></article>")
        #expect(a.baslik == "Mijn titel")
        #expect(a.metin == govde.trimmingCharacters(in: .whitespaces))
        let b = HTMLAyiklayici.ayikla("<title>Iets anders</title><article><h1>Mijn titel</h1><p>\(govde)</p></article>")
        #expect(b.metin.hasPrefix("Mijn titel\n\n"))
    }

    @Test func bosVeTuhafGirdi() {
        for girdi in ["", "<", "<<<>>>", "</p></div>", "<!--", "<script>", "<p", "&", "<a href='x", "<!DOCTYPE"] {
            let a = HTMLAyiklayici.ayikla(girdi)
            #expect(a.metin.isEmpty, "\(girdi)")
            #expect(a.guvenli == false)
        }
        let derin = String(repeating: "<div>", count: 5000) + "<p>Diep in de boom staat tekst.</p>"
        #expect(HTMLAyiklayici.ayikla(derin).metin == "Diep in de boom staat tekst.")
    }
}
