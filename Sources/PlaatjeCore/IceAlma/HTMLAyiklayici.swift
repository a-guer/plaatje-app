import Foundation

/// Sayfadan çıkan bir metin bloğu (`p h1–h4 li blockquote pre` ya da kap içinde gevşek metin).
public struct MetinBlogu: Equatable, Sendable {
    public enum Tur: String, Sendable { case baslik, paragraf, liste, alinti }
    public var tur: Tur
    public var metin: String
    /// Bloğun bağlantı içindeki (boşluk dışı) karakterlerinin oranı, 0…1.
    public var baglantiOrani: Double
    /// Bloğu içeren en yakın kabın numarası (belge sırasıyla).
    public var kap: Int

    public init(tur: Tur, metin: String, baglantiOrani: Double, kap: Int) {
        self.tur = tur; self.metin = metin; self.baglantiOrani = baglantiOrani; self.kap = kap
    }
}

public struct WebAyiklama: Equatable, Sendable {
    /// Yalnız sayfanın kendisinden: `og:title`, `<title>`, ilk `h1` (R3-18); `sayfaBasligi` ile temizlenmiş.
    public var baslik: String?
    public var bloklar: [MetinBlogu]
    /// Ana metnin blok numaraları, artan sırada.
    public var secilen: [Int]
    /// Sezgisel seçime güvenilebilir mi (K1); değilse ve bağlantı varsa Haiku blok seçer.
    public var guvenli: Bool
    /// Seçilen blokların metni, `\n\n` ile; başlık ilk bloğun metniyle aynıysa yinelenmez.
    public var metin: String

    public init(baslik: String?, bloklar: [MetinBlogu], secilen: [Int], guvenli: Bool, metin: String) {
        self.baslik = baslik; self.bloklar = bloklar; self.secilen = secilen; self.guvenli = guvenli; self.metin = metin
    }
}

/// Hoşgörülü HTML tarayıcı ve ana metin seçimi (K1). Sayfa veridir: betik çalışmaz, dış kaynak yüklenmez.
/// Tarama `String.UnicodeScalarView` üstünde tek geçiştir; düzenli ifade yok.
public enum HTMLAyiklayici {
    /// Güven eşikleri (K1).
    static let enAzGuvenliSozcuk = 150
    static let enAzPayOrani = 0.6
    static let enFazlaBaglantiOrani = 0.3
    /// İşaretli kutudaki article/main'in aday olması için sayfa paragraf ağırlığındaki en az payı ve ağırlığı (R3-37).
    static let sarilmisPay = 0.5
    static let sarilmisEnAz = 50.0

    public static func ayikla(_ html: String) -> WebAyiklama {
        var t = Tarayici()
        t.tara(html)
        // İptal edilen tarama yarım sonuç vermez.
        guard !t.iptalEdildi else { return WebAyiklama(baslik: nil, bloklar: [], secilen: [], guvenli: false, metin: "") }
        let baslik = [t.ogBaslik, t.belgeBasligi, t.ilkH1].lazy
            .compactMap { $0 }.map(sayfaBasligi).first { !$0.isEmpty }

        // Seçilen kaba göre işaretli bir kutuda kalan bloklar hiç çıkmaz (Haiku da görmez); numaralar yenilenir.
        let secim = anaMetin(t.bloklar, t)
        let kalan = t.bloklar.indices.filter(secim.gecerli)
        var yeniNo = [Int: Int]()
        for (yeni, eski) in kalan.enumerated() { yeniNo[eski] = yeni }
        let bloklar = kalan.map { t.bloklar[$0] }
        let secilen = secim.secilen.compactMap { yeniNo[$0] }
        let guvenli = guvenilir(bloklar, secilen)
        return WebAyiklama(baslik: baslik, bloklar: bloklar, secilen: secilen, guvenli: guvenli,
                           metin: metin(bloklar: bloklar, secilen: secilen, baslik: baslik))
    }

    /// Seçilen blokların metni; başlık ilk bloğun metniyle aynıysa o blok atlanır.
    static func metin(bloklar: [MetinBlogu], secilen: [Int], baslik: String?) -> String {
        var parcalar = secilen.map { bloklar[$0].metin }
        if let baslik, let ilk = parcalar.first, ilk.lowercased() == sadelestir(baslik).lowercased() {
            parcalar.removeFirst()
        }
        return parcalar.joined(separator: "\n\n")
    }

    /// Son ` - `, ` | ` ya da ` — ` ayracından sonraki kısım 3 sözcükten kısaysa (site adı) atılır.
    public static func sayfaBasligi(_ ham: String) -> String {
        let t = sadelestir(ham)
        var enSon: Range<String.Index>?
        for ayrac in [" - ", " | ", " — "] {
            if let r = t.range(of: ayrac, options: .backwards), enSon.map({ r.lowerBound > $0.lowerBound }) ?? true {
                enSon = r
            }
        }
        guard let son = enSon else { return t }
        let govde = t[..<son.lowerBound].trimmingCharacters(in: .whitespaces)
        guard sozcukSayisi(t[son.upperBound...]) < 3, !govde.isEmpty else { return t }
        return govde
    }

