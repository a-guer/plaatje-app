#if os(macOS)
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
import PlaatjeCore

// Oku ekranının saf düzen mantığı: belirteçleri akış öğelerine çevirmek, satırlara kırmak ve
// resim–sözcük ölçüleri. Görünümden bağımsızdır ve sınanır (AkisMantigiTests).

// MARK: - Akış öğeleri

/// Akıştaki bir öğenin türü. Satır yalnız `.bosluk` öğelerinde kırılabilir; aralarında boşluk
/// olmayan kutular (sözcük + noktalama) birbirine yapışıktır.
enum AkisTuru: Hashable, Sendable {
    /// Sözcük ya da sayı: kendi görünümü olan kutu.
    case sozcuk
    /// Noktalama kutusu. Kapanan noktalama önceki sözcüğe, açılan noktalama sonrakine yapışıktır.
    case noktalama
    /// Kırılma fırsatı; satır başında ve sonunda genişlik almaz.
    case bosluk
    /// Kırılmaz boşluk: tek başına duran noktalamadan (ör. tire) önce; noktalama satır başlatmaz.
    case yapisikBosluk
    /// Paragraf sonu (`\n\n`): yeni satır ve dikey boşluk.
    case paragraf
}

struct AkisOgesi: Equatable, Sendable {
    let tur: AkisTuru
    let metin: String
    /// `.sozcuk` için okuma parçasının dizideki sırası.
    let parca: Int?
}

/// Okuma parçalarını akış öğelerine çevirir. `baslik` verilir ve ilk paragraf ona eşitse (metnin
/// başlık satırı) o paragraf atlanır: başlık araç çubuğunda Fraunces ile durur.
func akisOgeleri(_ parcalar: [OkumaParcasi], baslik: String? = nil) -> [AkisOgesi] {
    var sonuc: [AkisOgesi] = []
    sonuc.reserveCapacity(parcalar.count * 2)
    for (sira, p) in parcalar.enumerated() {
        let sayiMi = !p.kelimeMi && p.metin.contains { $0.isLetter || $0.isNumber }
        if p.kelimeMi || sayiMi {
            sonuc.append(AkisOgesi(tur: .sozcuk, metin: p.metin, parca: sira))
            continue
        }
        let kosular = boslukKosulari(p.metin)
        for (k, kosu) in kosular.enumerated() {
            if kosu.bosluk {
                let paragraf = kosu.metin.filter(\.isNewline).count >= 2
                sonuc.append(AkisOgesi(tur: paragraf ? .paragraf : .bosluk, metin: kosu.metin, parca: nil))
                continue
            }
            // Noktalama koşusu. Önünde boşluk varsa ve ardından sözcük gelmiyorsa (sonra yine
            // boşluk ya da sayfa sonu) tek başınadır: önündeki boşluk kırılmaz olur.
            let ondenBosluk = k > 0
            let sondaVeSozcugeYapisik = k == kosular.count - 1 && sira + 1 < parcalar.count
            if ondenBosluk && !sondaVeSozcugeYapisik,
               let son = sonuc.last, son.tur == .bosluk {
                sonuc[sonuc.count - 1] = AkisOgesi(tur: .yapisikBosluk, metin: son.metin, parca: nil)
            }
            sonuc.append(AkisOgesi(tur: .noktalama, metin: kosu.metin, parca: nil))
        }
    }
    sonuc = paragraflariSadelestir(sonuc)
    // Başlık kararı çekirdekte tek yerde verilir (R3-16); burada yalnız ilk paragrafa kadar atılır.
    if let baslik,
       govdeBaslangici(belirtecler: parcalar.map { Belirtec(metin: $0.metin, kelimeMi: $0.kelimeMi) },
                       baslik: baslik) > 0 {
        sonuc = basligiAtla(sonuc)
    }
    return sonuc
}

private func boslukKosulari(_ metin: String) -> [(bosluk: Bool, metin: String)] {
    var kosular: [(bosluk: Bool, metin: String)] = []
    for ch in metin {
        let b = ch.isWhitespace
        if let son = kosular.last, son.bosluk == b {
            kosular[kosular.count - 1].metin.append(ch)
        } else {
            kosular.append((b, String(ch)))
        }
    }
    return kosular
}

