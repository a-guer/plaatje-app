import Foundation

// MARK: Olay akışı

/// Hoşgörülü işaretleme taramasının bir olayı (K9). Adlar küçük harflidir ve ad alanı öneki atılmıştır.
enum IsaretOlayi: Equatable, Sendable {
    case ac(String, [String: String], kendiKapanir: Bool)
    case kapa(String)
    case metin(String)
}

/// XHTML, OPF, nav, NCX ve `container.xml` için hoşgörülü tarayıcı (K9). `XMLParser` değildir: DTD'siz HTML
/// varlıkları, kapanmamış etiketler ve bozuk bildirimler bölümü düşürmez.
///
/// Doğrusaldır (R4-10): kaynak bir kez `[Unicode.Scalar]`'a çevrilir, tarama tamsayı indislerle hep ileri gider.
/// Kapanmayan yapılar geri dönüşsüz biter:
/// - yorum ilk `>`de, o da yoksa yalnız `<!--` simgesiyle (eski tarayıcılar gibi); `<!-->`, `<!--->` boş yorumdur;
/// - `script`/`style` boştur, tarama açılış etiketinden sonra sürer;
/// - tırnak, etiket ve CDATA girdinin sonunda.
/// Başarısız aramalar hatırlanır ("şu indisten sonra yok"), böylece yinelenen açık yapılar yeniden taramaz.
/// - Yorum, `<!DOCTYPE …>` ve `<?…?>` atlanır; `<![CDATA[…]]>` çözülmemiş `.metin` olur.
/// - Etiket başlatmayan `<` (ör. `a < b`) metinde kalır.
/// - Öneksiz `script` ve `style` içeriği tek parça ham metindir (varlıkları çözülmez).
/// - Metin olaylarındaki ve öznitelik değerlerindeki varlıklar çözülür.
func isaretleriTara(_ kaynak: String) -> [IsaretOlayi] {
    var t = IsaretTarayici(Array(kaynak.unicodeScalars))
    t.tara()
    return t.olaylar
}

private struct IsaretTarayici {
    static let hamMetin: Set<String> = ["script", "style"]

    let u: [Unicode.Scalar]
    let n: Int
    var olaylar: [IsaretOlayi] = []
    /// Desen → bu indisten sonra desen yok (başarısız aramanın başlangıcı).
    private var yok: [[Unicode.Scalar]: Int] = [:]
    /// Ham metin öğesi adı → bu indisten sonra geçerli kapanışı yok.
    private var hamSonuYok: [String: Int] = [:]

    init(_ u: [Unicode.Scalar]) { self.u = u; self.n = u.count }

    mutating func tara() {
        var i = 0, metinBasi = 0
        while i < n {
            guard u[i] == "<", i + 1 < n else { i += 1; continue }
            let c = u[i + 1]
            guard c == "!" || c == "?" || Self.harf(c) || (c == "/" && i + 2 < n) else { i += 1; continue }
            metinEkle(metinBasi, i)
            i = isaret(i)
            metinBasi = i
        }
        metinEkle(metinBasi, n)
    }

    // MARK: Yardımcılar

    private static func harf(_ c: Unicode.Scalar) -> Bool { ("a"..."z").contains(c) || ("A"..."Z").contains(c) }
    private static func bosluk(_ c: Unicode.Scalar) -> Bool {
        c == " " || c == "\n" || c == "\t" || c == "\r" || c == "\u{0C}"
    }
    private static func kucuk(_ c: Unicode.Scalar) -> Unicode.Scalar {
        ("A"..."Z").contains(c) ? Unicode.Scalar(c.value + 32)! : c
    }

    private func dize(_ a: Int, _ b: Int) -> String {
        var v = String.UnicodeScalarView()
        v.append(contentsOf: u[a..<b])
        return String(v)
    }

    private mutating func metinEkle(_ a: Int, _ b: Int) {
        if a < b { olaylar.append(.metin(varliklariCoz(dize(a, b)))) }
    }

    private mutating func hamEkle(_ a: Int, _ b: Int) {
        if a < b { olaylar.append(.metin(dize(a, b))) }
    }