    // MARK: Ana metin seçimi

    private static func agirlik(_ b: MetinBlogu) -> Double {
        guard b.tur == .paragraf || b.tur == .alinti else { return 0 }
        return Double(sozcukSayisi(b.metin)) * (1 - b.baglantiOrani)
    }

    private struct Secim {
        let secilen: [Int]
        /// Blok seçilen kaba göre geçerli mi: işaretli (menü, paylaşım, kenar çubuğu…) bir kutunun içinde değil.
        let gecerli: (Int) -> Bool
    }

    /// Sıra (K1, R3-36, R3-37):
    /// 1. En ağır aday `<article>`: işaretli bir kutunun içinde değil ya da (sarılmış gövde) sayfanın paragraf
    ///    ağırlığının en az yarısını taşıyor; seçilen kabın atalarındaki işaret yok sayılır.
    /// 2. Aynı kuralla `<main>`.
    /// 3. İşaretli kutular dışındaki paragraf sözcüklerinin `(1 − bağlantı oranı)` ile ağırlıklı toplamı en büyük
    ///    kap (yarısı üst kaba da yazılır; böylece her paragrafı ayrı sarmalayıcıda olan metinler de bütün seçilir).
    /// Seçilen kabın içindeki işaretli kutuların blokları her durumda düşer. Hiç kap seçilmezse işaretsiz bütün bloklar.
    private static func anaMetin(_ bloklar: [MetinBlogu], _ t: Tarayici) -> Secim {
        // Kaplar belge sırasıyla numaralı: bir kabın alt ağacı [kap, kapSonu[kap]] aralığıdır; bir bloğun en
        // yakın işaretli kutusu (varsa) onun atası ya da kendi kabıdır.
        func icinde(_ kap: Int, _ k: Int) -> Bool { k >= kap && k <= t.kapSonu[kap] }
        func gecerli(_ i: Int, _ kap: Int?) -> Bool {
            guard let isaretli = t.blokIsaretleri[i] else { return true }
            guard let kap else { return false }
            return isaretli < kap && t.kapSonu[isaretli] >= kap  // seçilen kabın atası
        }
        guard !bloklar.isEmpty else { return Secim(secilen: [], gecerli: { _ in false }) }

        let n = t.kapSonu.count
        var tum = [Double](repeating: 0, count: n)
        var isaretliAgirlik = [Double](repeating: 0, count: n)
        for (i, b) in bloklar.enumerated() {
            let a = agirlik(b)
            tum[b.kap] += a
            if let k = t.blokIsaretleri[i] { isaretliAgirlik[k] += a }
        }
        func onEk(_ d: [Double]) -> [Double] {
            var o = [0.0]
            o.reserveCapacity(d.count + 1)
            for a in d { o.append(o[o.count - 1] + a) }
            return o
        }
        let tumOnEk = onEk(tum), isaretliOnEk = onEk(isaretliAgirlik)
        // Alt ağacın puanı: içindeki bloklar, alt ağaçtaki işaretli kutuların blokları hariç (O(1)).
        func puan(_ k: Int) -> Double {
            let s = t.kapSonu[k] + 1
            return (tumOnEk[s] - tumOnEk[k]) - (isaretliOnEk[s] - isaretliOnEk[k])
        }
        func enAgir(_ adaylar: [Int]) -> Int? {
            var en: (kap: Int, puan: Double)?
            for k in adaylar {
                let p = puan(k)
                if p > 1e-9, p > (en?.puan ?? 0) { en = (k, p) }
            }
            return en?.kap
        }
        // İşaretli bir kutunun (`layout-with-sidebar`, `content-sidebar-wrap`) içindeki article/main ancak sayfanın
        // paragraf ağırlığının en az yarısını ve en az 50 ağırlıklı sözcüğü taşıyorsa adaydır (R3-37): sarılmış
        // gövde böyledir, kenar çubuğundaki teaser değildir.
        let sayfaToplami = tumOnEk[n]
        let serbest = { (k: Int) in
            !t.kapIsaretAltinda[k] || (puan(k) >= Self.sarilmisPay * sayfaToplami && puan(k) >= Self.sarilmisEnAz)
        }
        var secilenKap = enAgir(t.makaleler.filter(serbest)) ?? enAgir(t.anaBolumler.filter(serbest))
        if secilenKap == nil {
            // İşaretsiz blokların kabı ve üst kabı işaretli bir kutuda olamaz.
            var puanlar = [Double](repeating: 0, count: n)
            for (i, b) in bloklar.enumerated() where t.blokIsaretleri[i] == nil {
                let a = agirlik(b)
                guard a > 0 else { continue }
                puanlar[b.kap] += a
                if let ust = t.kapEbeveyni[b.kap] { puanlar[ust] += a / 2 }
            }
            if let en = puanlar.indices.max(by: { puanlar[$0] < puanlar[$1] }), puanlar[en] > 0 { secilenKap = en }
        }
        let kap = secilenKap
        let secilen = bloklar.indices.filter { i in
            (kap.map { icinde($0, bloklar[i].kap) } ?? true) && gecerli(i, kap)
        }
        return Secim(secilen: secilen, gecerli: { gecerli($0, kap) })
    }