/// Baştaki ve sondaki paragraf sonları atılır; art arda gelenler teke iner.
private func paragraflariSadelestir(_ ogeler: [AkisOgesi]) -> [AkisOgesi] {
    var sonuc: [AkisOgesi] = []
    for o in ogeler {
        if o.tur == .paragraf, sonuc.last.map({ $0.tur == .paragraf }) ?? true { continue }
        sonuc.append(o)
    }
    while sonuc.last?.tur == .paragraf { sonuc.removeLast() }
    return sonuc
}

/// İlk paragrafa (başlık satırı) kadar olan öğeleri atar. Atılıp atılmayacağına `govdeBaslangici` karar verir.
private func basligiAtla(_ ogeler: [AkisOgesi]) -> [AkisOgesi] {
    guard let p = ogeler.firstIndex(where: { $0.tur == .paragraf }) else { return ogeler }
    return Array(ogeler[(p + 1)...])
}

// MARK: - Satır kırma

struct AkisYerlesimi: Equatable, Sendable {
    struct Konum: Equatable, Sendable {
        var x: CGFloat
        var satir: Int
        /// Satır başında ya da sonunda kalan boşluk ve paragraf öğeleri görünmez (genişlik almaz).
        var gorunur: Bool
    }

    var konumlar: [Konum]
    /// Her satırın üst kenarı (paragraf aralıkları dahil).
    var satirUstleri: [CGFloat]
    var yukseklik: CGFloat
    /// En geniş satır.
    var genislik: CGFloat
}