    /// `bas`tan itibaren küçük harfli ASCII `desen`i (büyük/küçük harf duyarsız) arar. Desen kısa ve sabittir,
    /// bu yüzden arama aranan aralıkta doğrusaldır.
    /// Başarısız arama hatırlanır: daha sonraki bir başlangıçtan aynı desen O(1)'de bulunamaz.
    private mutating func bul(_ desen: [Unicode.Scalar], _ bas: Int) -> Int? {
        if let y = yok[desen], bas >= y { return nil }
        let m = desen.count
        var i = bas
        while i + m <= n {
            var k = 0
            while k < m, Self.kucuk(u[i + k]) == desen[k] { k += 1 }
            if k == m { return i }
            i += 1
        }
        yok[desen] = min(yok[desen] ?? bas, bas)
        return nil
    }

    private func basliyor(_ desen: [Unicode.Scalar], _ i: Int) -> Bool {
        guard i + desen.count <= n else { return false }
        for k in 0..<desen.count where u[i + k] != desen[k] { return false }
        return true
    }

    /// Küçük harfli tam ad (önekiyle) ve sonrası.
    private func adOku(_ bas: Int) -> (String, Int) {
        var ad = String.UnicodeScalarView()
        var i = bas
        while i < n, !Self.bosluk(u[i]), u[i] != "/", u[i] != ">" {
            ad.append(Self.kucuk(u[i]))
            i += 1
        }
        return (String(ad), i)
    }

    /// `dc:title` → `title`, `epub:type` → `type`.
    private static func onekAt(_ ad: String) -> String {
        guard let k = ad.lastIndex(of: ":"), ad.index(after: k) < ad.endIndex else { return ad }
        return String(ad[ad.index(after: k)...])
    }

    // MARK: İşaretleme

    /// `bas`taki `<` ile başlayan işaretlemeyi işler ve sonrasının indisini döndürür.
    private mutating func isaret(_ bas: Int) -> Int {
        let c = u[bas + 1]
        if c == "!" {
            if basliyor(["-", "-"], bas + 2) {
                if basliyor([">"], bas + 4) { return bas + 5 }        // <!-->
                if basliyor(["-", ">"], bas + 4) { return bas + 6 }   // <!--->
                if let son = bul(["-", "-", ">"], bas + 4) { return son + 3 }
                // Kapanmayan yorum: ilk `>`de biter, o da yoksa yalnız `<!--` atlanır.
                return bul([">"], bas + 4).map { $0 + 1 } ?? bas + 4
            }
            if basliyor(["[", "C", "D", "A", "T", "A", "["], bas + 2) {
                let ic = bas + 9
                guard let son = bul(["]", "]", ">"], ic) else { hamEkle(ic, n); return n }
                hamEkle(ic, son)
                return son + 3
            }
            return bul([">"], bas + 2).map { $0 + 1 } ?? n
        }
        if c == "?" { return bul([">"], bas + 2).map { $0 + 1 } ?? n }
        if c == "/" {
            let j = bas + 2
            guard Self.harf(u[j]) else { return bul([">"], j).map { $0 + 1 } ?? n }
            let (ad, i) = adOku(j)
            guard let son = bul([">"], i) else { return n }  // bitmemiş kapanış atılır
            olaylar.append(.kapa(Self.onekAt(ad)))
            return son + 1
        }
        return acilis(bas + 1)
    }