    /// Güven düşük: seçilen < 150 sözcük, ya da tüm paragraf sözcüklerinin < %60'ı, ya da seçilenin
    /// (sözcükle ağırlıklı) ortalama bağlantı oranı ≥ 0,3.
    private static func guvenilir(_ bloklar: [MetinBlogu], _ secilen: [Int]) -> Bool {
        guard !secilen.isEmpty else { return false }
        let secimKumesi = Set(secilen)
        var secilenSozcuk = 0, secilenBaglanti = 0.0, paragrafTum = 0, paragrafSecilen = 0
        for (i, b) in bloklar.enumerated() {
            let n = sozcukSayisi(b.metin)
            let paragraf = b.tur == .paragraf || b.tur == .alinti
            if paragraf { paragrafTum += n }
            guard secimKumesi.contains(i) else { continue }
            secilenSozcuk += n
            secilenBaglanti += Double(n) * b.baglantiOrani
            if paragraf { paragrafSecilen += n }
        }
        guard secilenSozcuk >= enAzGuvenliSozcuk else { return false }
        guard paragrafTum == 0 || Double(paragrafSecilen) >= enAzPayOrani * Double(paragrafTum) else { return false }
        return secilenBaglanti / Double(secilenSozcuk) < enFazlaBaglantiOrani
    }

    /// K1 sözcükleri: `class` ya da `id`'si bunlardan birini (büyük/küçük harf duyarsız) *içeren* kutu işaretlidir
    /// (R3-36). `n9CV8a_shareList`, `printfooter`, `CybotCookiebotDialog` da eşleşir.
    static let olumsuzSozcukler = ["nav", "menu", "footer", "header", "cookie", "consent", "share", "social",
                                   "comment", "related", "sidebar", "advert", "banner", "newsletter", "breadcrumb"]

    static func olumsuzSinif(_ n: [String: String]) -> Bool {
        let adlar = ((n["class"] ?? "") + " " + (n["id"] ?? "")).lowercased()
        return olumsuzSozcukler.contains { adlar.contains($0) }
    }

    // MARK: Varlıklar

    /// Dosya düzeyindeki `varliklariCoz`'a gider (R4-11; EPUB tarayıcısıyla ortak).
    static func varliklariCoz(_ s: String) -> String { PlaatjeCore.varliklariCoz(s) }
}

// MARK: Varlıklar

private let adliVarliklar: [String: String] = [
    "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "hellip": "…", "mdash": "—",
    "ndash": "–", "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "bdquo": "„", "euml": "ë",
    "eacute": "é", "iuml": "ï", "ouml": "ö", "uuml": "ü", "shy": "\u{AD}",
    // EPUB'larda sık görülenler (R4-11).
    "laquo": "«", "raquo": "»", "bull": "•", "middot": "·", "euro": "€", "copy": "©", "reg": "®", "trade": "™",
    "deg": "°", "auml": "ä", "agrave": "à", "aacute": "á", "acirc": "â", "egrave": "è", "ecirc": "ê",
    "igrave": "ì", "iacute": "í", "icirc": "î", "ograve": "ò", "oacute": "ó", "ocirc": "ô", "ugrave": "ù",
    "uacute": "ú", "ucirc": "û", "ccedil": "ç", "ntilde": "ñ",
    "Eacute": "É", "Euml": "Ë", "Iuml": "Ï", "Ouml": "Ö", "Uuml": "Ü", "Auml": "Ä", "Ccedil": "Ç",
]

/// Adlı (`&amp;` …, noktalı virgül şart) ve sayısal (`&#233;`, `&#x27;`) varlıkları çözer; `&nbsp;`
/// düz boşluk olur. Bilinmeyen ad olduğu gibi kalır; geçersiz sayı U+FFFD olur.
func varliklariCoz(_ s: String) -> String {
    guard s.unicodeScalars.contains("&") else { return s }
    let u = Array(s.unicodeScalars)
    var sonuc = String.UnicodeScalarView()
    var i = 0
    while i < u.count {
        if u[i] == "&", let v = varlik(u, i) {
            // R4-30: `append(contentsOf:)` biriken tamponun boyunca sürer (karesel); skaler skaler eklenir.
            for c in v.deger { sonuc.append(c) }
            i = v.son
        } else {
            sonuc.append(u[i])
            i += 1
        }
    }
    return String(sonuc)
}

