import Foundation

/// EPUB içe almanın hataları. Hepsi sakin bir nota çevrilir; hiçbiri çökmez.
public enum EpubHatasi: Error, Equatable, Sendable {
    /// Dosya bir ZIP arşivi değil (EOCD bulunamadı).
    case zipDegil
    /// Kayıt şifreli (bayrak 0).
    case sifreli
    /// ZIP64, çok diskli arşiv ya da depolama/deflate dışı yöntem.
    case desteklenmeyen
    /// Sınırların dışına taşan ofset, bozuk akış, CRC ya da boyut uyuşmazlığı.
    case bozuk
    /// Kayıt, arşiv ya da dosya sınırı aşıldı.
    case cokBuyuk
    /// DRM ile korunmuş kitap.
    case korumali
    /// Okunabilir metin yok.
    case metinYok
}

/// E-kitabın bir bölümü: başlığı ve düz metni (paragraflar `"\n\n"` ile ayrılmış).
public struct EpubBolumu: Equatable, Sendable {
    public var baslik: String
    public var metin: String

    public init(baslik: String, metin: String) {
        self.baslik = baslik; self.metin = metin
    }
}

/// Okunan e-kitap: OPF'deki başlık (yoksa `nil`) ve dolu bölümler, okuma sırasıyla.
public struct EpubKitabi: Equatable, Sendable {
    public var baslik: String?
    public var bolumler: [EpubBolumu]

    public init(baslik: String?, bolumler: [EpubBolumu]) {
        self.baslik = baslik; self.bolumler = bolumler
    }
}

/// EPUB'dan bölümlere (K9). Bellekte çalışır; hazırlanmış ya da bozuk dosya hiçbir zaman çökertmez,
/// sonuç ya kitap ya da bir `EpubHatasi`dır (R4-9).
public enum EpubOkuyucu {
    /// Dosya sınırı (K8): 100 MB.
    public static let enBuyukDosya = 100 << 20
    /// Bundan az sözcüklü belge (kapak, ithaf) bölüm olmaz, komşusuna eklenir (K9).
    public static let kisaBelgeSozcuk = 30

    /// Sıra:
    /// 1. boyut ve ZIP; 2. `META-INF/rights.xml` → `.korumali`;
    /// 3. OPF (`container.xml`'in ilk `rootfile`'ı, yoksa ilk `.opf` kaydı, o da yoksa OPF'siz);
    /// 4. içindekiler (EPUB3 nav, yoksa EPUB2 NCX); 5. omurga belgeleri (nav ve `linear="no"` hariç;
    ///    hiç yoksa arşivdeki bütün HTML belgeleri, ada göre); 6. `encryption.xml` bir omurga belgesini
    ///    gösteriyorsa `.korumali`; 7. her belge metne çevrilir, okunamayan atlanır;
    /// 8. kısa belgeler birleştirilir; dolu bölüm yoksa `.metinYok`.
    ///
    /// Hiçbir belge okunamadıysa ve hepsi aynı hatayı verdiyse (ör. `.sifreli`) o hata fırlatılır.
    public static func oku(_ veri: Data, enCok: Int = enBuyukDosya) throws(EpubHatasi) -> EpubKitabi {
        guard veri.count <= enCok else { throw .cokBuyuk }
        let zip = try ZipArsivi(veri)
        if zip.bul("META-INF/rights.xml") != nil { throw .korumali }

        let paket = opfYolu(zip).flatMap { yol in belge(zip, yol).map { Paket(isaretleriTara($0), yol: yol) } }
        let navYolu = paket?.navYolu
        var icindekiler: [(yol: String, baslik: String)] = []
        if let n = navYolu, let s = belge(zip, n) { icindekiler = navIcindekileri(isaretleriTara(s), yol: n) }
        if icindekiler.isEmpty, let n = paket?.ncxYolu, let s = belge(zip, n) {
            icindekiler = ncxIcindekileri(isaretleriTara(s), yol: n)
        }
        var basliklar: [String: String] = [:]
        for g in icindekiler where basliklar[g.yol.lowercased()] == nil { basliklar[g.yol.lowercased()] = g.baslik }

        var belgeler = paket?.omurgaBelgeleri ?? []
        if belgeler.isEmpty {
            let nav = navYolu?.lowercased()
            belgeler = zip.adlar.filter { htmlUzantili($0) && $0.lowercased() != nav }
                .sorted { $0.lowercased() < $1.lowercased() }
        }

        if let s = belge(zip, "META-INF/encryption.xml") {
            var sifreli: Set<String> = []
            for case let .ac("cipherreference", n, _) in isaretleriTara(s) {
                if let uri = n["uri"] { sifreli.insert(yolCoz(temel: "", href: uri).lowercased()) }
            }
            if belgeler.contains(where: { sifreli.contains($0.lowercased()) }) { throw .korumali }
        }

        var okunanlar: [(baslik: String?, metin: String)] = []
        var hatalar: [EpubHatasi] = []
        for yol in belgeler {
            guard let ad = zip.bul(yol) else { hatalar.append(.bozuk); continue }
            let ham: Data
            do { ham = try zip.veri(ad) } catch { hatalar.append(error); continue }
            let x = xhtmlMetni(xmlMetniCoz(ham))
            guard !x.metin.isEmpty else { continue }   // yalnız resim, boş belge
            okunanlar.append((basliklar[yol.lowercased()] ?? x.ilkBaslik, x.metin))
        }
        if okunanlar.isEmpty, let ilk = hatalar.first, hatalar.count == belgeler.count,
           hatalar.allSatisfy({ $0 == ilk }) {
            throw ilk
        }

        let bolumler = birlestir(okunanlar)
        guard !bolumler.isEmpty else { throw .metinYok }
        return EpubKitabi(baslik: paket?.baslik, bolumler: bolumler)
    }