/// Öğeleri `enGenis` genişliğindeki satırlara açgözlü kırar; satır yüksekliği sabittir. Satır
/// yalnız `.bosluk` öğelerinde kırılır. Paragrafın son satırında tek bir birim kalırsa (dul) ve
/// önceki satırda en az üç birim varsa önceki satırın son birimi aşağı alınır.
///
/// Resimler burada yoktur: kelime konumları resimlerden bağımsızdır (resim gelince hiçbir şey
/// kaymaz). Resimler `resimleriYerlestir` ile sözcüklerin üstüne yerleşir.
func akisYerlestir(genislikler: [CGFloat], turler: [AkisTuru], enGenis: CGFloat,
                   satirYuksekligi: CGFloat, paragrafAraligi: CGFloat) -> AkisYerlesimi {
    precondition(genislikler.count == turler.count)
    var konumlar = Array(repeating: AkisYerlesimi.Konum(x: 0, satir: 0, gorunur: false), count: turler.count)
    var satirUstleri: [CGFloat] = []
    var y: CGFloat = 0
    var enGenisSatir: CGFloat = 0

    /// Birim: aralarında kırılma fırsatı olmayan öğeler.
    struct Birim { var ogeler: [Int]; var oncekiBosluk: [Int] }

    /// Bir satırın öğe konumları (x) ve genişliği; satır başındaki boşluk genişlik almaz.
    func diz(_ satir: [Int], _ birimler: [Birim]) -> (konumlar: [(Int, CGFloat, Bool)], genislik: CGFloat) {
        var x: CGFloat = 0
        var sonuc: [(Int, CGFloat, Bool)] = []
        for (k, b) in satir.enumerated() {
            for i in birimler[b].oncekiBosluk {
                sonuc.append((i, x, k > 0))
                if k > 0 { x += genislikler[i] }
            }
            for i in birimler[b].ogeler {
                sonuc.append((i, x, true))
                x += genislikler[i]
            }
        }
        return (sonuc, x)
    }

    // Paragraflara böl.
    var paragraflar: [[Int]] = [[]]
    for i in turler.indices {
        if turler[i] == .paragraf {
            paragraflar.append([])
        } else {
            paragraflar[paragraflar.count - 1].append(i)
        }
    }

    var ilkParagraf = true
    for paragraf in paragraflar {
        // Birimler.
        var birimler: [Birim] = []
        var bekleyenBosluk: [Int] = []
        var acik = false
        for i in paragraf {
            if turler[i] == .bosluk {
                bekleyenBosluk.append(i)
                acik = false
                continue
            }
            if acik, !birimler.isEmpty {
                birimler[birimler.count - 1].ogeler.append(i)
            } else {
                birimler.append(Birim(ogeler: [i], oncekiBosluk: bekleyenBosluk))
                bekleyenBosluk = []
                acik = true
            }
        }
        guard !birimler.isEmpty else { continue }

        // Açgözlü kırma: her satır birim sıralarının listesi.
        var satirlar: [[Int]] = [[]]
        for b in birimler.indices {
            let aday = satirlar[satirlar.count - 1] + [b]
            if satirlar[satirlar.count - 1].isEmpty || diz(aday, birimler).genislik <= enGenis {
                satirlar[satirlar.count - 1] = aday
            } else {
                satirlar.append([b])
            }
        }

        // Dul satır: son satırda tek birim, öncekinde en az üç birim ve ikisi sığıyorsa.
        if satirlar.count >= 2, satirlar[satirlar.count - 1].count == 1, satirlar[satirlar.count - 2].count >= 3 {
            let aday = satirlar[satirlar.count - 2].last!
            if diz([aday] + satirlar[satirlar.count - 1], birimler).genislik <= enGenis {
                satirlar[satirlar.count - 2].removeLast()
                satirlar[satirlar.count - 1].insert(aday, at: 0)
            }
        }

        if !ilkParagraf { y += paragrafAraligi }
        ilkParagraf = false
        for satir in satirlar {
            let s = satirUstleri.count
            satirUstleri.append(y)
            let dizilim = diz(satir, birimler)
            for (i, x, gorunur) in dizilim.konumlar { konumlar[i] = .init(x: x, satir: s, gorunur: gorunur) }
            enGenisSatir = max(enGenisSatir, dizilim.genislik)
            y += satirYuksekligi
        }
        // Paragrafın sonundaki boşluklar (son birimden sonra) görünmez.
        if let sonSatir = satirUstleri.indices.last {
            for i in bekleyenBosluk { konumlar[i] = .init(x: 0, satir: sonSatir, gorunur: false) }
        }
    }
    // Paragraf öğeleri: görünmez, bir önceki satıra bağlı.
    var sonSatir = 0
    for i in turler.indices {
        if turler[i] == .paragraf {
            konumlar[i] = .init(x: 0, satir: sonSatir, gorunur: false)
        } else {
            sonSatir = konumlar[i].satir
        }
    }
    return AkisYerlesimi(konumlar: konumlar, satirUstleri: satirUstleri, yukseklik: y, genislik: enGenisSatir)
}

// MARK: - Resimler

/// Bir resmin isteği: sözcüğün satırı, sözcüğün yatay merkezi ve resmin istenen boyutu.
struct ResimIstegi: Equatable, Sendable {
    var satir: Int
    var merkez: CGFloat
    var boyut: CGFloat
}

/// Resmin son yeri: sözcük merkezine göre yatay kayma, son boyut, görünür mü.
struct ResimYeri: Equatable, Sendable {
    var kayma: CGFloat
    var boyut: CGFloat
    var gorunur: Bool
}