private func varlik(_ u: [Unicode.Scalar], _ bas: Int) -> (deger: String.UnicodeScalarView, son: Int)? {
    var i = bas + 1
    guard i < u.count else { return nil }
    if u[i] == "#" {
        i += 1
        let onaltili = i < u.count && (u[i] == "x" || u[i] == "X")
        if onaltili { i += 1 }
        let taban: UInt32 = onaltili ? 16 : 10
        var deger: UInt32 = 0
        var hane = 0
        while i < u.count, let h = Character(u[i]).hexDigitValue, UInt32(h) < taban {
            deger = min(deger &* taban &+ UInt32(h), 0x110000)
            hane += 1
            i += 1
        }
        guard hane > 0 else { return nil }
        if i < u.count, u[i] == ";" { i += 1 }
        let skaler: Unicode.Scalar
        if (0x80...0x9F).contains(deger) {
            skaler = windows1252Karakteri(UInt8(deger))
        } else if deger == 0 {
            skaler = "\u{FFFD}"
        } else {
            skaler = Unicode.Scalar(deger) ?? "\u{FFFD}"
        }
        return (String.UnicodeScalarView([skaler]), i)
    }
    var ad = ""
    while i < u.count, ad.unicodeScalars.count < 10, u[i].properties.isAlphabetic || ("0"..."9").contains(u[i]) {
        ad.unicodeScalars.append(u[i])
        i += 1
    }
    guard i < u.count, u[i] == ";", let deger = adliVarliklar[ad] else { return nil }
    return (deger.unicodeScalars, i + 1)
}

// MARK: Metin yardımcıları

func sozcukSayisi<S: StringProtocol>(_ s: S) -> Int { s.split(whereSeparator: \.isWhitespace).count }

/// Her boşluk dizisi tek boşluk olur; baş ve son kırpılır.
func sadelestir<S: StringProtocol>(_ s: S) -> String {
    var sonuc = String.UnicodeScalarView()
    var bosluk = false
    for c in s.unicodeScalars {
        if c.properties.isWhitespace {
            bosluk = !sonuc.isEmpty
        } else {
            if bosluk { sonuc.append(" "); bosluk = false }
            sonuc.append(c)
        }
    }
    return String(sonuc)
}

/// Görünmez biçim karakterleri (yumuşak tire, sıfır genişlikli boşluk, bitiştirmeyen U+200C, BOM, sözcük
/// birleştirici) atılır; sözcüğün ortasında kalıp sözlük aramasını bozarlar. U+200D emoji dizilerini kurduğu
/// için kalır.
func gorunmezleriAt(_ s: String) -> String {
    let atilan: Set<Unicode.Scalar> = ["\u{AD}", "\u{200B}", "\u{200C}", "\u{FEFF}", "\u{2060}"]
    guard s.unicodeScalars.contains(where: atilan.contains) else { return s }
    return String(String.UnicodeScalarView(s.unicodeScalars.filter { !atilan.contains($0) }))
}

// MARK: Tarayıcı