    // MARK: Kayıtlar

    /// Kaydın (büyük/küçük harf duyarsız) metni; yoksa ya da okunamazsa `nil`.
    private static func belge(_ zip: ZipArsivi, _ yol: String) -> String? {
        guard let ad = zip.bul(yol), let d = try? zip.veri(ad) else { return nil }
        return xmlMetniCoz(d)
    }

    private static func htmlUzantili(_ yol: String) -> Bool {
        let k = yol.lowercased()
        return k.hasSuffix(".xhtml") || k.hasSuffix(".html") || k.hasSuffix(".htm")
    }

    private static func ogeler(_ s: String?) -> [Substring] {
        (s ?? "").split(whereSeparator: \.isWhitespace)
    }

    /// `container.xml`'in ilk `rootfile`'ının `full-path`'i (arşivde varsa), yoksa adı `.opf` ile biten ilk kayıt.
    private static func opfYolu(_ zip: ZipArsivi) -> String? {
        if let s = belge(zip, "META-INF/container.xml") {
            for case let .ac("rootfile", n, _) in isaretleriTara(s) {
                guard let y = n["full-path"], !y.isEmpty else { continue }
                let yol = yolCoz(temel: "", href: y)
                if zip.bul(yol) != nil { return yol }
                break
            }
        }
        return zip.adlar.first { $0.lowercased().hasSuffix(".opf") }
    }

    // MARK: OPF

    private struct Oge {
        let yol: String
        let tur: String
        let ozellikler: [Substring]

        var nav: Bool { ozellikler.contains("nav") }
        var html: Bool {
            tur == "application/xhtml+xml" || tur == "text/html" || EpubOkuyucu.htmlUzantili(yol)
        }
    }

    private struct Paket {
        var baslik: String?
        var ogeler: [String: Oge] = [:]
        var ogeSirasi: [String] = []
        var omurga: [(idref: String, linear: String?)] = []
        var toc: String?

