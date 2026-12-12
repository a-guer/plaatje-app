import Foundation
import Testing
@testable import PlaatjeCore

@Suite struct IsaretlemeTests {
    @Test func paragraflarVeBaslik() {
        let x = xhtmlMetni("<html><head><title>X</title></head><body><h1>Hoofdstuk 1</h1><p>Het  regent.</p><p>Ayşe <i>fietst</i>.</p></body></html>")
        #expect(x.metin == "Hoofdstuk 1\n\nHet regent.\n\nAyşe fietst.")
        #expect(x.ilkBaslik == "Hoofdstuk 1")
    }

    @Test func htmlVarliklari() {
        let x = xhtmlMetni("<p>caf&eacute; &amp; &#233;&#xE9; a&nbsp;b &hellip; &raquo; &onbekend;</p>")
        #expect(x.metin == "café & éé a b … » &onbekend;")
    }

    @Test func plan3VarlikKurallariKorunur() {
        #expect(varliklariCoz("&#128;&#0;&bdquo;&amp") == "€\u{FFFD}„&amp")
        // Tablo genişledi; Plan 3'ün yolu da aynı çözücüyü kullanır.
        #expect(varliklariCoz("&laquo;&bull;&euro;&copy;&Eacute;&Uuml;&ccedil;&ntilde;") == "«•€©ÉÜçñ")
        #expect(HTMLAyiklayici.varliklariCoz("&middot;&trade;") == "·™")
    }

    @Test func kapanmamisEtiketler() {
        #expect(xhtmlMetni("<p>een<p>twee<br>drie").metin == "een\n\ntwee\ndrie")
    }

    @Test func yorumBetikStilCdata() {
        let x = xhtmlMetni("<body><!-- <p>x</p> --><script>if (a<b) {}</script><style>p{}</style><p><![CDATA[x < y]]></p></body>")
        #expect(x.metin == "x < y")
    }

    @Test func rubyVeDipnot() {
        let x = xhtmlMetni("<p>kat<sup><a href=\"#n1\">1</a></sup> en <a epub:type=\"noteref\" href=\"#n1\">[2]</a>hond <ruby>漢<rt>kan</rt></ruby></p>")
        #expect(x.metin == "kat en hond 漢")
        #expect(xhtmlMetni("<p>E=mc<sup>twee</sup> en<sup>[12]</sup> x<sup>†</sup></p>").metin == "E=mctwee en x")
    }