    private mutating func acilis(_ bas: Int) -> Int {
        let (tamAd, adSonu) = adOku(bas)
        var i = adSonu
        var nitelikler: [String: String] = [:]
        var kendiKapanir = false
        while true {
            while i < n, Self.bosluk(u[i]) { i += 1 }
            guard i < n else { return n }  // bitmemiş etiket atılır
            if u[i] == ">" { i += 1; break }
            if u[i] == "/" {
                i += 1
                if i < n, u[i] == ">" { kendiKapanir = true }
                continue
            }
            var nad = String.UnicodeScalarView()
            while i < n, !Self.bosluk(u[i]), u[i] != "/", u[i] != ">", !(u[i] == "=" && !nad.isEmpty) {
                nad.append(Self.kucuk(u[i]))
                i += 1
            }
            while i < n, Self.bosluk(u[i]) { i += 1 }
            var deger = ""
            if i < n, u[i] == "=" {
                i += 1
                while i < n, Self.bosluk(u[i]) { i += 1 }
                if i < n, u[i] == "\"" || u[i] == "'" {
                    let tirnak = u[i]
                    i += 1
                    let degerBasi = i
                    while i < n, u[i] != tirnak { i += 1 }
                    guard i < n else { return n }  // kapanmayan tırnak
                    deger = varliklariCoz(dize(degerBasi, i))
                    i += 1
                } else {
                    // Tırnaksız değer: boşluk, `>` ya da `/>` biter (`media-type=application/xhtml+xml/>`).
                    let degerBasi = i
                    while i < n, !Self.bosluk(u[i]), u[i] != ">", !(u[i] == "/" && i + 1 < n && u[i + 1] == ">") {
                        i += 1
                    }
                    deger = varliklariCoz(dize(degerBasi, i))
                }
            }
            let ad = Self.onekAt(String(nad))
            if !ad.isEmpty, nitelikler[ad] == nil { nitelikler[ad] = deger }
        }
        let ad = Self.onekAt(tamAd)
        olaylar.append(.ac(ad, nitelikler, kendiKapanir: kendiKapanir))
        // Yalnız öneksiz `script`/`style` ham metindir: önekli adlar sınırsız sayıda ayrı desen ve hatıra
        // doğurup taramayı yeniden karesel yapardı (R4-10).
        guard Self.hamMetin.contains(ad), tamAd == ad, !kendiKapanir else { return i }

        // Ham metin: içerik `</ad` (ardından boşluk, `/`, `>` ya da son) gelene dek tek parçadır.
        let desen: [Unicode.Scalar] = ["<", "/"] + Array(tamAd.unicodeScalars)
        if let y = hamSonuYok[tamAd], i >= y { olaylar.append(.kapa(ad)); return i }
        var ara = i
        while let k = bul(desen, ara) {
            let ardi = k + desen.count
            if ardi == n || Self.bosluk(u[ardi]) || u[ardi] == "/" || u[ardi] == ">" {
                hamEkle(i, k)
                olaylar.append(.kapa(ad))
                return bul([">"], ardi).map { $0 + 1 } ?? n
            }
            ara = ardi
        }
        // Kapanmayan ham metin öğesi boştur; tarama açılış etiketinden sonra sürer.
        hamSonuYok[tamAd] = i
        olaylar.append(.kapa(ad))
        return i
    }
}

// MARK: Kodlama

/// XML belgesinin baytlarını metne çevirir. Sıra:
/// 1. UTF-8 BOM (atılır) ya da UTF-16 LE/BE BOM;
/// 2. ilk 1 KB'taki XML bildiriminin `encoding`'i ile `metniCoz` (o da `<meta charset>`, UTF-8, Windows-1252 dener);
/// 3. ISO Latin-1.
func xmlMetniCoz(_ veri: Data) -> String {
    let b = Array(veri)
    if b.starts(with: [0xEF, 0xBB, 0xBF]) {
        let govde = Data(b.dropFirst(3))
        return metniCoz(govde, karakterKumesi: "utf-8") ?? latin1Coz(govde)
    }
    if b.starts(with: [0xFF, 0xFE]), let s = String(data: Data(b.dropFirst(2)), encoding: .utf16LittleEndian) {
        return s
    }
    if b.starts(with: [0xFE, 0xFF]), let s = String(data: Data(b.dropFirst(2)), encoding: .utf16BigEndian) {
        return s
    }
    return metniCoz(veri, karakterKumesi: xmlBildirimKodlamasi(Array(b.prefix(1024)))) ?? latin1Coz(veri)
}

private func latin1Coz(_ veri: Data) -> String {
    var s = String.UnicodeScalarView()
    s.reserveCapacity(veri.count)
    for b in veri { s.append(Unicode.Scalar(b)) }
    return String(s)
}