private struct Tarayici {
    // Öğe sınıfları
    static let bosOgeler: Set<String> = ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta",
                                         "param", "source", "track", "wbr", "keygen"]
    /// İçeriği ham metin: kapanış etiketine dek atlanır (`title` okunur).
    static let hamMetin: Set<String> = ["script", "style", "textarea", "title", "noscript", "iframe", "xmp",
                                        "noembed", "noframes"]
    static let blokTurleri: [String: MetinBlogu.Tur] = [
        "p": .paragraf, "pre": .paragraf, "h1": .baslik, "h2": .baslik, "h3": .baslik, "h4": .baslik,
        "li": .liste, "blockquote": .alinti,
    ]
    static let basliklar: Set<String> = ["h1", "h2", "h3", "h4", "h5", "h6"]
    /// Metni bölmeyen öğeler (gevşek metin bunlarda boşaltılmaz).
    static let satirIci: Set<String> = [
        "a", "abbr", "b", "bdi", "bdo", "cite", "code", "data", "dfn", "em", "i", "kbd", "mark", "q", "s", "samp",
        "small", "span", "strong", "sub", "sup", "time", "u", "var", "font", "big", "tt", "label", "strike", "del",
        "ins", "nobr", "button", "svg", "math", "select", "template", "picture", "object", "canvas", "video", "audio",
    ]
    /// İçeriği hep atlanan öğeler (K1).
    static let atlananlar: Set<String> = ["head", "nav", "header", "footer", "aside", "form", "button", "svg", "math",
                                          "template", "select", "object", "canvas", "video", "audio"]
    /// `class`/`id` süzgecinden muaf (sayfanın gövdesi).
    static let muaf: Set<String> = ["html", "body", "article", "main"]
    static let olumsuzRoller: Set<String> = ["navigation", "banner", "contentinfo", "complementary"]
    /// Açık bir `<p>`yi kapatan başlangıç etiketleri (HTML'deki gibi).
    static let pKapatanlar: Set<String> = [
        "address", "article", "aside", "blockquote", "center", "details", "dialog", "dir", "div", "dl", "fieldset",
        "figcaption", "figure", "footer", "form", "h1", "h2", "h3", "h4", "h5", "h6", "header", "hgroup", "hr",
        "main", "menu", "nav", "ol", "p", "pre", "section", "summary", "table", "ul", "li", "dd", "dt",
    ]
    /// `<head>` içinde kalabilen öğeler; başka bir öğe `<head>`i kendiliğinden kapatır.
    static let basIcerigi: Set<String> = ["title", "meta", "link", "style", "script", "base", "noscript", "template"]
    /// Kapatma aramasının geçmediği kapsam sınırları.
    static let kapsamSiniri: Set<String> = ["html", "table", "td", "th", "button", "template", "object"]
    /// Yığının en çok derinliği (tarayıcılar gibi ~512); daha derindeki başlangıç etiketleri yok sayılır, metin kalır.
    static let enDerin = 512
    /// Bu kadar etikette bir iptal denetlenir.
    static let iptalAraligi = 1024

    private struct Oge {
        let ad: String
        let kap: Int?
        let atla: Bool
        let isaretli: Bool
    }

    // Çıktı
    var bloklar: [MetinBlogu] = []
    /// Kap numarası → üst kap; 0 kök kaptır.
    var kapEbeveyni: [Int?] = [nil]
    /// Kap numarası → içindeki son alt kabın numarası (kaplar belge sırasıyla numaralanır).
    var kapSonu: [Int] = [0]
    var makaleler: [Int] = []
    var anaBolumler: [Int] = []
    var belgeBasligi: String?
    var ogBaslik: String?
    var ilkH1: String?
    /// Kap numarası → kap işaretli bir kutu mu ya da onun içinde mi.
    var kapIsaretAltinda: [Bool] = [false]
    /// Blok numarası → onu içeren en yakın işaretli kutunun kap numarası.
    var blokIsaretleri: [Int?] = []
    /// Tarama görev iptaliyle yarıda kesildi.
    private(set) var iptalEdildi = false

    // Durum
    private var yigin: [Oge] = []
    private var kapYigini: [Int] = [0]
    /// Açık öğelerin yığındaki yerleri, ada göre (kapatma ve kapsam denetimi O(1)).
    private var yerler: [String: [Int]] = [:]
    /// `kapsamSiniri` öğelerinin yerleri; liste için `ul`/`ol` de sınırdır.
    private var sinirYerleri: [Int] = []
    private var listeSinirYerleri: [Int] = []
    /// Açık işaretli kutuların kap numaraları.
    private var isaretYigini: [Int] = []
    private var etiketSayisi = 0
    private var acikBlok = 0
    private var atlaSayisi = 0
    private var yabanciSayisi = 0
    private var tampon = ""
    private var tamponToplam = 0
    private var tamponBaglanti = 0
    /// Okunan ilk `h1`in yığındaki yeri.
    private var h1Yeri: Int?
    private var h1Tampon = ""

    private func acikMi(_ ad: String) -> Bool { !(yerler[ad]?.isEmpty ?? true) }

    // MARK: Tarama

    mutating func tara(_ html: String) {
        let s = html.unicodeScalars
        var i = s.startIndex
        var metinBasi = i
        while i < s.endIndex {
            if s[i] == "<", Self.isaretMi(s, i) {
                etiketSayisi += 1
                if etiketSayisi % Self.iptalAraligi == 0, Task.isCancelled {
                    iptalEdildi = true
                    return
                }
                // Önce etiketten önceki metin, sonra etiket: metin kendi bağlamına (blok, bağlantı) yazılır.
                if metinBasi < i { metinEkle(String(s[metinBasi..<i])) }
                i = isaret(s, i)
                metinBasi = i
            } else {
                i = s.index(after: i)
            }
        }
        if metinBasi < s.endIndex { metinEkle(String(s[metinBasi...])) }
        bosalt()
        while !yigin.isEmpty { cikar() }
        kapSonu[0] = kapEbeveyni.count - 1
    }

    private static func asciiHarf(_ c: Unicode.Scalar) -> Bool { ("a"..."z").contains(c) || ("A"..."Z").contains(c) }
    private static func bosluk(_ c: Unicode.Scalar) -> Bool { c == " " || c == "\n" || c == "\t" || c == "\r" || c == "\u{0C}" }
    private static func kucuk(_ c: Unicode.Scalar) -> Unicode.Scalar {
        ("A"..."Z").contains(c) ? Unicode.Scalar(c.value + 32)! : c
    }

    /// `bas`tan itibaren `desen`i (ASCII, büyük/küçük harf duyarsız) arar; bulunursa başlangıcı.
    private static func bul(_ s: String.UnicodeScalarView, _ desen: [Unicode.Scalar],
                            _ bas: String.UnicodeScalarView.Index) -> String.UnicodeScalarView.Index? {
        guard let ilk = desen.first else { return bas }
        var i = bas
        while i < s.endIndex {
            if kucuk(s[i]) == ilk {
                var j = s.index(after: i)
                var k = 1
                while k < desen.count, j < s.endIndex, kucuk(s[j]) == desen[k] { j = s.index(after: j); k += 1 }
                if k == desen.count { return i }
            }
            i = s.index(after: i)
        }
        return nil
    }

    /// `<` işaretleme mi başlatıyor (etiket, kapanış, yorum, `<!…>`/`<?…>`)? Değilse düz metindir.
    private static func isaretMi(_ s: String.UnicodeScalarView, _ bas: String.UnicodeScalarView.Index) -> Bool {
        let i = s.index(after: bas)
        guard i < s.endIndex else { return false }
        let c = s[i]
        if c == "!" || c == "?" || asciiHarf(c) { return true }
        return c == "/" && s.index(after: i) < s.endIndex
    }

    /// `isaretMi` olan `<`den başlayan işaretlemeyi işler ve sonrasını döndürür.
    private mutating func isaret(_ s: String.UnicodeScalarView, _ bas: String.UnicodeScalarView.Index)
        -> String.UnicodeScalarView.Index {
        var i = s.index(after: bas)
        let c = s[i]
        if c == "!" || c == "?" {
            let j = s.index(after: i)
            let yorum = c == "!" && j < s.endIndex && s[j] == "-" && s.index(after: j) < s.endIndex
                && s[s.index(after: j)] == "-"
            if yorum {
                let ic = s.index(i, offsetBy: 3)
                guard let son = Self.bul(s, ["-", "-", ">"], ic) else { return s.endIndex }
                return s.index(son, offsetBy: 3)
            }
            guard let son = Self.bul(s, [">"], i) else { return s.endIndex }
            return s.index(after: son)
        }
        if c == "/" {
            let j = s.index(after: i)
            if !Self.asciiHarf(s[j]) {
                guard let son = Self.bul(s, [">"], j) else { return s.endIndex }
                return s.index(after: son)
            }
            var ad = ""
            i = adOku(s, j, &ad)
            guard let son = Self.bul(s, [">"], i) else { return s.endIndex }
            kapanis(ad)
            return s.index(after: son)
        }
        var ad = ""
        i = adOku(s, i, &ad)
        var nitelikler: [String: String] = [:]
        var kendiKapanan = false
        while true {
            while i < s.endIndex, Self.bosluk(s[i]) { i = s.index(after: i) }
            guard i < s.endIndex else { return s.endIndex }  // bitmemiş etiket atılır
            if s[i] == ">" { i = s.index(after: i); break }
            if s[i] == "/" {
                i = s.index(after: i)
                if i < s.endIndex, s[i] == ">" { kendiKapanan = true }
                continue
            }
            var nad = ""
            while i < s.endIndex, !Self.bosluk(s[i]), s[i] != "/", s[i] != ">", !(s[i] == "=" && !nad.isEmpty) {
                nad.unicodeScalars.append(Self.kucuk(s[i]))
                i = s.index(after: i)
            }
            while i < s.endIndex, Self.bosluk(s[i]) { i = s.index(after: i) }
            var deger = ""
            if i < s.endIndex, s[i] == "=" {
                i = s.index(after: i)
                while i < s.endIndex, Self.bosluk(s[i]) { i = s.index(after: i) }
                if i < s.endIndex, s[i] == "\"" || s[i] == "'" {
                    let tirnak = s[i]
                    i = s.index(after: i)
                    let degerBasi = i
                    while i < s.endIndex, s[i] != tirnak { i = s.index(after: i) }
                    guard i < s.endIndex else { return s.endIndex }
                    deger = String(s[degerBasi..<i])
                    i = s.index(after: i)
                } else {
                    let degerBasi = i
                    while i < s.endIndex, !Self.bosluk(s[i]), s[i] != ">" { i = s.index(after: i) }
                    deger = String(s[degerBasi..<i])
                }
            }
            if !nad.isEmpty, nitelikler[nad] == nil { nitelikler[nad] = deger }
        }
        if Self.hamMetin.contains(ad) {
            // İçerik kapanış etiketine dek ham metindir; yalnız <title> okunur.
            let kapanisDeseni: [Unicode.Scalar] = ["<", "/"] + Array(ad.unicodeScalars)
            var ara = i
            var icSonu = s.endIndex
            var sonra = s.endIndex
            while let k = Self.bul(s, kapanisDeseni, ara) {
                let ardi = s.index(k, offsetBy: kapanisDeseni.count)
                if ardi == s.endIndex || Self.bosluk(s[ardi]) || s[ardi] == "/" || s[ardi] == ">" {
                    icSonu = k
                    sonra = Self.bul(s, [">"], ardi).map { s.index(after: $0) } ?? s.endIndex
                    break
                }
                ara = ardi
            }
            if ad == "title", belgeBasligi == nil, yabanciSayisi == 0 {
                let baslik = sadelestir(HTMLAyiklayici.varliklariCoz(String(s[i..<icSonu])))
                if !baslik.isEmpty { belgeBasligi = baslik }
            }
            if acikMi("head"), !Self.basIcerigi.contains(ad) { kapanis("head") }
            return sonra
        }
        acilis(ad, nitelikler, kendiKapanan: kendiKapanan)
        return i
    }

    private func adOku(_ s: String.UnicodeScalarView, _ bas: String.UnicodeScalarView.Index, _ ad: inout String)
        -> String.UnicodeScalarView.Index {
        var i = bas
        while i < s.endIndex, !Self.bosluk(s[i]), s[i] != "/", s[i] != ">" {
            ad.unicodeScalars.append(Self.kucuk(s[i]))
            i = s.index(after: i)
        }
        return i
    }

    // MARK: Öğeler

    private mutating func acilis(_ ad: String, _ nitelikler: [String: String], kendiKapanan: Bool) {
        if acikMi("head"), !Self.basIcerigi.contains(ad) { kapanis("head") }
        if Self.pKapatanlar.contains(ad) { kapsamdaKapat("p", sinirlar: sinirYerleri) }
        if ad == "li" { kapsamdaKapat("li", sinirlar: listeSinirYerleri) }
        if Self.basliklar.contains(ad), let ust = yigin.last, Self.basliklar.contains(ust.ad) {
            kapatYerden(yigin.count - 1)
        }

        if Self.bosOgeler.contains(ad) {
            switch ad {
            case "br": metinEkle(" ")
            case "hr": if acikBlok == 0 { bosalt() }
            case "meta":
                let ozellik = (nitelikler["property"] ?? nitelikler["name"])?.lowercased()
                if ozellik == "og:title", ogBaslik == nil, let icerik = nitelikler["content"] {
                    let b = sadelestir(HTMLAyiklayici.varliklariCoz(icerik))
                    if !b.isEmpty { ogBaslik = b }
                }
            default: break
            }
            return
        }
        // Yabancı (svg/math) içerikte `/>` gerçekten kapatır; HTML öğelerinde yok sayılır (tarayıcı gibi).
        if kendiKapanan, yabanciSayisi > 0 || ad == "svg" || ad == "math" { return }
        // Aşırı derin belge: öğe açılmaz, metni bulunduğu bağlamda kalır.
        guard yigin.count < Self.enDerin else { return }

        let blokTuru = Self.blokTurleri[ad]
        let satirIci = Self.satirIci.contains(ad)
        if blokTuru != nil || (!satirIci && acikBlok == 0) { bosalt() }

        // class/id süzgeci (K1, R3-36): kutular işaretlenir (taramada atlanmaz; seçimde düşer ya da, ana metni
        // sarıyorsa, yok sayılır). Paragraf, liste öğesi ve alıntı blokları işaretliyse atlanır; başlıklar
        // süzülmez (NOS'un `…_headerElement` ara başlıkları).
        let suzulur = !satirIci && !Self.muaf.contains(ad)
        let kutu = blokTuru == nil && !satirIci
        let olumsuzSinif = suzulur && blokTuru != .baslik && HTMLAyiklayici.olumsuzSinif(nitelikler)
        let atla = Self.atlananlar.contains(ad) || nitelikler["hidden"] != nil
            || (suzulur && Self.rolOlumsuz(nitelikler))
            || (!kutu && olumsuzSinif)
        let isaretli = !atla && kutu && olumsuzSinif
        var kap: Int?
        if blokTuru == nil, !satirIci {
            let k = kapEbeveyni.count
            kapEbeveyni.append(kapYigini.last)
            kapIsaretAltinda.append(isaretli || !isaretYigini.isEmpty)
            kapSonu.append(k)
            kapYigini.append(k)
            kap = k
            if atlaSayisi == 0, !atla {
                if ad == "article" { makaleler.append(k) }
                if ad == "main" { anaBolumler.append(k) }
            }
        }
        let yer = yigin.count
        yigin.append(Oge(ad: ad, kap: kap, atla: atla, isaretli: isaretli))
        yerler[ad, default: []].append(yer)
        if Self.kapsamSiniri.contains(ad) { sinirYerleri.append(yer) }
        if Self.kapsamSiniri.contains(ad) || ad == "ul" || ad == "ol" { listeSinirYerleri.append(yer) }
        if isaretli, let kap { isaretYigini.append(kap) }
        if blokTuru != nil { acikBlok += 1 }
        if atla { atlaSayisi += 1 }
        if ad == "svg" || ad == "math" { yabanciSayisi += 1 }
        if ad == "h1", ilkH1 == nil, h1Yeri == nil, yabanciSayisi == 0, !acikMi("template") {
            h1Yeri = yigin.count - 1
            h1Tampon = ""
        }
    }

    private static func rolOlumsuz(_ n: [String: String]) -> Bool {
        guard let rol = n["role"]?.lowercased() else { return false }
        return olumsuzRoller.contains(rol)
    }


    private mutating func kapanis(_ ad: String) {
        if ad == "br" { metinEkle(" "); return }
        guard let yer = yerler[ad]?.last else { return }
        kapatYerden(yer)
    }

    /// `ad` en yakın sınır öğesinin üstünde açıksa onu (ve üstündekileri) kapatır. O(1) denetim.
    private mutating func kapsamdaKapat(_ ad: String, sinirlar: [Int]) {
        guard let yer = yerler[ad]?.last, yer > (sinirlar.last ?? -1) else { return }
        kapatYerden(yer)
    }

    /// Yığını `yer`e dek (o dahil) kapatır. Kapanan bir blok ya da (blok dışındayken) bir kap varsa
    /// tampon önce boşaltılır.
    private mutating func kapatYerden(_ yer: Int) {
        let blokKapanir = yigin[yer...].contains { Self.blokTurleri[$0.ad] != nil }
        let kapKapanir = yigin[yer...].contains { !Self.satirIci.contains($0.ad) }
        if blokKapanir || (acikBlok == 0 && kapKapanir) { bosalt() }
        while yigin.count > yer { cikar() }
    }

    private mutating func cikar() {
        let o = yigin.removeLast()
        yerler[o.ad]?.removeLast()
        if sinirYerleri.last == yigin.count { sinirYerleri.removeLast() }
        if listeSinirYerleri.last == yigin.count { listeSinirYerleri.removeLast() }
        if o.isaretli { isaretYigini.removeLast() }
        if Self.blokTurleri[o.ad] != nil { acikBlok -= 1 }
        if o.atla { atlaSayisi -= 1 }
        if o.ad == "svg" || o.ad == "math" { yabanciSayisi -= 1 }
        if let k = o.kap {
            kapSonu[k] = kapEbeveyni.count - 1
            kapYigini.removeLast()
        }
        if h1Yeri == yigin.count {
            let b = sadelestir(h1Tampon)
            if !b.isEmpty { ilkH1 = b }
            h1Yeri = nil
            h1Tampon = ""
        }
    }

    // MARK: Metin

    private mutating func metinEkle(_ ham: String) {
        guard atlaSayisi == 0 || h1Yeri != nil else { return }
        let metin = gorunmezleriAt(HTMLAyiklayici.varliklariCoz(ham))
        if h1Yeri != nil { h1Tampon += metin }
        guard atlaSayisi == 0 else { return }
        tampon += metin
        let n = metin.unicodeScalars.reduce(0) { $0 + ($1.properties.isWhitespace ? 0 : 1) }
        tamponToplam += n
        if acikMi("a") { tamponBaglanti += n }
    }

    /// Tamponu blok yapar: tür açık bloklardan (başlık > alıntı > liste > paragraf), kap en yakın kaptır.
    /// 3 sözcükten kısa paragraf atılır.
    private mutating func bosalt() {
        defer { tampon = ""; tamponToplam = 0; tamponBaglanti = 0 }
        let metin = sadelestir(tampon)
        guard !metin.isEmpty else { return }
        let tur: MetinBlogu.Tur
        if ["h1", "h2", "h3", "h4"].contains(where: acikMi) { tur = .baslik }
        else if acikMi("blockquote") { tur = .alinti }
        else if acikMi("li") { tur = .liste }
        else { tur = .paragraf }
        guard tur != .paragraf || sozcukSayisi(metin) >= 3 else { return }
        let oran = tamponToplam > 0 ? Double(tamponBaglanti) / Double(tamponToplam) : 0
        bloklar.append(MetinBlogu(tur: tur, metin: metin, baglantiOrani: oran, kap: kapYigini.last ?? 0))
        blokIsaretleri.append(isaretYigini.last)
    }
}