/// Resimler kelimeleri itmez; çakışırlarsa resimler kıpırdar. Aynı satırda yan yana iki resim
/// (kenarlar arası en az `aralik`) çakışıyorsa:
/// 1. açık iki resme bölünür, her resim kendi sözcüğünden en çok `kaymaOrani` × boyut kayar;
/// 2. kayma yetmezse ikinci resim gereken kadar, en çok `enKucuk`'e dek küçülür;
/// 3. o da yetmezse ikinci resim gizlenir (sözcük tıklanabilir kalır, resmi baloncukta görünür).
func resimleriYerlestir(_ istekler: [ResimIstegi], aralik: CGFloat = OkumaOlculeri.resimAraligi,
                        kaymaOrani: CGFloat = 0.25, enKucuk: CGFloat = 30) -> [ResimYeri] {
    var sonuc = istekler.map { ResimYeri(kayma: 0, boyut: $0.boyut, gorunur: true) }
    let tolerans: CGFloat = 0.5
    for satir in Set(istekler.map(\.satir)) {
        let sira = istekler.indices.filter { istekler[$0].satir == satir }
            .sorted { (istekler[$0].merkez, $0) < (istekler[$1].merkez, $1) }
        guard sira.count >= 2 else { continue }
        let c = sira.map { istekler[$0].merkez }
        let sinir = sira.map { istekler[$0].boyut * kaymaOrani }
        let enAz = sira.map { min(enKucuk, istekler[$0].boyut) }
        var x = c
        var b = sira.map { istekler[$0].boyut }
        var gorunur = Array(repeating: true, count: sira.count)

        func acik(_ a: Int, _ z: Int) -> CGFloat { (b[a] + b[z]) / 2 + aralik - (x[z] - x[a]) }
        func ciftler() -> [(Int, Int)] {
            let g = sira.indices.filter { gorunur[$0] }
            return Array(zip(g, g.dropFirst()))
        }
        /// Açıkları komşulara böler; sınırlar içinde kalır. Zincirler birkaç geçişte oturur.
        func it() {
            for _ in 0..<40 {
                var degisti = false
                for (a, z) in ciftler() {
                    let gereken = acik(a, z)
                    guard gereken > 0.001 else { continue }
                    let solOda = max(0, x[a] - (c[a] - sinir[a]))
                    let sagOda = max(0, (c[z] + sinir[z]) - x[z])
                    var sol = min(gereken / 2, solOda)
                    var sag = min(gereken / 2, sagOda)
                    let kalan = gereken - sol - sag
                    if kalan > 0 {
                        let ek = min(kalan, sagOda - sag)
                        sag += ek
                        sol += min(kalan - ek, solOda - sol)
                    }
                    if sol + sag > 0.001 {
                        x[a] -= sol
                        x[z] += sag
                        degisti = true
                    }
                }
                if !degisti { break }
            }
        }

        it()
        // Her adım bir resmi küçültür ya da gizler: sonlu.
        for _ in 0..<(sira.count * 4) {
            guard let (a, z) = ciftler().first(where: { acik($0.0, $0.1) > tolerans }) else { break }
            if b[z] > enAz[z] + 0.001 {
                b[z] = max(enAz[z], (b[z] - 2 * acik(a, z)).rounded(.down))
            } else {
                gorunur[z] = false
                b[z] = istekler[sira[z]].boyut
            }
            x = c
            it()
        }
        for (k, i) in sira.enumerated() {
            sonuc[i] = ResimYeri(kayma: gorunur[k] ? x[k] - c[k] : 0, boyut: b[k], gorunur: gorunur[k])
        }
    }
    return sonuc
}

/// Satır kırma ve resim yerleri birlikte. `resimler[i]`: öğenin resim boyutu (yoksa 0).
/// Kelime konumları (`akis`) resimlerden bağımsızdır; `resimler` öğe sırasına göre resim yerleri.
struct OkumaYerlesimi: Equatable, Sendable {
    var akis: AkisYerlesimi
    var resimler: [Int: ResimYeri]
}

func okumaYerlestir(genislikler: [CGFloat], turler: [AkisTuru], resimler: [CGFloat], enGenis: CGFloat,
                    olcu: OkumaOlculeri) -> OkumaYerlesimi {
    let akis = akisYerlestir(genislikler: genislikler, turler: turler, enGenis: enGenis,
                             satirYuksekligi: olcu.satirYuksekligi, paragrafAraligi: olcu.paragrafAraligi)
    let resimli = resimler.indices.filter { resimler[$0] > 0 && akis.konumlar[$0].gorunur }
    let istekler = resimli.map { i in
        ResimIstegi(satir: akis.konumlar[i].satir, merkez: akis.konumlar[i].x + genislikler[i] / 2,
                    boyut: resimler[i])
    }
    let yerler = resimleriYerlestir(istekler, enKucuk: olcu.resimEnKucuk)
    var sonuc: [Int: ResimYeri] = [:]
    for (k, i) in resimli.enumerated() { sonuc[i] = yerler[k] }
    return OkumaYerlesimi(akis: akis, resimler: sonuc)
}