        init(_ olaylar: [IsaretOlayi], yol: String) {
            var baslikTampon: String?
            for o in olaylar {
                switch o {
                case let .ac("title", _, kendiKapanir):
                    if baslik == nil, baslikTampon == nil, !kendiKapanir { baslikTampon = "" }
                case .kapa("title"):
                    if let t = baslikTampon {
                        let b = sadelestir(t)
                        if !b.isEmpty { baslik = b }
                        baslikTampon = nil
                    }
                case let .metin(t):
                    if baslikTampon != nil { baslikTampon? += t }
                case let .ac("item", n, _):
                    guard let id = n["id"], let href = n["href"], ogeler[id] == nil else { continue }
                    ogeler[id] = Oge(yol: yolCoz(temel: yol, href: href),
                                     tur: (n["media-type"] ?? "").trimmingCharacters(in: .whitespaces).lowercased(),
                                     ozellikler: EpubOkuyucu.ogeler(n["properties"]))
                    ogeSirasi.append(id)
                case let .ac("spine", n, _):
                    if toc == nil { toc = n["toc"] }
                case let .ac("itemref", n, _):
                    if let idref = n["idref"] { omurga.append((idref, n["linear"])) }
                default:
                    break
                }
            }
        }

        /// EPUB3 içindekiler belgesi: `properties`'i `nav` içeren ilk öğe.
        var navYolu: String? {
            ogeSirasi.lazy.compactMap { ogeler[$0] }.first { $0.nav }?.yol
        }

        /// EPUB2 NCX: `spine`'ın `toc` kimliği, yoksa NCX türündeki ilk öğe.
        var ncxYolu: String? {
            if let t = toc, let o = ogeler[t] { return o.yol }
            return ogeSirasi.lazy.compactMap { ogeler[$0] }.first { $0.tur == "application/x-dtbncx+xml" }?.yol
        }

        /// Okunacak omurga belgeleri, sırayla ve birer kez: HTML olan, nav olmayan, `linear="no"` olmayan.
        var omurgaBelgeleri: [String] {
            let nav = navYolu?.lowercased()
            var gorulen: Set<String> = []
            var sonuc: [String] = []
            for r in omurga {
                guard let o = ogeler[r.idref], o.html, !o.nav, o.yol.lowercased() != nav,
                      r.linear?.trimmingCharacters(in: .whitespaces).lowercased() != "no",
                      gorulen.insert(o.yol.lowercased()).inserted else { continue }
                sonuc.append(o.yol)
            }
            return sonuc
        }
    }

    // MARK: İçindekiler

    /// EPUB3 nav: `type`'ı `toc` içeren ilk `nav`'ın `a` bağlantıları, sırayla.
    private static func navIcindekileri(_ olaylar: [IsaretOlayi], yol: String) -> [(yol: String, baslik: String)] {
        var sonuc: [(yol: String, baslik: String)] = []
        var derinlik = 0
        var tocDerinligi: Int?
        var baglanti: (yol: String, metin: String)?
        func bitir() {
            if let b = baglanti {
                let t = sadelestir(b.metin)
                if !t.isEmpty { sonuc.append((b.yol, t)) }
            }
            baglanti = nil
        }
        for o in olaylar {
            switch o {
            case let .ac("nav", n, kendiKapanir):
                guard !kendiKapanir else { continue }
                derinlik += 1
                if tocDerinligi == nil, ogeler(n["type"]).contains("toc") { tocDerinligi = derinlik }
            case .kapa("nav"):
                guard derinlik > 0 else { continue }
                if tocDerinligi == derinlik {
                    bitir()
                    return sonuc
                }
                derinlik -= 1
            case let .ac("a", n, kendiKapanir):
                guard tocDerinligi != nil else { continue }
                bitir()
                if !kendiKapanir, let href = n["href"] { baglanti = (yolCoz(temel: yol, href: href), "") }
            case .kapa("a"):
                bitir()
            case let .metin(t):
                if baglanti != nil { baglanti?.metin += t }
            default:
                break
            }
        }
        bitir()
        return sonuc
    }