/// `<?xml … encoding="x" …?>` içindeki `x`.
private func xmlBildirimKodlamasi(_ b: [UInt8]) -> String? {
    func ara(_ desen: String, _ bas: Int, _ son: Int) -> Int? {
        let d = Array(desen.utf8)
        var i = bas
        while i + d.count <= son {
            if Array(b[i..<(i + d.count)]) == d { return i }
            i += 1
        }
        return nil
    }
    guard let x = ara("<?xml", 0, b.count) else { return nil }
    let son = ara("?>", x, b.count) ?? b.count
    guard var i = ara("encoding", x, son).map({ $0 + 8 }) else { return nil }
    let bosluk: Set<UInt8> = [0x20, 0x09, 0x0A, 0x0D]
    while i < son, bosluk.contains(b[i]) { i += 1 }
    guard i < son, b[i] == UInt8(ascii: "=") else { return nil }
    i += 1
    while i < son, bosluk.contains(b[i]) { i += 1 }
    guard i < son, b[i] == UInt8(ascii: "\"") || b[i] == UInt8(ascii: "'") else { return nil }
    let tirnak = b[i]
    i += 1
    let bas = i
    while i < son, b[i] != tirnak { i += 1 }
    guard i < son, bas < i else { return nil }
    return String(decoding: b[bas..<i], as: UTF8.self)
}

// MARK: XHTML'den metin

struct XHTMLMetni: Equatable, Sendable {
    var metin: String
    /// İlk dolu `h1`/`h2`/`h3` metni, en çok 80 karakter.
    var ilkBaslik: String?
}

/// Bir EPUB belgesinin düz metni: paragraflar kırpılmış, boşları atılmış, `"\n\n"` ile birleşmiş; `br` `"\n"`.
/// `body` varsa yalnız onun içi okunur, yoksa `head` dışında her şey. Dipnot işaretleri, ruby okunuşları ve
/// gezinme, betik, stil, SVG gibi alt ağaçlar atlanır; üsler korunur (R4-31).
func xhtmlMetni(_ kaynak: String) -> XHTMLMetni {
    let olaylar = isaretleriTara(kaynak)
    let govdeVar = olaylar.contains { if case .ac("body", _, _) = $0 { return true } else { return false } }
    var d = XHTMLDonusturucu(govdeVar: govdeVar)
    for o in olaylar { d.isle(o) }
    return d.bitir()
}