// MARK: - Erişilebilirlik

/// VoiceOver etiketi: sözcüğe hemen ardından gelen (araya boşluk girmeyen) noktalama katılır;
/// "hij?" soru işaretini korur. Yalnız eki olan sözcükler döner (öğe sırası → etiket).
func erisimEtiketleri(_ ogeler: [AkisOgesi]) -> [Int: String] {
    var sonuc: [Int: String] = [:]
    for i in ogeler.indices where ogeler[i].tur == .sozcuk {
        var ek = ""
        var j = i + 1
        while j < ogeler.count, ogeler[j].tur == .noktalama {
            ek += ogeler[j].metin
            j += 1
        }
        if !ek.isEmpty { sonuc[i] = ogeler[i].metin + ek }
    }
    return sonuc
}

// MARK: - Ölçüler

/// Okuma metninin satır ve resim ölçüleri. Her şey yazı boyutuyla orantılıdır; 23 pt'de satır
/// 74 pt, resim 44 pt (tuval). Yazı kutusu satırın ortasında durur (CSS satır yüksekliği gibi);
/// resim sözcüğün üstündedir ve üst satıra uzanan kısmı satır aralığına sığar.
struct OkumaOlculeri: Equatable, Sendable {
    static let boyutlar: [CGFloat] = [19, 21, 23, 26]
    static let varsayilan: CGFloat = 23
    /// Resim boyutları bu yazı boyutuna göre verilir (planın 44/30/20'si).
    static let tabanYazi: CGFloat = 23
    /// Sözcük kutusu (fareyle üstüne gelince görünen vurgu) yazı kutusunun bu kadar üstünden başlar.
    static let vurguUstPayi: CGFloat = 4
    /// Resmin alt kenarı sözcük kutusunun üst kenarına bu kadar biner.
    static let bindirme: CGFloat = 4
    /// Yan yana iki resim arasındaki en az boşluk.
    static let resimAraligi: CGFloat = 4

    let yazi: CGFloat
    /// Yazı kutusu yüksekliği (çıkıntı + iniş). Newsreader'da 1 em (hhea 1470 + 530 / 2000).
    let kutu: CGFloat
    /// Verilirse yazı × 3,2 yerine bu satır yüksekliği (Hikâye altyazısı: tuvaldeki 48).
    let satir: CGFloat?

    init(yazi: CGFloat, kutu: CGFloat? = nil, satir: CGFloat? = nil) {
        self.yazi = yazi
        self.kutu = kutu ?? yazi
        self.satir = satir
    }

    /// Sabit satır yüksekliği: verilmişse `satir`, değilse yazı × 3,2, tam noktaya yuvarlanmış.
    var satirYuksekligi: CGFloat { satir ?? (yazi * 3.2).rounded() }
    /// Yazı kutusunun satırın üstünden uzaklığı.
    var ustPay: CGFloat { ((satirYuksekligi - kutu) / 2).rounded() }
    var paragrafAraligi: CGFloat { (yazi * 0.35).rounded() }

    /// Resim boyutu: `taban` 23 pt yazıya göredir, yazıyla orantılı büyür ve küçülür.
    func resim(_ taban: Double = 44) -> CGFloat { (CGFloat(taban) * yazi / Self.tabanYazi).rounded() }

    /// Çakışmada resmin küçülebileceği en küçük boyut (23 pt yazıda 30).
    var resimEnKucuk: CGFloat { (30 * yazi / Self.tabanYazi).rounded() }

    /// Resmin alt kenarının yazı kutusunun üst kenarına göre yeri (aşağı artı). 0: çıkıntı çizgisi.
    var resimAltKenari: CGFloat { -Self.vurguUstPayi + Self.bindirme }

    /// Resmin üst kenarı ile üst satırın yazı kutusunun alt kenarı arasındaki boşluk.
    func ustSatiraPay(resim: CGFloat) -> CGFloat { satirYuksekligi - kutu - resim + resimAltKenari }
}
#endif