    /// EPUB2 NCX: `navMap` içindeki her `navPoint`'in `navLabel/text`'i ve `content/@src`'si, sırayla.
    private static func ncxIcindekileri(_ olaylar: [IsaretOlayi], yol: String) -> [(yol: String, baslik: String)] {
        var sonuc: [(yol: String, baslik: String)] = []
        var haritada = false, etikette = false, metinde = false
        var tampon = ""
        var bekleyen: String?
        for o in olaylar {
            switch o {
            case .ac("navmap", _, false): haritada = true
            case .kapa("navmap"): haritada = false
            case .ac("navpoint", _, _): bekleyen = nil
            case .ac("navlabel", _, false):
                etikette = true
                tampon = ""
            case .kapa("navlabel"):
                if etikette { bekleyen = sadelestir(tampon) }
                etikette = false
                metinde = false
            case .ac("text", _, false): metinde = etikette
            case .kapa("text"): metinde = false
            case let .metin(t):
                if metinde { tampon += t }
            case let .ac("content", n, _):
                guard haritada, let src = n["src"], let b = bekleyen, !b.isEmpty else { continue }
                sonuc.append((yolCoz(temel: yol, href: src), b))
                bekleyen = nil
            default:
                break
            }
        }
        return sonuc
    }

    // MARK: Birleştirme

    /// K9: `kisaBelgeSozcuk`'tan az sözcüklü belge sonrakinin başına eklenir (başlıksız sonrakine başlığını
    /// verir); sonda kalırsa öncekinin sonuna eklenir. Başlıksız bölüm "Bölüm N" olur.
    private static func birlestir(_ belgeler: [(baslik: String?, metin: String)]) -> [EpubBolumu] {
        var bolumler: [(baslik: String?, metin: String)] = []
        var bekleyen: (baslik: String?, metin: String)?
        for (i, b) in belgeler.enumerated() {
            var parca = b
            if let p = bekleyen {
                parca = (b.baslik ?? p.baslik, p.metin + "\n\n" + b.metin)
                bekleyen = nil
            }
            if sozcukSayisi(b.metin) < kisaBelgeSozcuk {
                if i < belgeler.count - 1 {
                    bekleyen = parca
                    continue
                }
                if let son = bolumler.indices.last {
                    bolumler[son].metin += "\n\n" + parca.metin
                    if bolumler[son].baslik == nil { bolumler[son].baslik = parca.baslik }
                    continue
                }
            }
            bolumler.append(parca)
        }
        return bolumler.enumerated().map { i, b in EpubBolumu(baslik: b.baslik ?? "Bölüm \(i + 1)", metin: b.metin) }
    }

    private static func sozcukSayisi(_ s: String) -> Int {
        var sayi = 0
        var icinde = false
        for c in s.unicodeScalars {
            if c.properties.isWhitespace {
                icinde = false
            } else if !icinde {
                icinde = true
                sayi += 1
            }
        }
        return sayi
    }
}

/// Kitabın `Metin`'i (K9): her bölüm ayrı `sayfalaraBol` ile bölünür, sayfa bölüm sınırını aşmaz; sayfasız
/// bölüm atlanır. `baslik` çağıranın verdiği, 60 karaktere kısaltılmış başlıktır (R4-19). Sayfa yoksa `nil`.
public func epubMetni(_ k: EpubKitabi, baslik: String, tarih: Date) -> Metin? {
    var sayfalar: [String] = []
    var bolumler: [MetinBolumu] = []
    for b in k.bolumler {
        let s = sayfalaraBol(b.metin)
        guard !s.isEmpty else { continue }
        bolumler.append(MetinBolumu(baslik: b.baslik, ilkSayfa: sayfalar.count))
        sayfalar += s
    }
    guard !sayfalar.isEmpty else { return nil }
    return Metin(baslik: baslik, kaynak: .epub, sayfalar: sayfalar, eklenme: tarih, bolumler: bolumler)
}

/// E-kitap açılamayınca Kitaplık'ta görünen tek cümlelik sakin not.
public func epubHataMetni(_ h: EpubHatasi) -> String {
    switch h {
    case .zipDegil, .bozuk: "Bu e-kitap açılamadı; dosya bozuk görünüyor."
    case .sifreli, .korumali: "Bu e-kitap korumalı (DRM); Plaatje korumalı kitapları açamıyor."
    case .desteklenmeyen: "Bu e-kitabın sıkıştırma biçimi desteklenmiyor."
    case .cokBuyuk: "Bu e-kitap çok büyük; 100 MB'tan küçük bir kitap dene."
    case .metinYok: "Bu e-kitapta okunacak metin bulunamadı."
    }
}