/// Açık öğe yığını (Plan 3 dersi, b708b9a): kapanış ve kapsam denetimi ada göre yer yığınlarıyla O(1)'dir;
/// yığın en çok `enDerin` derinliktedir. Böylece kapanmamış etiketlerle dolu belgede de iş doğrusal kalır.
private struct XHTMLDonusturucu {
    /// İçeriği okunmayan alt ağaçlar.
    static let atlananlar: Set<String> = ["head", "script", "style", "rt", "rp", "nav", "svg", "math", "template",
                                          "noscript"]
    /// Açılışı ve kapanışı paragraf sınırı olanlar.
    static let bloklar: Set<String> = [
        "p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "li", "blockquote", "section", "article", "header", "footer",
        "aside", "figure", "figcaption", "tr", "dd", "dt", "pre", "hr", "table", "ul", "ol", "body",
    ]
    static let basliklar: Set<String> = ["h1", "h2", "h3"]
    static let bosOgeler: Set<String> = ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta",
                                         "param", "source", "track", "wbr"]
    /// Açık bir `<p>`yi kendiliğinden kapatanlar (HTML'deki gibi).
    static let pKapatanlar = bloklar.subtracting(["body", "tr"])
    /// Kendiliğinden kapatmanın geçmediği kapsam sınırları; `li` için `ul`/`ol` de sınırdır.
    static let kapsamSinirlari: Set<String> = ["html", "table", "td", "th", "caption", "button", "object", "template"]
    /// `<head>` içinde kalabilenler; başka bir öğe açık `<head>`i kapatır.
    static let basIcerigi: Set<String> = ["title", "meta", "link", "style", "script", "base", "noscript", "template"]
    /// Yığının en çok derinliği; daha derindeki öğeler açılmaz, metinleri bulunduğu yerde kalır.
    static let enDerin = 512
    static let baslikSiniri = 80

    private struct Oge {
        let ad: String
        let atla: Bool
        /// `href`'i `#…` parçası taşıyan bağlantı.
        var parcaBaglanti = false
    }

    let govdeVar: Bool
    private var yigin: [Oge] = []
    private var yerler: [String: [Int]] = [:]
    private var sinirYerleri: [Int] = []
    private var listeSinirYerleri: [Int] = []
    private var atlaSayisi = 0
    /// Derinlik sınırında açılamayan `script`/`style`'ın hemen ardından gelen ham metni atılır.
    private var hamiAtla = false

    private var paragraflar: [String] = []
    private var satirlar: [String] = []
    private var satir = ""
    private var ilkBaslik: String?
    private var baslikYeri: Int?
    private var baslikTampon = ""
    private var supYeri: Int?
    private var supTampon = ""
    /// Açık üst simgenin kendi öznitelikleri dipnot diyor.
    private var supNot = false
    /// Açık üst simge bir `#…` bağlantısının içinde ya da onu içeriyor.
    private var supBaglanti = false
    private var parcaBaglantiSayisi = 0

    init(govdeVar: Bool) { self.govdeVar = govdeVar }

    private func acik(_ ad: String) -> Bool { !(yerler[ad]?.isEmpty ?? true) }
    private var okunur: Bool { atlaSayisi == 0 && (!govdeVar || acik("body")) }

    mutating func isle(_ o: IsaretOlayi) {
        let hamAtilir = hamiAtla
        hamiAtla = false
        switch o {
        case .metin(let m): if !hamAtilir { metinEkle(m) }
        case let .ac(ad, nitelikler, kendiKapanir): acilis(ad, nitelikler, kendiKapanir: kendiKapanir)
        case .kapa(let ad): kapanis(ad)
        }
    }

    mutating func bitir() -> XHTMLMetni {
        while !yigin.isEmpty { cikar() }
        sinir()
        return XHTMLMetni(metin: paragraflar.joined(separator: "\n\n"), ilkBaslik: ilkBaslik)
    }

    // MARK: Öğeler

    private mutating func acilis(_ ad: String, _ nitelikler: [String: String], kendiKapanir: Bool) {
        if let bas = yerler["head"]?.last, !Self.basIcerigi.contains(ad) { kapatYerden(bas) }
        if ad == "br" { satirBitir(); return }
        if Self.pKapatanlar.contains(ad), let p = yerler["p"]?.last, p > (sinirYerleri.last ?? -1) {
            kapatYerden(p)
        }
        if ad == "li", let li = yerler["li"]?.last, li > (listeSinirYerleri.last ?? -1) { kapatYerden(li) }
        if Self.bloklar.contains(ad), atlaSayisi == 0 { sinir() }
        if ad == "td" || ad == "th", okunur { yaz(" ") }
        // XHTML: `<x/>` boş öğedir.
        guard !Self.bosOgeler.contains(ad), !kendiKapanir else { return }
        guard yigin.count < Self.enDerin else {
            hamiAtla = IsaretTarayici.hamMetin.contains(ad)
            return
        }

        let yer = yigin.count
        let atla = Self.atlananlar.contains(ad) || (ad == "a" && Self.dipnotBaglantisi(nitelikler))
        let parcaBaglanti = ad == "a" && (nitelikler["href"] ?? "").contains("#")
        yigin.append(Oge(ad: ad, atla: atla, parcaBaglanti: parcaBaglanti))
        yerler[ad, default: []].append(yer)
        if Self.kapsamSinirlari.contains(ad) { sinirYerleri.append(yer) }
        if Self.kapsamSinirlari.contains(ad) || ad == "ul" || ad == "ol" { listeSinirYerleri.append(yer) }
        if atla { atlaSayisi += 1 }
        if parcaBaglanti {
            parcaBaglantiSayisi += 1
            if supYeri != nil { supBaglanti = true }
        }
        guard okunur else { return }
        if Self.basliklar.contains(ad), ilkBaslik == nil, baslikYeri == nil {
            baslikYeri = yer
            baslikTampon = ""
        }
        if ad == "sup", supYeri == nil {
            supYeri = yer
            supTampon = ""
            supNot = Self.dipnotBaglantisi(nitelikler) || Self.dipnotSinifi(nitelikler)
            supBaglanti = parcaBaglantiSayisi > 0
        }
    }

    private mutating func kapanis(_ ad: String) {
        if ad == "br" { satirBitir(); return }
        guard let yer = yerler[ad]?.last else {
            // Açılmamış (ör. derinlik sınırının ötesindeki) bloğun kapanışı yine sınırdır.
            if Self.bloklar.contains(ad), atlaSayisi == 0 { sinir() }
            return
        }
        kapatYerden(yer)
    }

    private mutating func kapatYerden(_ yer: Int) {
        while yigin.count > yer { cikar() }
    }

    private mutating func cikar() {
        let o = yigin.removeLast()
        let yer = yigin.count
        yerler[o.ad]?.removeLast()
        if sinirYerleri.last == yer { sinirYerleri.removeLast() }
        if listeSinirYerleri.last == yer { listeSinirYerleri.removeLast() }
        if supYeri == yer { supBitir() }
        if baslikYeri == yer { baslikBitir() }
        if o.atla { atlaSayisi -= 1 }
        if o.parcaBaglanti { parcaBaglantiSayisi -= 1 }
        if Self.bloklar.contains(o.ad), atlaSayisi == 0 { sinir() }
    }

    /// `type`'ı (`epub:type`; önek tarayıcıda atılır) `noteref` ya da `role`'ü `doc-noteref` olan öğe.
    private static func dipnotBaglantisi(_ n: [String: String]) -> Bool {
        (n["type"] ?? "").split(whereSeparator: \.isWhitespace).contains("noteref")
            || (n["role"] ?? "").split(whereSeparator: \.isWhitespace).contains("doc-noteref")
    }

    /// `class`'ı `noteref`, `footnote` ya da `fnref` içeren öğe.
    private static func dipnotSinifi(_ n: [String: String]) -> Bool {
        let sinif = (n["class"] ?? "").lowercased()
        return ["noteref", "footnote", "fnref"].contains { sinif.contains($0) }
    }

    /// Üst simgenin atılıp atılmayacağı (R4-31). Yalnız açıkça dipnot olan atılır:
    /// 1. kendi öznitelikleri dipnot diyor (`noteref`, `doc-noteref`, dipnot sınıfı);
    /// 2. bir `#…` bağlantısının içinde ya da onu içeriyor ve metni işaret biçiminde;
    /// 3. metni köşeli/yuvarlak ayraçlı işaret (`[2]`, `(a)`) ya da yalnız `*`, `†`, `‡`.
    /// Üsler (`m²`) ve sıra ekleri (`1e`, `2de`) kalır.
    static func dipnotUstSimgesi(_ s: String, kendisi: Bool, baglanti: Bool) -> Bool {
        if kendisi { return true }
        if baglanti, dipnotIsareti(s) { return true }
        let u = Array(sadelestir(s).unicodeScalars)
        guard let ilk = u.first, let son = u.last else { return false }
        if u.allSatisfy({ $0 == "*" || $0 == "†" || $0 == "‡" }) { return true }
        return u.count >= 3 && (ilk == "[" || ilk == "(") && (son == "]" || son == ")") && dipnotIsareti(s)
    }

    private static let ustSimgeler: [Unicode.Scalar: Unicode.Scalar] = [
        "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
        "+": "⁺", "-": "⁻", "−": "⁻", "=": "⁼", "n": "ⁿ", "i": "ⁱ",
    ]

    /// Yalnız rakam, işaret ve `n`/`i`'den oluşan üst simge Unicode üst simgelerine çevrilir (`m²`, `s⁻¹`, `xⁿ`);
    /// başka her şey (sıra ekleri `1e`, `2de`) düz metin olarak kalır.
    static func ustSimge(_ s: String) -> String {
        let kirpik = sadelestir(s)
        guard !kirpik.isEmpty else { return s }
        var sonuc = String.UnicodeScalarView()
        for c in kirpik.unicodeScalars {
            guard let ust = ustSimgeler[c] else { return s }
            sonuc.append(ust)
        }
        return String(sonuc)
    }

    /// Kırpılmış metin `^[\[\(]?[0-9*†‡a-z]{1,3}[\]\)]?$` ise dipnot işaretidir.
    static func dipnotIsareti(_ s: String) -> Bool {
        var u = Array(sadelestir(s).unicodeScalars)
        if let ilk = u.first, ilk == "[" || ilk == "(" { u.removeFirst() }
        if let son = u.last, son == "]" || son == ")" { u.removeLast() }
        guard (1...3).contains(u.count) else { return false }
        return u.allSatisfy { ("0"..."9").contains($0) || ("a"..."z").contains($0) || $0 == "*" || $0 == "†" || $0 == "‡" }
    }

    // MARK: Metin

    private mutating func metinEkle(_ m: String) {
        guard okunur else { return }
        let t = gorunmezleriAt(m)
        if supYeri != nil { supTampon += t } else { yaz(t) }
    }

    private mutating func yaz(_ t: String) {
        satir += t
        if baslikYeri != nil { baslikTampon += t }
    }

    /// Üst simge bir blok ya da satır sınırını aşarsa dipnot sayılmaz; metni yerine yazılır.
    private mutating func supuYaz() {
        guard supYeri != nil else { return }
        let t = supTampon
        supYeri = nil
        supTampon = ""
        yaz(t)
    }

    private mutating func supBitir() {
        let t = supTampon
        supYeri = nil
        supTampon = ""
        if !Self.dipnotUstSimgesi(t, kendisi: supNot, baglanti: supBaglanti) { yaz(Self.ustSimge(t)) }
    }

    private mutating func baslikBitir() {
        let b = sadelestir(baslikTampon)
        if !b.isEmpty { ilkBaslik = sadelestir(b.prefix(Self.baslikSiniri)) }
        baslikYeri = nil
        baslikTampon = ""
    }

    private mutating func satirBitir() {
        guard okunur else { return }
        supuYaz()
        satirlar.append(satir)
        satir = ""
        if baslikYeri != nil { baslikTampon += " " }
    }

    /// Paragrafı bitirir: satırlar sadeleşir, baştaki ve sondaki boş satırlar atılır.
    private mutating func sinir() {
        supuYaz()
        satirlar.append(satir)
        satir = ""
        if baslikYeri != nil { baslikTampon += " " }
        let paragraf = satirlar.map(sadelestir).joined(separator: "\n").trimmingCharacters(in: .newlines)
        satirlar = []
        if !paragraf.isEmpty { paragraflar.append(paragraf) }
    }
}

