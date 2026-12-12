#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI

// MARK: - Ortak gece parçaları (Köy ve Akşam yürüyüşü, R2-17)

/// Gece renkleri: Genel kısıtlar'daki gece paleti ve tuvaldeki (`Koy.dc.html`) sahne renkleri.
/// Görünümden bağımsızdır: köy ve yürüyüş her zaman gecedir.
@MainActor
enum GeceRenkleri {
    // Gök (Genel kısıtlar)
    static let gok0 = renk(0x121A31)
    static let gok30 = renk(0x24335C)
    static let gok44 = renk(0x5B5A7A)
    static let gok50 = renk(0xC28870)
    static let gok52 = renk(0xE6AE80)
    /// Ufkun altındaki toprak (tuvaldeki zemin degradesinin %52,2 → %100'ü).
    static let toprakUst = renk(0x4A3E36)
    static let toprakAlt = renk(0x3A322C)

    // Kanal
    static let rihtimUst = renk(0x4E423A)
    static let rihtimAlt = renk(0x3A302A)
    static let suUst = renk(0x3A5A86)
    static let suOrta = renk(0x28466F)
    static let suAlt = renk(0x172C4A)
    static let rihtimKenari = renk(0x8A6E58)
    static let siluet = renk(0x232C4A)

    // Işık
    static let yanik = renk(0xFFD37A)
    static let lambaIsigi = renk(0xFFE7AE)
    static let sonuk = renk(0x24222A)
    static let krem = renk(0xFFF4D6)
    static let taramaYesili = renk(0x4F9D69)
    /// Ay: iç ve dış ton, ışıltısı (`rgba(255,236,190,0.28)`).
    static let ayIc = renk(0xFFFBEA)
    static let ayDis = renk(0xF6E7B8)
    static let ayIsiltisi = renk(0xFFECBE, 0.28)

    /// Cephe paleti (tuvaldeki dokuz renk); `KoyOgesi.renk` buna sıradır.
    static let cepheler: [Color] = ([0x9C4A33, 0xE4D5BA, 0x3E5A55, 0x5B3A33, 0xB8743E, 0x2F3E57, 0x7A2F2A, 0xC9A27A,
                                     0x8C5A3C] as [UInt32]).map { renk($0) }

    // Köprü ve fenerler
    static let kopru = renk(0x6E4A3A)
    static let kopruUstu = renk(0xA47A5E)
    static let korkuluk = renk(0x2A2320)
    static let fenerDiregi = renk(0x1E1A18)
    /// Fener ve köprü feneri ışıltısı (`rgba(255,211,122,…)`).
    static func amberIsilti(_ alfa: Double) -> Color { renk(0xFFD37A, alfa) }

    // Evler, tekneler, tezgâhlar
    static let kapi = renk(0x221C1A)
    static let resimZemini = renk(0xF4EFE6)
    static let sonukHalka = renk(0x2E2A2A)
    static let tekneHalkasi = renk(0xE9DCC4)
    static let tekneGovdesi = renk(0xD9C7A6)
    static let tekneGolgesi = renk(0x9C8466)
    static let suCizgisi = renk(0xFFF4D6, 0.25)
    static let tente = renk(0xB8743E)
    static let tezgahTahtasi = renk(0x8C5A3C)
    static let tezgahOnu = renk(0x5B3A33)
    static let direk = renk(0x3A2A22)

    // Etiketler
    static let etiketYanikZemin = renk(0xFFF8E8, 0.9)
    static let etiketYanikYazi = renk(0x23302A)
    static let etiketSonukZemin = renk(0x0E121E, 0.7)
    static let etiketSonukYazi = renk(0xCFC8BA)

    // Cam ve yazı
    /// Gece camı tonu (`rgba(18,24,42,0.45)`): üst çipler.
    static let camTonu = renk(0x12182A, 0.45)
    static let cipDe = renk(0x8FB8EC)
    static let cipHet = renk(0xF0A877)
    static let murekkep = renk(0x23302A)
    static let yazi = renk(0xF3EEE4)
    static let soluk = renk(0xE8E2D6)

    /// Köy karanlığının örtüsü (`#0A0F1E`, saydamlığı `koyKaranligi`).
    static let ortu = renk(0x0A0F1E)