    @Test func ustSimgelerKalir() {
        // R4-31: yalnız açıkça dipnot olan üst simge atılır; üsler Unicode üst simge, sıra ekleri düz metin olur.
        #expect(xhtmlMetni("<p>12 m<sup>2</sup>.</p>").metin == "12 m².")
        #expect(xhtmlMetni("<p>a<sup>2</sup> + b<sup>2</sup> = c<sup>2</sup></p>").metin == "a² + b² = c²")
        #expect(xhtmlMetni("<p>10<sup>3</sup> en x<sup>n</sup> en s<sup>-1</sup></p>").metin == "10³ en xⁿ en s⁻¹")
        #expect(xhtmlMetni("<p>de 1<sup>e</sup> en 2<sup>de</sup> en 1<sup>ste</sup> klas</p>").metin
            == "de 1e en 2de en 1ste klas")
        // Parçalı bağlantı içinde ama işaret biçiminde olmayan metin de kalır.
        #expect(xhtmlMetni("<p><a href=\"#h2\">zie <sup>hoofdstuk</sup></a></p>").metin == "zie hoofdstuk")
    }

    @Test func notVerwijzingenAtilir() {
        let girdiler = [
            "tekst<sup epub:type=\"noteref\">3</sup> meer",
            "tekst<sup role=\"doc-noteref\">4</sup> meer",
            "tekst<sup class=\"footnote-ref\">5</sup> meer",
            "tekst<sup class=\"fnref\">x1</sup> meer",
            "tekst<a href=\"#fn6\"><sup>6</sup></a> meer",
            "tekst<sup><a href=\"noten.xhtml#fn7\">7</a></sup> meer",
            "tekst<a role=\"doc-noteref\" href=\"#fn1\">1</a> meer",
            "tekst<sup><a role=\"doc-noteref\" href=\"#fn1\">12</a></sup> meer",
            "tekst<sup>[8]</sup> meer",
            "tekst<sup>(a)</sup> meer",
            "tekst<sup>*</sup> meer",
            "tekst<sup>‡‡</sup> meer",
        ]
        for g in girdiler { #expect(xhtmlMetni("<p>\(g)</p>").metin == "tekst meer", "\(g)") }
    }

    @Test func gorunmezKarakterler() {
        #expect(xhtmlMetni("<p>verge\u{AD}lijking\u{200B}</p>").metin == "vergelijking")
        // U+200C (bitiştirmeyen) sözcük içinde atılır; U+200D (birleştirici) emoji dizilerini bozmasın diye kalır.
        #expect(xhtmlMetni("<p>of\u{200C}fline 👩\u{200D}💻</p>").metin == "offline 👩\u{200D}💻")
    }

    @Test func etiketOlmayanKucukturIsareti() {
        #expect(xhtmlMetni("<p>3 < 4 en 5 > 2</p>").metin == "3 < 4 en 5 > 2")
    }

    @Test func ozniteliklerVeOnekler() {
        let olaylar = isaretleriTara("<opf:item id='a' href=\"x%20y.xhtml\" media-type=application/xhtml+xml/>")
        #expect(olaylar == [.ac("item", ["id": "a", "href": "x%20y.xhtml", "media-type": "application/xhtml+xml"],
                                kendiKapanir: true)])
        #expect(isaretleriTara("<DC:Title XML:Lang=\"nl\">De &amp; kat</dc:title><br/>")
            == [.ac("title", ["lang": "nl"], kendiKapanir: false), .metin("De & kat"), .kapa("title"),
                .ac("br", [:], kendiKapanir: true)])
        #expect(isaretleriTara("<a href=\"?a=1&amp;b=2\">x</a>").first
            == .ac("a", ["href": "?a=1&b=2"], kendiKapanir: false))
    }

    @Test func kapanmayanYapilar() {
        // Kapanmayan yorum ilk `>`de, o da yoksa yalnız `<!--` simgesiyle biter; ardındaki metin kalır.
        #expect(isaretleriTara("a<!-- b <p>c") == [.metin("a"), .metin("c")])
        #expect(isaretleriTara("a<!-- b") == [.metin("a"), .metin(" b")])
        #expect(isaretleriTara("<!-->x<!--->y") == [.metin("x"), .metin("y")])
        // Kapanmayan betik boştur; tarama açılış etiketinden sonra sürer.
        #expect(isaretleriTara("<script>x<y") == [.ac("script", [:], kendiKapanir: false), .kapa("script"),
                                                  .metin("x")])
        #expect(xhtmlMetni("<p>een</p><!-- verdwaald <p>twee</p><p>drie</p>").metin == "een\n\ntwee\n\ndrie")
        #expect(xhtmlMetni("<p>een</p><script>var x;<p>twee</p>").metin == "een\n\nvar x;\n\ntwee")
        // Diğer kapanmayan yapılar girdinin sonunda biter.
        #expect(isaretleriTara("a<p class=\"x>b") == [.metin("a")])
        #expect(isaretleriTara("a<p class=x") == [.metin("a")])
        #expect(isaretleriTara("<![CDATA[a<b") == [.metin("a<b")])
        #expect(isaretleriTara("<?xml version=\"1.0\"?><!DOCTYPE html><p>a</P>")
            == [.ac("p", [:], kendiKapanir: false), .metin("a"), .kapa("p")])
        #expect(isaretleriTara("<STYLE>a</style >b") == [.ac("style", [:], kendiKapanir: false), .metin("a"),
                                                         .kapa("style"), .metin("b")])
    }

    @Test func kodlamalar() {
        #expect(xmlMetniCoz(Data([0xEF, 0xBB, 0xBF]) + Data("é".utf8)) == "é")
        var utf16 = Data([0xFF, 0xFE])
        utf16.append("<p>é</p>".data(using: .utf16LittleEndian)!)
        #expect(xmlMetniCoz(utf16) == "<p>é</p>")
        var utf16be = Data([0xFE, 0xFF])
        utf16be.append("<p>é</p>".data(using: .utf16BigEndian)!)
        #expect(xmlMetniCoz(utf16be) == "<p>é</p>")
        let bildirimli = Data("<?xml version=\"1.0\" encoding=\"windows-1252\"?><p>".utf8) + Data([0x80, 0xE9])
            + Data("</p>".utf8)
        #expect(xmlMetniCoz(bildirimli).contains("€é"))
        #expect(xmlMetniCoz(Data([0xE9])) == "é")
        #expect(xmlMetniCoz(Data("<?xml version='1.0' encoding='UTF-8'?><p>ë</p>".utf8)).hasSuffix("<p>ë</p>"))
    }

    @Test func bosGovde() {
        let x = xhtmlMetni("<html><body></body></html>")
        #expect(x.metin == "")
        #expect(x.ilkBaslik == nil)
    }

    @Test func govdeVeBas() {
        // Gövde varsa dışı okunmaz; yoksa baş dışında her şey.
        #expect(xhtmlMetni("<html>dis<body><p>ic</p></body>na</html>").metin == "ic")
        #expect(xhtmlMetni("<html><head><title>T</title></head><p>a</p><nav>b</nav><svg><text>c</text></svg></html>").metin == "a")
        // Kapanmamış baş, içerik öğesiyle kapanır.
        #expect(xhtmlMetni("<head><title>T</title><p>a</p>").metin == "a")
    }

    @Test func ilkDoluBaslik() {
        let x = xhtmlMetni("<body><h1><img src=\"k.png\"/></h1><h2>Een <em>mooie</em>&nbsp;dag</h2><h1>Later</h1></body>")
        #expect(x.ilkBaslik == "Een mooie dag")
        let uzun = String(repeating: "langer ", count: 30)
        #expect(xhtmlMetni("<h3>\(uzun)</h3>").ilkBaslik?.count == 80)
        #expect(xhtmlMetni("<h4>Niet</h4><p>x</p>").ilkBaslik == nil)
    }

    @Test func derinlikSiniri() {
        // 512'den derin öğeler açılmaz ama metinleri ve sınırları kalır; derindeki betik yine atlanır.
        let derin = String(repeating: "<div>", count: 2000)
            + "<p>Diep in de boom.</p><script>var x = 1;</script><p>Nog meer.</p>"
        #expect(xhtmlMetni(derin).metin == "Diep in de boom.\n\nNog meer.")
    }

    @Test func tarayiciDogrusal() {
        // R4-10: kapanmamış <div>ler ve açık kalan yorumlar her etikette baştan taramaya yol açmamalı.
        let sozcukler = (0..<40).map { "woord\($0)" }.joined(separator: " ")
        let birim = "<p>" + sozcukler + "</p>"
        // İlk yarıdaki birimlerin ardına 10.000 kapanmamış <div>, ikinci yarıdakilerin ardına 5.000 açık <!--.
        let birimSayisi = 2_000_000 / birim.utf8.count + 1
        let yari = birimSayisi / 2, kalan = birimSayisi - yari
        var parcalar: [String] = []
        var div = 0, yorum = 0
        for i in 0..<birimSayisi {
            parcalar.append(birim)
            if i < yari {
                let k = (i + 1) * 10_000 / yari - i * 10_000 / yari
                parcalar.append(String(repeating: "<div>", count: k)); div += k
            } else {
                let j = i - yari
                let k = (j + 1) * 5_000 / kalan - j * 5_000 / kalan
                parcalar.append(String(repeating: "<!--", count: k)); yorum += k
            }
        }
        let belge = parcalar.joined()
        #expect(belge.utf8.count >= 2_000_000 && div == 10_000 && yorum == 5_000)
        let saat = ContinuousClock()
        var x: XHTMLMetni?
        let sure = saat.measure { x = xhtmlMetni(belge) }
        #expect(sure < .seconds(10), "\(sure)")
        // Açık yorumlar bir sonraki `>`de biter: bütün paragraflar okunur.
        let paragraflar = x?.metin.components(separatedBy: "\n\n") ?? []
        #expect(paragraflar.count == birimSayisi)
        #expect(paragraflar.allSatisfy { $0 == sozcukler })

        // R4-30: tek metin parçasında 8 MB varlık (2 MB, karesel çözücüyü 10 sn içinde yakalamaya yetmez); `>`siz açık
        // yorumlar ve kapanmayan betikler (2 MB).
        let varliklar = "<p>" + String(repeating: "&amp;", count: 1_600_000) + "</p>"
        let yorumlar = String(repeating: "<!-- x ", count: 300_000)
        let betikler = String(repeating: "<script>a ", count: 200_000)
        // Her biri başka önekli kapanmayan betik/stil: ham metin değildir, her etiket yeni bir arama başlatmaz.
        let onekliBetikler = (0..<20_000).map { "<p\($0):script>a " }.joined()
        let onekliStiller = (0..<20_000).map { "<p\($0):style>a " }.joined()
        for (girdi, beklenen) in [(varliklar, String(repeating: "&", count: 1_600_000)),
                                  (yorumlar, Array(repeating: "x", count: 300_000).joined(separator: " ")),
                                  (betikler, Array(repeating: "a", count: 200_000).joined(separator: " ")),
                                  (onekliBetikler, ""), (onekliStiller, "")] {
            var y: XHTMLMetni?
            let s = saat.measure { y = xhtmlMetni(girdi) }
            #expect(s < .seconds(10), "\(s)")
            #expect(y?.metin == beklenen)
        }
    }

    @Test func yollar() {
        #expect(yolCoz(temel: "OEBPS/content.opf", href: "Text/hoofdstuk%201.xhtml#start") == "OEBPS/Text/hoofdstuk 1.xhtml")
        #expect(yolCoz(temel: "OEBPS/Text/a.xhtml", href: "../Images/b.png") == "OEBPS/Images/b.png")
        #expect(yolCoz(temel: "a.opf", href: "../../x.html") == "x.html")
        #expect(yolCoz(temel: "OEBPS/content.opf", href: "/META-INF/./x.xml") == "META-INF/x.xml")
        #expect(yolCoz(temel: "OEBPS/content.opf", href: "./a//b.xhtml") == "OEBPS/a/b.xhtml")
    }
}