// MARK: Yollar

/// EPUB içindeki bir bağlantıyı arşiv yoluna çevirir: parça (`#…`) atılır, yüzde kodu çözülür; göreli yol
/// `temel`'in klasörüne göre `.` ve `..` adımlarıyla birleşir (kök dışına çıkan `..` atılır); baştaki `/` kökten
/// başlar. Boş yol (yalnız parça) `temel`'in kendisidir.
func yolCoz(temel: String, href: String) -> String {
    let parcasiz = href.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
    let yol = String(parcasiz).removingPercentEncoding ?? String(parcasiz)
    var parcalar: [Substring] = []
    if yol.isEmpty {
        parcalar = temel.split(separator: "/", omittingEmptySubsequences: false)
    } else if !yol.hasPrefix("/") {
        parcalar = temel.split(separator: "/", omittingEmptySubsequences: false).dropLast()
            + yol.split(separator: "/", omittingEmptySubsequences: false)
    } else {
        parcalar = yol.split(separator: "/", omittingEmptySubsequences: false)
    }
    var sonuc: [Substring] = []
    for p in parcalar {
        if p.isEmpty || p == "." { continue }
        if p == ".." { if !sonuc.isEmpty { sonuc.removeLast() }; continue }
        sonuc.append(p)
    }
    return sonuc.joined(separator: "/")
}
