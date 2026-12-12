#if os(macOS)
import AppKit
import ImageIO
import PlaatjeCore
import SwiftUI
import UniformTypeIdentifiers
import WebKit

// MARK: - Bitmap yardımcıları (iş parçacığından bağımsız)

/// `CGImage` değişmezdir ve iş parçacıkları arasında güvenle paylaşılır; bu kutu onu
/// eşzamanlılık sınırlarından geçirir.
struct Bitmap: @unchecked Sendable {
    let cg: CGImage
}

/// Ana aktöre bağlı olmayan çizim ve PNG işleri: yerel SVG çözme (CoreSVG), boşluk denetimi,
/// PNG kodlama/çözme, karşılaştırma.
enum SVGCizim {
    /// Sistem SVG'yi `NSImage` ile çözebiliyor mu (`public.svg-image`).
    static var yerelDestek: Bool { NSImage.imageTypes.contains(UTType.svg.identifier) }

    static func baglam(_ genislik: Int, _ yukseklik: Int) -> CGContext? {
        guard genislik > 0, yukseklik > 0, let renk = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGContext(data: nil, width: genislik, height: yukseklik, bitsPerComponent: 8, bytesPerRow: 0,
                         space: renk, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// Temiz SVG'yi `piksel × piksel` bitmap'e yerel olarak çizer; sistem reddederse nil.
    static func yerel(_ svg: String, piksel: Int) -> CGImage? {
        guard piksel > 0, let resim = NSImage(data: Data(svg.utf8)), resim.isValid else { return nil }
        // SVG'nin varsayılanı gibi (preserveAspectRatio xMidYMid meet): kare olmayan viewBox
        // (ör. 512×384 hikâye panelleri) gerilmez, kareye sığdırılıp ortalanır — WebKit'le aynı.
        let dogal = resim.size
        let (gen, yuk) = SVGOnbellek.sigdir(dogal.width, dogal.height, piksel: piksel)
        // Vektör temsil istenen boyutta çizilsin diye nokta boyutu hedef piksel boyutuna eşitlenir.
        resim.size = NSSize(width: gen, height: yuk)
        var alan = CGRect(x: 0, y: 0, width: gen, height: yuk)
        guard let cg = resim.cgImage(forProposedRect: &alan, context: nil, hints: nil) else { return nil }
        if gen == piksel, yuk == piksel {
            return cg.width == piksel && cg.height == piksel ? cg : olcekle(cg, piksel, piksel)
        }
        guard let baglam = baglam(piksel, piksel) else { return nil }
        baglam.interpolationQuality = .high
        baglam.draw(cg, in: CGRect(x: (piksel - gen) / 2, y: (piksel - yuk) / 2, width: gen, height: yuk))
        return baglam.makeImage()
    }

    /// Görüntüyü tam `genislik × yukseklik` piksele yüksek kaliteyle yeniden çizer.
    static func olcekle(_ kaynak: CGImage, _ genislik: Int, _ yukseklik: Int) -> CGImage? {
        guard let baglam = baglam(genislik, yukseklik) else { return nil }
        baglam.interpolationQuality = .high
        baglam.draw(kaynak, in: CGRect(x: 0, y: 0, width: genislik, height: yukseklik))
        return baglam.makeImage()
    }

    /// RGBA8 (öncül çarpılmış) pikseller, `piksel × piksel`.
    static func rgba(_ cg: CGImage, piksel: Int) -> [UInt8] {
        var veri = [UInt8](repeating: 0, count: piksel * piksel * 4)
        guard let renk = CGColorSpace(name: CGColorSpace.sRGB) else { return veri }
        veri.withUnsafeMutableBytes { tampon in
            guard let baglam = CGContext(data: tampon.baseAddress, width: piksel, height: piksel,
                                         bitsPerComponent: 8, bytesPerRow: piksel * 4, space: renk,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            baglam.interpolationQuality = .high
            baglam.draw(cg, in: CGRect(x: 0, y: 0, width: piksel, height: piksel))
        }
        return veri
    }

    /// Bütün pikseller tamamen saydam mı (boş çizim)?
    static func bosMu(_ cg: CGImage) -> Bool {
        let piksel = min(max(cg.width, 1), 64)
        let veri = rgba(cg, piksel: piksel)
        var i = 3
        while i < veri.count {
            if veri[i] != 0 { return false }
            i += 4
        }
        return true
    }

    /// İki görüntünün `piksel` boyutunda kanal başına ortalama mutlak farkı (0–255).
    static func ortalamaFark(_ a: CGImage, _ b: CGImage, piksel: Int) -> Double {
        let x = rgba(a, piksel: piksel), y = rgba(b, piksel: piksel)
        var toplam = 0
        for i in 0..<x.count { toplam += abs(Int(x[i]) - Int(y[i])) }
        return Double(toplam) / Double(max(x.count, 1))
    }

    static func png(_ cg: CGImage) -> Data? {
        let veri = NSMutableData()
        guard let hedef = CGImageDestinationCreateWithData(veri as CFMutableData, UTType.png.identifier as CFString,
                                                           1, nil) else { return nil }
        CGImageDestinationAddImage(hedef, cg, nil)
        guard CGImageDestinationFinalize(hedef) else { return nil }
        return veri as Data
    }

    static func pngOku(_ veri: Data) -> CGImage? {
        guard let kaynak = CGImageSourceCreateWithData(veri as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(kaynak, 0, nil)
    }

    /// PNG'yi atomik yazar (klasörü gerekirse kurar).
    static func kaydet(_ cg: CGImage, _ url: URL) {
        guard let veri = png(cg) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? veri.write(to: url, options: .atomic)
    }

    /// Görüntüleri `sutun` sütunlu bir ızgarada `zemin` üstüne dizer (ölçüm çıktıları için).
    static func izgara(_ resimler: [CGImage?], hucre: Int, sutun: Int, bosluk: Int = 8,
                       zemin: CGColor) -> CGImage? {
        let satir = max(1, (resimler.count + sutun - 1) / sutun)
        let g = sutun * hucre + (sutun + 1) * bosluk, y = satir * hucre + (satir + 1) * bosluk
        guard let baglam = baglam(g, y) else { return nil }
        baglam.setFillColor(zemin)
        baglam.fill(CGRect(x: 0, y: 0, width: g, height: y))
        baglam.interpolationQuality = .high
        for (i, resim) in resimler.enumerated() {
            guard let resim else { continue }
            let s = i % sutun, r = i / sutun
            let x = bosluk + s * (hucre + bosluk)
            let ust = bosluk + r * (hucre + bosluk)
            baglam.draw(resim, in: CGRect(x: x, y: y - ust - hucre, width: hucre, height: hucre))
        }
        return baglam.makeImage()
    }
}

// MARK: - Ölçüm

/// Aşama süreleri (yalnız ekran görüntüsü / ölçüm modunda günlüğe yazılır).
struct CizimOlcumu: Sendable {
    enum Asama: String, CaseIterable, Sendable { case kuyruk, disk, svg, yerel, webKit, kodla }
    private var toplam: [Asama: Duration] = [:]
    private var sayi: [Asama: Int] = [:]
    private(set) var resim = 0
    private(set) var ilk: ContinuousClock.Instant? = nil
    private(set) var son: ContinuousClock.Instant? = nil

    mutating func ekle(_ a: Asama, _ sure: Duration) {
        toplam[a, default: .zero] += sure
        sayi[a, default: 0] += 1
    }

    mutating func basladi(_ an: ContinuousClock.Instant) { if ilk == nil { ilk = an } }

    mutating func bitti(_ adet: Int, _ an: ContinuousClock.Instant) {
        resim += adet
        son = an
    }

    static func ms(_ d: Duration) -> String {
        let c = d.components
        let deger = Double(c.seconds) * 1000 + Double(c.attoseconds) / 1e15
        return String(format: "%.1f", deger)
    }

    var ozet: String {
        var parcalar = ["resim \(resim)"]
        if let ilk, let son { parcalar.append("duvar \(Self.ms(son - ilk)) ms") }
        for a in Asama.allCases {
            guard let n = sayi[a], n > 0, let t = toplam[a] else { continue }
            parcalar.append("\(a.rawValue) ort \(Self.ms(t / n)) ms ×\(n)")
        }
        return parcalar.joined(separator: " · ")
    }
}

// MARK: - Rasterleştirici

/// Temizlenmiş SVG'yi ekran ölçeğinde bitmap'e çevirir.
///
/// Sıra: bellek önbelleği → disk PNG → yerel çözme (CoreSVG, ana aktör dışında, paralel) →
/// yerel reddederse ya da boş çıkarsa tek gezinmede bir tabaka hâlinde WebKit.
/// İstekler iptal edilebilir (son çağıran vazgeçince sıradan çıkar) ve en son istenen önce çizilir.
///
/// Güvenlik: işlenen her SVG `Depo.svgOku`'dan gelir ve burada `svgTemizle` ile bir kez daha
/// beyaz listeden geçer. WebKit'te JavaScript kapalı, `baseURL` nil, CSP yalnız `data:` resme ve
/// satır içi stile izin verir; her resim ayrı bir `<img>` belgesidir (kimlikler çakışmaz).
@MainActor
final class SVGRasterlestirici {
    static let ortak = SVGRasterlestirici()

    /// Planın boyutları (pt): sözcük üstü, kapak, baloncuk, kart; 72 kapağın ortadaki resmi (tuval); 340 Hikâye
    /// karesinin kare bitmap'i (4:3 çerçeveye doldurularak kırpılır).
    static let boyutlar: [CGFloat] = [20, 30, 44, 64, 72, 150, 280, 340]
    /// Bir turda alınan en çok iş (bir WebKit tabakası da en çok bu kadar hücre).
    static let turBoyu = 16
    /// Tek bir yerel SVG çözümünün en uzun süresi (ms).
    nonisolated static let yerelSinirMs = 2000

    enum Yontem: String, Sendable { case yerel, webKit }
    /// Sistem SVG çözebiliyorsa yerel; dosya reddedilir ya da boş çıkarsa WebKit tabakasına düşer.
    var yontem: Yontem = SVGCizim.yerelDestek ? .yerel : .webKit

    private struct Istek: Sendable {
        let goreliYol: String
        let nokta: CGFloat
        let piksel: Int
        let ad: String
        let istendi: ContinuousClock.Instant
        var deneme = 0
    }

    private enum Hazirlik: Sendable {
        case hazir(Bitmap)
        case webKit(String)
        case yok
        /// Yerel çözüm süre sınırını aştı: bir kez yeniden denenir, yine aşarsa bu oturumda bir daha denenmez.
        case zamanAsimi
    }

    private var depo: Depo?
    private var klasor: URL = SVGOnbellek.temelKlasor()
    private let bellek: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.totalCostLimit = 64 * 1024 * 1024
        return c
    }()
    private var sira = CizimSirasi<String>()
    private var istekler: [String: Istek] = [:]
    private var bekleyenler: [String: [UUID: CheckedContinuation<Void, Never>]] = [:]
    private var isci: Task<Void, Never>? = nil
    /// Yerel çözümü iki kez süre sınırını aşan dosyalar (oturum boyu): her istek yeni bir takılı
    /// iş başlatmasın diye doğrudan nil.
    private var takilanlar = Set<String>()
    /// Dosya başına yerel çözüm zaman aşımı sayısı (oturum boyu); 2'de `takilanlar`a girer.
    private var zamanAsimlari: [String: Int] = [:]
    private var cizici: WebCizici? = nil
    private(set) var olcum = CizimOlcumu()

    private init() {}

    /// Açılışta bir kez: hangi depodan okunacağı ve PNG'lerin nereye yazılacağı.
    func baglan(depo: Depo, veriKoku: URL) {
        self.depo = depo
        klasor = SVGOnbellek.klasor(temel: SVGOnbellek.temelKlasor(), veriKoku: veriKoku,
                                    varsayilanKok: Baslatma.varsayilanVeriKoku())
    }

    static var ekranOlcegi: CGFloat { NSScreen.main?.backingScaleFactor ?? 2 }

    /// Bekleyen ya da süren iş yok.
    var bosta: Bool { sira.bos && isci == nil && bekleyenler.isEmpty }

    /// Sıra boşalana kadar (en çok `enFazla`) bekler; boşaldıysa true.
    func bostaBekle(enFazla: Duration) async -> Bool {
        let son = ContinuousClock.now + enFazla
        while ContinuousClock.now < son {
            if bosta { return true }
            try? await Task.sleep(for: .milliseconds(40))
        }
        return bosta
    }

    /// Yalnız bellek önbelleği; görünümün ilk karesinde beklemeden (animasyonsuz) göstermek için.
    func bellekte(goreliYol: String, nokta: CGFloat) -> NSImage? {
        let ad = SVGOnbellek.dosyaAdi(goreliYol: goreliYol, nokta: nokta, olcek: Self.ekranOlcegi)
        return bellek.object(forKey: ad as NSString)
    }

    /// Resmi döndürür; çağıran görev iptal edilirse beklemeden nil döner ve (başka isteyen yoksa)
    /// iş sıradan çıkar.
    func resim(goreliYol: String, nokta: CGFloat) async -> NSImage? {
        guard nokta > 0, nokta <= 1024, !Task.isCancelled, !takilanlar.contains(goreliYol) else { return nil }
        let olcek = Self.ekranOlcegi
        let ad = SVGOnbellek.dosyaAdi(goreliYol: goreliYol, nokta: nokta, olcek: olcek)
        if let hazir = bellek.object(forKey: ad as NSString) { return hazir }
        let kimlik = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { (devam: CheckedContinuation<Void, Never>) in
                bekleyenler[ad, default: [:]][kimlik] = devam
                if istekler[ad] == nil {
                    istekler[ad] = Istek(goreliYol: goreliYol, nokta: nokta,
                                         piksel: Int((nokta * olcek).rounded()), ad: ad,
                                         istendi: ContinuousClock.now)
                }
                _ = sira.iste(ad)
                olcum.basladi(ContinuousClock.now)
                calistir()
            }
        } onCancel: {
            Task { @MainActor in SVGRasterlestirici.ortak.vazgec(ad, kimlik) }
        }
        if Task.isCancelled { return nil }
        return bellek.object(forKey: ad as NSString)
    }

    private func vazgec(_ ad: String, _ kimlik: UUID) {
        guard let devam = bekleyenler[ad]?.removeValue(forKey: kimlik) else { return }
        if bekleyenler[ad]?.isEmpty == true { bekleyenler[ad] = nil }
        if sira.vazgec(ad) { istekler[ad] = nil }
        devam.resume()
    }

    private func bitir(_ ad: String) {
        let devamlar = bekleyenler.removeValue(forKey: ad) ?? [:]
        sira.bitti(ad)
        istekler[ad] = nil
        for devam in devamlar.values { devam.resume() }
    }

    private func calistir() {
        guard isci == nil else { return }
        isci = Task { await self.dongu() }
    }

    private func dongu() async {
        while true {
            // Aynı turda gelen istekler birikir (bir sayfanın bütün resimleri tek turda).
            await Task.yield()
            let adlar = sira.al(enFazla: Self.turBoyu)
            if adlar.isEmpty { break }
            // Değişmez: sıradan alınan her adın isteği vardır. Bozulursa ad `suruyor`da asılı
            // kalmasın, bekleyen de takılmasın: `bitir` sıradan düşer ve bekleyenleri sürdürür.
            var isler: [Istek] = []
            for ad in adlar {
                if let istek = istekler[ad] { isler.append(istek) } else { bitir(ad) }
            }
            await isle(isler)
        }
        isci = nil
    }

    private func isle(_ isler: [Istek]) async {
        let simdi = ContinuousClock.now
        for i in isler { olcum.ekle(.kuyruk, simdi - i.istendi) }

        // 1. Disk, SVG okuma ve yerel çizim: ana aktör dışında, paralel.
        let depo = self.depo, klasor = self.klasor, yontem = self.yontem
        var hazirliklar: [String: Hazirlik] = [:]
        await withTaskGroup(of: (String, Hazirlik, [(CizimOlcumu.Asama, Duration)]).self) { grup in
            for i in isler {
                grup.addTask {
                    let (h, s) = await Self.hazirla(i, depo: depo, klasor: klasor, yontem: yontem)
                    return (i.ad, h, s)
                }
            }
            for await (ad, h, sureler) in grup {
                hazirliklar[ad] = h
                for (a, d) in sureler { olcum.ekle(a, d) }
            }
        }

        // 2. Yerelin çizemediklerini aynı boyuttakiler bir tabakada olmak üzere WebKit çizer.
        var sonuc: [String: CGImage] = [:]
        var webKitIsleri: [(Istek, String)] = []
        for i in isler {
            switch hazirliklar[i.ad] {
            case .hazir(let b): sonuc[i.ad] = b.cg
            case .webKit(let svg): webKitIsleri.append((i, svg))
            case .zamanAsimi, .yok, nil: break
            }
        }
        let gruplar = Dictionary(grouping: webKitIsleri) { $0.0.piksel }
        for (piksel, grup) in gruplar {
            let baslangic = ContinuousClock.now
            let cizimler = await webCizici().ciz(svgler: grup.map(\.1), nokta: grup[0].0.nokta, piksel: piksel)
            olcum.ekle(.webKit, ContinuousClock.now - baslangic)
            for ((i, _), b) in zip(grup, cizimler) {
                guard let b, !SVGCizim.bosMu(b.cg) else { continue }
                sonuc[i.ad] = b.cg
                let url = klasor.appendingPathComponent(i.ad)
                Task.detached(priority: .utility) { SVGCizim.kaydet(b.cg, url) }
            }
        }

        // 3. Bellek önbelleği ve bekleyenler. WebKit'ten boş ya da hiç gelmeyen ve yerel çözümü
        // süre sınırını aşan bir kez daha denenir; ikinci zaman aşımında dosya oturum boyu bırakılır.
        var biten = 0
        for i in isler {
            if let cg = sonuc[i.ad] {
                let resim = NSImage(cgImage: cg, size: NSSize(width: i.nokta, height: i.nokta))
                bellek.setObject(resim, forKey: i.ad as NSString, cost: cg.width * cg.height * 4)
                bitir(i.ad)
                biten += 1
            } else if case .zamanAsimi = hazirliklar[i.ad] {
                // Süre işin kendisiyle başlar (bkz. `sureSinirli`); yine de anlık bir yük yüzünden
                // olabilir: dosya ancak ikinci zaman aşımında oturum boyu bırakılır.
                let sayi = (zamanAsimlari[i.goreliYol] ?? 0) + 1
                zamanAsimlari[i.goreliYol] = sayi
                if sayi >= 2 {
                    takilanlar.insert(i.goreliYol)
                    bitir(i.ad)
                } else if bekleyenler[i.ad] != nil {
                    istekler[i.ad]?.deneme = 1
                    sira.yenidenSirala(i.ad)
                } else {
                    bitir(i.ad)
                }
            } else if case .webKit = hazirliklar[i.ad], i.deneme == 0, bekleyenler[i.ad] != nil {
                istekler[i.ad]?.deneme = 1
                sira.yenidenSirala(i.ad)
            } else {
                bitir(i.ad)
            }
        }
        olcum.bitti(biten, ContinuousClock.now)
    }

    /// Ana aktör dışında: disk PNG'si, yoksa temiz SVG ve (yöntem yerelse) yerel çizim + PNG yazımı.
    nonisolated private static func hazirla(_ i: Istek, depo: Depo?, klasor: URL, yontem: Yontem) async
        -> (Hazirlik, [(CizimOlcumu.Asama, Duration)]) {
        let saat = ContinuousClock()
        var sureler: [(CizimOlcumu.Asama, Duration)] = []
        let url = klasor.appendingPathComponent(i.ad)

        var t = saat.now
        if let veri = try? Data(contentsOf: url), let cg = SVGCizim.pngOku(veri),
           cg.width == i.piksel, !SVGCizim.bosMu(cg) {
            sureler.append((.disk, saat.now - t))
            return (.hazir(Bitmap(cg: cg)), sureler)
        }
        sureler.append((.disk, saat.now - t))

        t = saat.now
        guard let depo, let ham = await depo.svgOku(i.goreliYol),
              let svg = try? svgTemizle(ham) else { return (.yok, sureler) }
        sureler.append((.svg, saat.now - t))

        if yontem == .yerel {
            t = saat.now
            // CoreSVG'nin süre sınırı yok: 2 sn'de bitmeyen çözüm beklenmez (GCD'de kendi
            // başına biter, sonucu atılır), turun kalanı sürer. Resim yok sayılır: önbelleğe
            // yazılmaz, WebKit'e de düşmez (aynı girdi orada da ağır olur).
            let piksel = i.piksel
            let sonuc = await sureSinirli(milisaniye: Self.yerelSinirMs) {
                SVGCizim.yerel(svg, piksel: piksel).map { Bitmap(cg: $0) }
            }
            sureler.append((.yerel, saat.now - t))
            guard let sonuc else { return (.zamanAsimi, sureler) }
            if let cg = sonuc?.cg, !SVGCizim.bosMu(cg) {
                t = saat.now
                SVGCizim.kaydet(cg, url)
                sureler.append((.kodla, saat.now - t))
                return (.hazir(Bitmap(cg: cg)), sureler)
            }
        }
        return (.webKit(svg), sureler)
    }

    private func webCizici() -> WebCizici {
        if let cizici, !cizici.bozuk { return cizici }
        cizici?.kapat()
        let yeni = WebCizici()
        cizici = yeni
        return yeni
    }
}

// MARK: - Gizli web görünümü

/// Ekran dışındaki kenarsız bir pencerede duran tek `WKWebView`. Bir çağrıda birçok SVG'yi bir
/// tabakada (`<img>` hücreleri) tek gezinme ve tek anlık görüntüyle çizer, sonra hücreleri keser.
/// Pencere yalnız çizim sırasında (ekran dışında) sıraya alınır; böylece "son pencere kapandı"
/// davranışını bozmaz. Zaman aşımı görünümü bozuk sayar (sonraki çağrıda yenisi kurulur).
@MainActor
final class WebCizici: NSObject, WKNavigationDelegate {
    private let pencere: NSWindow
    private let web: WKWebView
    private var yukleme: TekSefer<Bool>? = nil
    /// Beklenen gezinme; zaman aşımına uğramış eski bir yüklemenin geç gelen bildirimi yok sayılır.
    private var beklenen: WKNavigation? = nil
    private(set) var bozuk = false

    private static let bekleme: Duration = .seconds(5)

    override init() {
        let ayar = WKWebViewConfiguration()
        ayar.defaultWebpagePreferences.allowsContentJavaScript = false
        ayar.websiteDataStore = .nonPersistent()
        ayar.suppressesIncrementalRendering = true
        let cerceve = NSRect(x: 0, y: 0, width: 64, height: 64)
        web = WKWebView(frame: cerceve, configuration: ayar)
        pencere = NSWindow(contentRect: NSRect(x: -32_000, y: -32_000, width: 64, height: 64),
                           styleMask: [.borderless], backing: .buffered, defer: false)
        super.init()
        pencere.isReleasedWhenClosed = false
        pencere.isOpaque = false
        pencere.backgroundColor = .clear
        pencere.hasShadow = false
        pencere.ignoresMouseEvents = true
        pencere.isExcludedFromWindowsMenu = true
        pencere.collectionBehavior = [.transient, .ignoresCycle, .fullScreenNone]
        pencere.animationBehavior = .none
        pencere.contentView = web
        web.navigationDelegate = self
        web.underPageBackgroundColor = .clear
        // macOS'ta saydam zemin için açık bir API yok; WebKit'in `_setDrawsBackground:`
        // erişimcisi varsa KVC ile kapatılır (yoksa beyaz zemin kalır, çökmez).
        if web.responds(to: NSSelectorFromString("_setDrawsBackground:")) {
            web.setValue(false, forKey: "drawsBackground")
        }
    }

    func kapat() {
        web.navigationDelegate = nil
        web.stopLoading()
        pencere.orderOut(nil)
        pencere.close()
    }

    /// SVG'leri `nokta × nokta` CSS piksellik hücrelere dizip her biri tam `piksel × piksel`
    /// olan bitmap'leri döndürür (sıra korunur; çizilemeyen nil).
    func ciz(svgler: [String], nokta: CGFloat, piksel: Int) async -> [Bitmap?] {
        let n = svgler.count
        guard n > 0, !bozuk, piksel > 0 else { return Array(repeating: nil, count: n) }
        let sutun = Int(Double(n).squareRoot().rounded(.up))
        let satir = (n + sutun - 1) / sutun
        let boyut = NSSize(width: CGFloat(sutun) * nokta, height: CGFloat(satir) * nokta)
        pencere.setContentSize(boyut)
        web.frame = NSRect(origin: .zero, size: boyut)
        pencere.setFrameOrigin(NSPoint(x: -32_000, y: -32_000))
        pencere.orderFrontRegardless()
        defer { pencere.orderOut(nil) }

        let html = Self.tabaka(svgler: svgler, nokta: nokta, sutun: sutun, boyut: boyut)
        let yuklendi = await bekle(varsayilan: false) { bitir in
            self.yukleme = TekSefer(bitir)
            self.beklenen = self.web.loadHTMLString(html, baseURL: nil)
            if self.beklenen == nil { self.yuklemeBitti(nil, false) }
        }
        yukleme = nil
        beklenen = nil
        guard yuklendi, !bozuk else {
            // Zaman aşımı ya da yükleme hatası: bu görünüme bir daha güvenilmez.
            bozuk = true
            return Array(repeating: nil, count: n)
        }

        let ayar = WKSnapshotConfiguration()
        ayar.rect = NSRect(origin: .zero, size: boyut)
        // Genişlik hedef piksel cinsinden verilir: web görünümünün kendi ölçeği (ekran dışı
        // pencerede belirsiz) ne olursa olsun en az hedef kadar ayrıntı gelir; sonra tam
        // boyuta indirilip hücrelere kesilir.
        ayar.snapshotWidth = NSNumber(value: Double(sutun * piksel))
        // Ekran dışı pencerede "sonraki ekran güncellemesi" hiç gelmeyebilir; yükleme bittiği
        // için doğrudan çizdirilir.
        ayar.afterScreenUpdates = false
        let sonuc: [Bitmap?]? = await bekle(varsayilan: nil) { bitir in
            self.web.takeSnapshot(with: ayar) { goruntu, _ in
                guard let kaynak = goruntu?.cgImage(forProposedRect: nil, context: nil, hints: nil),
                      let tam = SVGCizim.olcekle(kaynak, sutun * piksel, satir * piksel) else {
                    bitir(nil)
                    return
                }
                bitir((0..<n).map { i in
                    let hucre = CGRect(x: (i % sutun) * piksel, y: (i / sutun) * piksel, width: piksel, height: piksel)
                    return tam.cropping(to: hucre).map { Bitmap(cg: $0) }
                })
            }
        }
        guard let sonuc else {
            bozuk = true
            return Array(repeating: nil, count: n)
        }
        return sonuc
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        yuklemeBitti(navigation, true)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        yuklemeBitti(navigation, false)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: any Error) {
        yuklemeBitti(navigation, false)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        bozuk = true
        yuklemeBitti(nil, false)
    }

    /// `gezinme` nil ise (süreç düştü, yükleme başlamadı) hangi yükleme bekleniyorsa o biter.
    private func yuklemeBitti(_ gezinme: WKNavigation?, _ tamam: Bool) {
        if let gezinme, let beklenen, gezinme !== beklenen { return }
        yukleme?.bitir(tamam)
        yukleme = nil
    }

    // MARK: Yardımcılar

    /// Tamamlanma ya da zaman aşımı, hangisi önce gelirse (bir kez).
    private func bekle<T: Sendable>(varsayilan: T,
                                    _ baslat: (@escaping @MainActor @Sendable (T) -> Void) -> Void) async -> T {
        await withCheckedContinuation { (devam: CheckedContinuation<T, Never>) in
            let tek = TekSefer(devam)
            baslat { tek.bitir($0) }
            Task { @MainActor in
                try? await Task.sleep(for: Self.bekleme)
                tek.bitir(varsayilan)
            }
        }
    }

    /// Her SVG ayrı bir `<img>` belgesi (base64 `data:` adresi): kimlik ve `url(#…)` başvuruları
    /// birbirine karışmaz, betik çalışmaz.
    private static func tabaka(svgler: [String], nokta: CGFloat, sutun: Int, boyut: NSSize) -> String {
        let n = SVGOnbellek.sayi(nokta)
        var hucreler = ""
        for (i, svg) in svgler.enumerated() {
            let x = SVGOnbellek.sayi(CGFloat(i % sutun) * nokta)
            let y = SVGOnbellek.sayi(CGFloat(i / sutun) * nokta)
            let b64 = Data(svg.utf8).base64EncodedString()
            hucreler += "<img alt=\"\" style=\"left:\(x)px;top:\(y)px\" src=\"data:image/svg+xml;base64,\(b64)\">"
        }
        let g = SVGOnbellek.sayi(boyut.width), y = SVGOnbellek.sayi(boyut.height)
        return """
        <!doctype html><html><head><meta charset="utf-8">\
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'">\
        <style>html,body{margin:0;padding:0;width:\(g)px;height:\(y)px;overflow:hidden;background:transparent}\
        img{position:absolute;display:block;width:\(n)px;height:\(n)px}</style></head><body>\(hucreler)</body></html>
        """
    }
}

/// Bir sürekliliği tam bir kez sürdürür (tamamlanma ile zaman aşımı yarışında).
@MainActor
private final class TekSefer<T: Sendable> {
    private var devam: CheckedContinuation<T, Never>?
    private var bitirici: (@MainActor @Sendable (T) -> Void)?

    init(_ devam: CheckedContinuation<T, Never>) { self.devam = devam }
    init(_ bitirici: @escaping @MainActor @Sendable (T) -> Void) { self.bitirici = bitirici }

    func bitir(_ deger: T) {
        if let devam {
            self.devam = nil
            devam.resume(returning: deger)
        } else if let bitirici {
            self.bitirici = nil
            bitirici(deger)
        }
    }
}

// MARK: - Görünüm

extension EnvironmentValues {
    /// Okuyucudaki resimler: koyu görünümde kâğıt halka yerine ince mürekkep çizgisi ve hafif
    /// karartma; beyaz zeminli çizimler koyu sayfada etiket gibi parlamaz.
    @Entry var okumaResmi: Bool = false
}

/// Bir kelime resmi. Yüklenirken resim kâğıdı renginde daire; dosya yoksa sessizce boş daire.
/// `daire` açıkken resim–sözcük kuralı: daireye kırpılır, 1 pt kâğıt halka ve çok hafif gölge
/// (`y: 1, radius: 2, %12`). Halka ve dolgu resmin kendi kâğıdıdır (açık krem); okuyucuda koyu
/// görünümde (`okumaResmi`) halka %12 mürekkep çizgisidir ve resim hafifçe kısılır. Resim ilk belirirken 0,25 sn yayla 0,6 → 1 büyür ve solarak gelir; "Hareketi azalt"
/// açıkken yalnız solar. Bellekte hazır olan resim animasyonsuz görünür. Görünüm kaybolursa
/// (görev iptal) istek sıradan çıkar.
struct SVGResmi: View {
    let goreliYol: String?
    let boyut: CGFloat
    let daire: Bool
    /// İç 1 pt kâğıt halkası ve gölge (okuyucudaki resim–kelime kuralı). Kapaklar kapatır:
    /// orada çerçeveyi dıştaki tek 3 pt mat verir.
    let cerceve: Bool
    /// Resim gelene kadar kâğıt rengi yer tutucu. Okuyucu kapatır: resim (halkası ve gölgesiyle)
    /// hazır olunca bir bütün olarak sözcüğün üstünden yay ile büyüyerek belirir; dosya yoksa
    /// sözcüğün üstünde boş bir daire durmaz.
    let yerTutucu: Bool
    /// Yükleme bitince (resim var mı): kart, parça simgesi gelene dek kendi yer tutucusunu gösterir.
    let bitti: ((Bool) -> Void)?
    /// Resim büyümeden yalnız solarak belirir (kartın 280 pt resmi).
    let solarak: Bool

    @State private var resim: NSImage?
    @State private var yuklenen: String?
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @Environment(\.colorScheme) private var renkDuzeni
    @Environment(\.okumaResmi) private var okumaResmi

    /// Okuyucuda koyu görünüm: resim hafifçe kısılır, halka sayfaya gömülür.
    private var yumusat: Bool { okumaResmi && renkDuzeni == .dark }

    init(_ goreliYol: String?, boyut: CGFloat, daire: Bool = true, cerceve: Bool = true, yerTutucu: Bool = true,
         solarak: Bool = false, bitti: ((Bool) -> Void)? = nil) {
        self.goreliYol = goreliYol
        self.bitti = bitti
        self.solarak = solarak
        self.boyut = boyut
        self.daire = daire
        self.cerceve = cerceve
        self.yerTutucu = yerTutucu
        let hazir = goreliYol.flatMap { SVGRasterlestirici.ortak.bellekte(goreliYol: $0, nokta: boyut) }
        _resim = State(initialValue: hazir)
        _yuklenen = State(initialValue: hazir == nil ? nil : Self.anahtar(goreliYol, boyut))
    }

    private static func anahtar(_ yol: String?, _ boyut: CGFloat) -> String {
        "\(yol ?? "-")|\(SVGOnbellek.sayi(boyut))"
    }

    private var belirme: AnyTransition {
        hareketiAzalt || solarak ? .opacity : .scale(scale: 0.6, anchor: yerTutucu ? .center : .bottom).combined(with: .opacity)
    }

    var body: some View {
        ZStack {
            if yerTutucu {
                cerceveli(icAnimasyon: true)
            } else if resim != nil {
                cerceveli(icAnimasyon: false)
                    .transition(belirme)
            }
        }
        .frame(width: boyut, height: boyut)
        .task(id: Self.anahtar(goreliYol, boyut)) { await yukle() }
        .accessibilityHidden(true)
    }

    private func cerceveli(icAnimasyon: Bool) -> some View {
        let sekil = daire ? AnyShape(Circle())
            : AnyShape(RoundedRectangle(cornerRadius: Tema.Kose.cip, style: .continuous))
        return ZStack {
            sekil.fill(Tema.Renk.resimKagidi)
            if let resim {
                Image(nsImage: resim)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: boyut, height: boyut)
                    .id(yuklenen)
                    .transition(icAnimasyon ? belirme : .identity)
            }
        }
        .frame(width: boyut, height: boyut)
        .clipShape(sekil)
        .brightness(yumusat ? -0.06 : 0)
        .saturation(yumusat ? 0.9 : 1)
        .overlay {
            if daire && cerceve {
                Circle().strokeBorder(yumusat ? Tema.Renk.murekkep.opacity(0.12) : Tema.Renk.resimKagidi, lineWidth: 1)
            }
        }
        .shadow(color: Color.black.opacity(daire && cerceve ? 0.12 : 0), radius: 2, y: 1)
    }

    private func yukle() async {
        let anahtar = Self.anahtar(goreliYol, boyut)
        guard yuklenen != anahtar else { bitti?(resim != nil); return }
        guard let goreliYol else {
            resim = nil
            yuklenen = anahtar
            bitti?(false)
            return
        }
        let yeni = await SVGRasterlestirici.ortak.resim(goreliYol: goreliYol, nokta: boyut)
        guard !Task.isCancelled else { return }
        withAnimation(hareketiAzalt ? .easeOut(duration: 0.2) : .spring(response: 0.25, dampingFraction: 0.72)) {
            resim = yeni
            yuklenen = anahtar
        }
        bitti?(yeni != nil)
    }
}
#endif