    /// Köyün gök degradesi (tuval): gök durakları ve ufkun altındaki toprak.
    static let koyGokDuraklari: [Gradient.Stop] = [
        .init(color: gok0, location: 0), .init(color: gok30, location: 0.30), .init(color: gok44, location: 0.44),
        .init(color: gok50, location: 0.50), .init(color: gok52, location: 0.52),
        .init(color: toprakUst, location: 0.522), .init(color: toprakAlt, location: 1),
    ]

    static func renk(_ h: UInt32, _ alfa: CGFloat = 1) -> Color { Color(nsColor: NSColor(onaltilik: h, alfa: alfa)) }
}

/// Degrade gök, ay ve yıldızlar (tam pencere). Durakları dışarıdan alır: köy ufku %52'de toprağa
/// geçer, yürüyüş kendi duraklarını verir.
struct YildizliGok: View {
    let duraklar: [Gradient.Stop]
    var ay = true
    var yildizlar = true

    /// Tuvaldeki on bir yıldız (1440×900 pencerede: sol 380, üst 46 ve gölge kaydırmaları), oran olarak.
    static let yildizYerleri: [CGPoint] = ([
        (380, 46), (520, 98), (680, 60), (800, 142), (940, 76), (1070, 166), (1140, 54), (1280, 116),
        (440, 196), (610, 236), (1360, 206),
    ] as [(CGFloat, CGFloat)]).map { CGPoint(x: $0.0 / 1440, y: $0.1 / 900) }
    /// Ay: 58 pt, pencerenin sağından 150, üstünden 74 pt.
    static let ayCapi: CGFloat = 58
    static let aySagi: CGFloat = 150
    static let ayUstu: CGFloat = 74

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(stops: duraklar, startPoint: .top, endPoint: .bottom)
            if yildizlar {
                Canvas { ctx, boyut in
                    for p in Self.yildizYerleri {
                        let r = CGRect(x: p.x * boyut.width, y: p.y * boyut.height, width: 2, height: 2)
                        ctx.fill(Path(ellipseIn: r), with: .color(GeceRenkleri.krem))
                    }
                }
            }
            if ay {
                GeometryReader { g in
                    Ay().position(x: g.size.width - Self.aySagi - Self.ayCapi / 2, y: Self.ayUstu + Self.ayCapi / 2)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Krem ay ve geniş, yumuşak ışıltısı (`box-shadow: 0 0 70px 24px`).
private struct Ay: View {
    var body: some View {
        let c = YildizliGok.ayCapi
        ZStack {
            Circle()
                .fill(GeceRenkleri.ayIsiltisi)
                .frame(width: c + 48, height: c + 48)
                .blur(radius: 35)
            Circle()
                .fill(RadialGradient(colors: [GeceRenkleri.ayIc, GeceRenkleri.ayDis],
                                     center: UnitPoint(x: 0.38, y: 0.38), startRadius: 0, endRadius: c * 0.62))
                .frame(width: c, height: c)
        }
    }
}

// MARK: - Köy sahnesi (hareketsiz katman)

/// Köyün tam pencere zemini: gök, ay, yıldızlar, uzak şehir (siluet ve yanan pencereler), rıhtımlar,
/// su, rıhtım kenarları, sudaki yansımalar, ufuktaki köprü ve iki köprü feneri. Evler ve tekneler
/// bunun önünde `KoyGorunumu`'nde çizilir. Tek bir `Canvas`: girdileri değişmedikçe yeniden çizilmez
/// (yürürken değişmez).
///
/// Ölçüler tuvalden: pencere 1440×900, kanal kenar çubuğunun sağındaki alanda 1000×900'lük bir
/// `viewBox` ile (`preserveAspectRatio="none"`) gerilir. Köy karanlığının örtüsünü yalnız kenar
/// çubuğunun arkasındaki şeride çizer; içerik alanının örtüsü evlerin üstünde `KoyGorunumu`'ndedir.
struct KoySahnesi: View {
    /// İçerik alanının pencere solundan uzaklığı (kenar çubuğu ve payları).
    let icerikSolu: CGFloat
    /// Uzak şehrin yanan pencere sayısı (`Sehir.yananSayi`).
    let yananPencere: Int
    /// Köy karanlığı (`koyKaranligi`, en çok 0,25).
    let karanlik: Double

    var body: some View {
        ZStack(alignment: .topLeading) {
            YildizliGok(duraklar: GeceRenkleri.koyGokDuraklari)
            Canvas { ctx, boyut in
                Self.sehir(&ctx, boyut, yanan: yananPencere)
                Self.kanal(&ctx, CGRect(x: icerikSolu, y: 0, width: max(0, boyut.width - icerikSolu),
                                        height: boyut.height))
                if karanlik > 0 {
                    ctx.fill(Path(CGRect(x: 0, y: 0, width: icerikSolu, height: boyut.height)),
                             with: .color(GeceRenkleri.ortu.opacity(karanlik)))
                }
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Uzak şehir

    /// Tuvaldeki siluet yolunun köşeleri (`viewBox 0 0 1440 120`).
    static let siluetKoseleri: [CGPoint] = ([
        (0, 120), (0, 92), (60, 92), (60, 78), (80, 66), (100, 78), (100, 96), (150, 96), (150, 70), (170, 70),
        (170, 58), (190, 58), (190, 70), (210, 70), (210, 100), (280, 100), (280, 84), (300, 72), (320, 84),
        (320, 104), (420, 104), (420, 88), (440, 88), (440, 76), (452, 64), (464, 76), (464, 92), (520, 92),
        (520, 96), (600, 96), (600, 60), (612, 60), (612, 30), (620, 4), (628, 30), (628, 60), (640, 60),
        (640, 96), (700, 96), (700, 80), (720, 66), (740, 80), (740, 98), (820, 98), (820, 86), (840, 86),
        (840, 74), (860, 74), (860, 86), (880, 86), (880, 102), (980, 102), (980, 82), (1000, 70), (1020, 82),
        (1020, 100), (1100, 100), (1100, 74), (1116, 74), (1116, 62), (1132, 62), (1132, 74), (1148, 74),
        (1148, 98), (1240, 98), (1240, 86), (1260, 72), (1280, 86), (1280, 104), (1360, 104), (1360, 90),
        (1440, 90), (1440, 120),
    ] as [(CGFloat, CGFloat)]).map { CGPoint(x: $0.0, y: $0.1) }

    private static func sehir(_ ctx: inout GraphicsContext, _ b: CGSize, yanan: Int) {
        // Siluet pencerede üst 352, yükseklik 120 (900'lük pencereye oranlı), tam genişlik.
        let sx = b.width / 1440, sy = b.height / 900
        var yol = Path()
        yol.addLines(siluetKoseleri.map { CGPoint(x: $0.x * sx, y: (352 + $0.y) * sy) })
        yol.closeSubpath()
        ctx.fill(yol, with: .color(GeceRenkleri.siluet))
        // Yanan pencereler: `SehirPenceresi` bütün pencereye oranlıdır (merkez); tuvaldeki 4×5'lik kare.
        guard yanan > 0 else { return }
        let w = 4 * sx, h = 5 * sy
        var pencereler = Path()
        for p in Sehir.pencereler().prefix(yanan) {
            pencereler.addRect(CGRect(x: p.x * b.width - w / 2, y: p.y * b.height - h / 2, width: w, height: h))
        }
        ctx.fill(pencereler, with: .color(GeceRenkleri.yanik.opacity(0.8)))
    }

    // MARK: Kanal

    private static func kanal(_ ctx: inout GraphicsContext, _ r: CGRect) {
        guard r.width > 0, r.height > 0 else { return }
        // viewBox 1000×900 → içerik alanı.
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x / 1000 * r.width, y: r.minY + y / 900 * r.height) }
        func cokgen(_ k: [(CGFloat, CGFloat)]) -> Path {
            var yol = Path()
            yol.addLines(k.map { p($0.0, $0.1) })
            yol.closeSubpath()
            return yol
        }
        let ufuk = p(0, 470).y, dip = p(0, 900).y
        let rihtim = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [GeceRenkleri.rihtimUst, GeceRenkleri.rihtimAlt]),
            startPoint: CGPoint(x: 0, y: ufuk), endPoint: CGPoint(x: 0, y: dip))
        ctx.fill(cokgen([(0, 470), (470, 470), (250, 900), (0, 900)]), with: rihtim)
        ctx.fill(cokgen([(530, 470), (1000, 470), (1000, 900), (750, 900)]), with: rihtim)
        ctx.fill(cokgen([(470, 470), (530, 470), (750, 900), (250, 900)]), with: .linearGradient(
            Gradient(stops: [.init(color: GeceRenkleri.suUst, location: 0), .init(color: GeceRenkleri.suOrta, location: 0.5),
                             .init(color: GeceRenkleri.suAlt, location: 1)]),
            startPoint: CGPoint(x: 0, y: ufuk), endPoint: CGPoint(x: 0, y: dip)))

        let olcek = min(r.width / 1000, r.height / 900)
        var kenarlar = Path()
        kenarlar.move(to: p(470, 470)); kenarlar.addLine(to: p(250, 900))
        kenarlar.move(to: p(530, 470)); kenarlar.addLine(to: p(750, 900))
        ctx.stroke(kenarlar, with: .color(GeceRenkleri.rihtimKenari), lineWidth: 7 * olcek)

        // Yanık pencerelerin sudaki yansıması (tuvaldeki dokuz sıra; çiftlerde karşı yakadan da).
        var yansima = Path()
        for k in 0..<9 {
            let y = CGFloat(500 + k * 44)
            let e = 250 + (900 - y) / 430 * 220
            let boy = CGFloat(10 + k * 4)
            let sag = (1000 - e - boy - 6).rounded()
            yansima.move(to: p(sag, y)); yansima.addLine(to: p(sag + boy, y))
            if k.isMultiple(of: 2) {
                let sol = (e + 8).rounded()
                yansima.move(to: p(sol, y + 18)); yansima.addLine(to: p(sol + boy, y + 18))
            }
        }
        ctx.stroke(yansima, with: .color(GeceRenkleri.yanik.opacity(0.55)),
                   style: StrokeStyle(lineWidth: 3 * olcek, lineCap: .round))

        // Ayın sudaki yansıması.
        var ayYansimasi = Path()
        for (x, y, boy) in [(612, 500, 10), (606, 540, 20), (600, 590, 30), (596, 650, 38), (590, 720, 48),
                            (584, 800, 60), (578, 870, 70)] as [(CGFloat, CGFloat, CGFloat)] {
            ayYansimasi.move(to: p(x, y)); ayYansimasi.addLine(to: p(x + boy, y))
        }
        ctx.stroke(ayYansimasi, with: .color(GeceRenkleri.krem.opacity(0.35)),
                   style: StrokeStyle(lineWidth: 3 * olcek, lineCap: .round))

        // Ufuktaki köprü: gövde, üst kenar, korkuluk ve kemerin altındaki ışık.
        var govde = Path()
        govde.move(to: p(392, 536)); govde.addLine(to: p(608, 536)); govde.addLine(to: p(608, 584))
        govde.addLine(to: p(590, 584)); govde.addQuadCurve(to: p(410, 584), control: p(500, 536))
        govde.addLine(to: p(392, 584)); govde.closeSubpath()
        ctx.fill(govde, with: .color(GeceRenkleri.kopru))
        var ust = Path()
        ust.move(to: p(392, 536)); ust.addLine(to: p(608, 536))
        ctx.stroke(ust, with: .color(GeceRenkleri.kopruUstu), lineWidth: 4 * olcek)
        var korkuluk = Path()
        korkuluk.move(to: p(392, 524)); korkuluk.addLine(to: p(608, 524))
        for x in [410, 446, 482, 518, 554, 590] as [CGFloat] {
            korkuluk.move(to: p(x, 524)); korkuluk.addLine(to: p(x, 536))
        }
        ctx.stroke(korkuluk, with: .color(GeceRenkleri.korkuluk), lineWidth: 2.5 * olcek)
        var kemer = Path()
        kemer.move(to: p(410, 584)); kemer.addQuadCurve(to: p(590, 584), control: p(500, 536))
        ctx.stroke(kemer, with: .color(GeceRenkleri.yanik.opacity(0.35)), lineWidth: 2 * olcek)

        // İki köprü feneri: 10 pt nokta, `0 0 18px 8px` amber ışıltı; içerik genişliğinin %40,4 ve
        // %58,8'inde, üstten 512.
        for oran in [0.404, 0.588] as [CGFloat] {
            let merkez = CGPoint(x: r.minX + oran * r.width + 5, y: r.minY + 512 / 900 * r.height + 5)
            var isilti = ctx
            isilti.addFilter(.blur(radius: 9))
            isilti.fill(Path(ellipseIn: CGRect(x: merkez.x - 13, y: merkez.y - 13, width: 26, height: 26)),
                        with: .color(GeceRenkleri.amberIsilti(0.55)))
            ctx.fill(Path(ellipseIn: CGRect(x: merkez.x - 5, y: merkez.y - 5, width: 10, height: 10)),
                     with: .color(GeceRenkleri.lambaIsigi))
        }
    }
}
#endif
