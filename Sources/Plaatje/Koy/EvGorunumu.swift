#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI

// MARK: - Öğe (ev, tekne, tezgâh)

/// Köyde görünen tek bir öğe, kendi çerçevesinde (`KoyOgesi.x/y/genislik/yukseklik`). Bütün ölçüler
/// öğeden gelir; burada yalnız yerleştirme ve tuvaldeki biçimler var. Sönük öğenin tamamı tuvaldeki
/// `brightness(0.55) saturate(0.55)` ile kısılır; etiket bu süzgecin dışında kalır (okunaklı kalsın).
struct KoyOgesiGorunumu: View {
    let oge: KoyOgesi
    /// Fare üstünde: uzaktaki öğenin etiketi de görünür.
    let uzerinde: Bool

    private var sonuk: Bool { oge.kelime.sonuk }

    var body: some View {
        govde
            .compositingGroup()
            .saturation(sonuk ? 0.55 : 1)
            .colorMultiply(sonuk ? Color(white: 0.55) : .white)
            .frame(width: oge.genislik, height: oge.yukseklik)
            .overlay(alignment: .top) {
                KoyEtiketi(lemma: oge.kelime.lemma, k: oge.k, sonuk: sonuk)
                    .offset(y: oge.yukseklik + etiketPayi)
                    .opacity(oge.etiketHepGorunur || uzerinde ? 1 : 0)
                    .animation(Tema.Hareket.dokunus, value: uzerinde)
            }
    }

    /// Etiketin öğenin altına uzaklığı: tekne su çizgisinin altında.
    private var etiketPayi: CGFloat { oge.tur == .tekne ? 6 + TekneGorunumu.suCizgisiPayi : 6 }

    @ViewBuilder
    private var govde: some View {
        switch oge.tur {
        case .ev: EvGorunumu(oge: oge, uzerinde: uzerinde)
        case .tekne: TekneGorunumu(oge: oge, uzerinde: uzerinde)
        case .tezgah: TezgahGorunumu(oge: oge, uzerinde: uzerinde)
        }
    }
}

// MARK: - Ev

/// Kanal evi: çatı biçimli cephe (tuvaldeki `clip-path`), yakaya göre iç gölge, iki sıra iki
/// pencere, kemerli kapı ve cephenin %22'sinden başlayan resim dairesi.
struct EvGorunumu: View {
    let oge: KoyOgesi
    let uzerinde: Bool

    var body: some View {
        let g = oge.genislik, h = oge.yukseklik
        let sekil = CatiSekli(cati: oge.cati)
        let golge = min(6, g * 0.2)
        ZStack(alignment: .topLeading) {
            // Cephe ve iç gölge (`inset ∓6px 0 0 rgba(0,0,0,0.18)`: sol yakada sağda, sağ yakada solda).
            ZStack(alignment: oge.sagYaka ? .leading : .trailing) {
                sekil.fill(GeceRenkleri.cepheler[oge.renk % GeceRenkleri.cepheler.count])
                Rectangle().fill(Color.black.opacity(0.18)).frame(width: golge)
            }
            .frame(width: g, height: h)
            .clipShape(sekil)

            Pencereler(yanik: !oge.kelime.sonuk)
                .frame(width: g * 0.68, height: h * 0.27)
                .offset(x: g * 0.16, y: h * 0.56)

            UnevenRoundedRectangle(topLeadingRadius: g * 0.09, topTrailingRadius: g * 0.09, style: .circular)
                .fill(GeceRenkleri.kapi)
                .frame(width: g * 0.18, height: h * 0.14)
                .offset(x: g * 0.41, y: h * 0.86)

            KoyResmi(yol: oge.kelime.resim, cap: oge.resimCapi, sonuk: oge.kelime.sonuk, k: oge.k,
                     halka: .ev, uzerinde: uzerinde)
                .position(x: oge.resimMerkezX - oge.x, y: oge.resimMerkezY - oge.y)
        }
        .frame(width: g, height: h, alignment: .topLeading)
    }
}

/// Tuvaldeki `.ramen` maskesi: iki sütun (%0–36, %64–100) × iki sıra (%0–36, %52–88).
private struct Pencereler: View {
    let yanik: Bool

    var body: some View {
        Canvas { ctx, b in
            var yol = Path()
            for sx in [0, 0.64] as [CGFloat] {
                for sy in [0, 0.52] as [CGFloat] {
                    yol.addRect(CGRect(x: sx * b.width, y: sy * b.height, width: 0.36 * b.width, height: 0.36 * b.height))
                }
            }
            ctx.fill(yol, with: .color(yanik ? GeceRenkleri.yanik : GeceRenkleri.sonuk))
        }
    }
}

/// Dört çatı biçimi; köşeler tuvaldeki `clip-path` çokgenlerinden (yüzde olarak).
struct CatiSekli: Shape {
    /// 0 trap (basamaklı), 1 hals (boyunlu), 2 tuit (sivri), 3 lijst (düz saçaklı).
    let cati: Int

    nonisolated static let koseler: [[CGPoint]] = ([
        [(0, 100), (0, 30), (12, 30), (12, 20), (26, 20), (26, 10), (40, 10), (40, 0), (60, 0), (60, 10),
         (74, 10), (74, 20), (88, 20), (88, 30), (100, 30), (100, 100)],
        [(0, 100), (0, 34), (18, 34), (26, 24), (30, 8), (40, 3), (50, 0), (60, 3), (70, 8), (74, 24), (82, 34),
         (100, 34), (100, 100)],
        [(0, 100), (0, 26), (50, 0), (100, 26), (100, 100)],
        [(0, 100), (0, 7), (4, 7), (4, 0), (96, 0), (96, 7), (100, 7), (100, 100)],
    ] as [[(CGFloat, CGFloat)]]).map { $0.map { CGPoint(x: $0.0 / 100, y: $0.1 / 100) } }

    func path(in r: CGRect) -> Path {
        let k = Self.koseler[((cati % 4) + 4) % 4]
        var yol = Path()
        yol.addLines(k.map { CGPoint(x: r.minX + $0.x * r.width, y: r.minY + $0.y * r.height) })
        yol.closeSubpath()
        return yol
    }
}

// MARK: - Tekne

/// Fiil teknesi: resim dairesi (3 pt `#E9DCC4` halka, amber ışık), altında yamuk gövde (iç gölge)
/// ve su çizgisi. Çerçeve = resim ∪ gövde (`KoyDuzeni`).
struct TekneGorunumu: View {
    let oge: KoyOgesi
    let uzerinde: Bool

    /// Su çizgisinin gövdenin altına uzaklığı ve kalınlığı (tuval: 4 + 3).
    static let suCizgisiPayi: CGFloat = 7

    var body: some View {
        let c = oge.resimCapi
        let govdeG = oge.genislik, govdeH = 0.31 * c
        ZStack(alignment: .topLeading) {
            KoyResmi(yol: oge.kelime.resim, cap: c, sonuk: oge.kelime.sonuk, k: oge.k, halka: .tekne,
                     uzerinde: uzerinde)
                .position(x: oge.resimMerkezX - oge.x, y: oge.resimMerkezY - oge.y)
            GovdeSekli()
                .fill(GeceRenkleri.tekneGovdesi)
                .overlay(alignment: .bottom) {
                    // `inset 0 -6px 0 #9C8466`: tabanda koyu şerit (gövdeyle oranlı).
                    Rectangle().fill(GeceRenkleri.tekneGolgesi).frame(height: govdeH * 0.23)
                }
                .clipShape(GovdeSekli())
                .frame(width: govdeG, height: govdeH)
                .offset(y: oge.yukseklik - govdeH)
            Capsule()
                .fill(GeceRenkleri.suCizgisi)
                .frame(width: govdeG, height: 3)
                .offset(y: oge.yukseklik + 4)
        }
        .frame(width: oge.genislik, height: oge.yukseklik, alignment: .topLeading)
    }
}

/// `polygon(0 0, 100% 0, 86% 100%, 14% 100%)`.
private struct GovdeSekli: Shape {
    func path(in r: CGRect) -> Path {
        var yol = Path()
        yol.addLines([CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                      CGPoint(x: r.minX + 0.86 * r.width, y: r.maxY), CGPoint(x: r.minX + 0.14 * r.width, y: r.maxY)])
        yol.closeSubpath()
        return yol
    }
}

// MARK: - Tezgâh

/// Pazar tezgâhı: iki direk, çizgili tente (`#B8743E` ve krem şeritler, dilimli alt kenar), tezgâh
/// tahtası ve en önde resim dairesi (merkezi tabandan `0,55·h` yukarıda).
struct TezgahGorunumu: View {
    let oge: KoyOgesi
    let uzerinde: Bool

    var body: some View {
        let g = oge.genislik, h = oge.yukseklik
        ZStack(alignment: .topLeading) {
            // Direkler
            ForEach([0.06, 0.9] as [CGFloat], id: \.self) { x in
                Rectangle().fill(GeceRenkleri.direk)
                    .frame(width: max(1, g * 0.04), height: h * 0.9)
                    .offset(x: g * x, y: h * 0.1)
            }
            Tente()
                .frame(width: g, height: h * 0.24)
            // Tezgâh tahtası (üst kenarı açık) ve ön yüzü.
            Rectangle().fill(GeceRenkleri.tezgahTahtasi)
                .overlay(alignment: .top) { Rectangle().fill(GeceRenkleri.kopruUstu).frame(height: max(1, h * 0.02)) }
                .frame(width: g, height: h * 0.1)
                .offset(y: h * 0.68)
            Rectangle().fill(GeceRenkleri.tezgahOnu)
                .frame(width: g * 0.92, height: h * 0.22)
                .offset(x: g * 0.04, y: h * 0.78)
            // Resim en önde: tentenin altından ve tahtanın üstünden bütünüyle görünür.
            KoyResmi(yol: oge.kelime.resim, cap: oge.resimCapi, sonuk: oge.kelime.sonuk, k: oge.k, halka: .tekne,
                     uzerinde: uzerinde)
                .position(x: oge.resimMerkezX - oge.x, y: oge.resimMerkezY - oge.y)
        }
        .frame(width: g, height: h, alignment: .topLeading)
    }
}

/// Çizgili tente: altı şerit, alt kenarı yarım daire dilimli.
private struct Tente: View {
    static let seritSayisi = 6

    var body: some View {
        Canvas { ctx, b in
            let n = Self.seritSayisi
            let w = b.width / CGFloat(n)
            let govde = b.height * 0.7
            let r = w / 2
            for i in 0..<n {
                var yol = Path()
                let x = CGFloat(i) * w
                yol.addRect(CGRect(x: x, y: 0, width: w, height: govde))
                yol.addEllipse(in: CGRect(x: x, y: govde - min(r, b.height - govde), width: w,
                                          height: 2 * min(r, b.height - govde)))
                ctx.fill(yol, with: .color(i.isMultiple(of: 2) ? GeceRenkleri.tente : GeceRenkleri.krem))
            }
        }
    }
}

// MARK: - Resim dairesi

/// Öğenin resmi: krem zeminli daire. Ev yanıkken `#FFD37A` halka ve amber ışık, sönükken `#2E2A2A`
/// halka; tekne ve tezgâhta 3 pt `#E9DCC4` halka ve amber ışık. Sönük resim gri tonlu ve %60 parlak.
/// Resim `SVGRasterlestirici`'nin boyutlarından gerekenin bir üstüyle istenir; boyut değişirken eski
/// resim yerinde kalır (yürürken titremez).
struct KoyResmi: View {
    enum Halka { case ev, tekne }

    let yol: String
    let cap: CGFloat
    let sonuk: Bool
    let k: Double
    let halka: Halka
    let uzerinde: Bool

    @State private var resim: NSImage?
    @State private var yuklenen: String?
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    init(yol: String, cap: CGFloat, sonuk: Bool, k: Double, halka: Halka, uzerinde: Bool) {
        self.yol = yol; self.cap = cap; self.sonuk = sonuk; self.k = k; self.halka = halka; self.uzerinde = uzerinde
        let boyut = Self.istek(cap)
        let hazir = SVGRasterlestirici.ortak.bellekte(goreliYol: yol, nokta: boyut)
        _resim = State(initialValue: hazir)
        _yuklenen = State(initialValue: hazir == nil ? nil : Self.anahtar(yol, boyut))
    }

    /// Gereken çaptan büyük ya da eşit en küçük boyut; hiçbiri yetmezse en büyüğü.
    static func istek(_ cap: CGFloat) -> CGFloat {
        SVGRasterlestirici.boyutlar.first { $0 >= cap } ?? SVGRasterlestirici.boyutlar.last ?? cap
    }

    private static func anahtar(_ yol: String, _ boyut: CGFloat) -> String { "\(yol)|\(SVGOnbellek.sayi(boyut))" }

    private var halkaKalinligi: CGFloat {
        switch halka {
        case .ev: sonuk ? 3 : CGFloat(max(2, (4 * k).rounded()))
        case .tekne: 3
        }
    }

    private var halkaRengi: Color {
        switch halka {
        case .ev: sonuk ? GeceRenkleri.sonukHalka : GeceRenkleri.yanik
        case .tekne: sonuk ? GeceRenkleri.sonukHalka : GeceRenkleri.tekneHalkasi
        }
    }

    /// Işık: ev `0 0 (30k+8)px (8k)px rgba(255,211,122,0.7)`, tekne `0 0 22px rgba(255,211,122,0.45)`.
    /// Fare üstündeyken biraz güçlenir.
    private var isik: (yayilma: CGFloat, bulaniklik: CGFloat, alfa: Double)? {
        guard !sonuk else { return nil }
        let artis: CGFloat = uzerinde ? 1.25 : 1
        switch halka {
        case .ev: return (CGFloat(8 * k), CGFloat(30 * k + 8) / 2 * artis, 0.7)
        case .tekne: return (0, 11 * artis, 0.45)
        }
    }

    var body: some View {
        let boyut = Self.istek(cap)
        ZStack {
            if let isik {
                Circle()
                    .fill(GeceRenkleri.amberIsilti(isik.alfa))
                    .frame(width: cap + 2 * (halkaKalinligi + isik.yayilma), height: cap + 2 * (halkaKalinligi + isik.yayilma))
                    .blur(radius: isik.bulaniklik)
            }
            Circle()
                .fill(halkaRengi)
                .frame(width: cap + 2 * halkaKalinligi, height: cap + 2 * halkaKalinligi)
            ZStack {
                GeceRenkleri.resimZemini
                if let resim {
                    Image(nsImage: resim)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fill)
                        .grayscale(sonuk ? 1 : 0)
                        .colorMultiply(sonuk ? Color(white: 0.6) : .white)
                        .transition(.opacity)
                }
            }
            .frame(width: cap, height: cap)
            .clipShape(Circle())
        }
        .scaleEffect(uzerinde && !hareketiAzalt ? 1.04 : 1)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: uzerinde)
        .task(id: Self.anahtar(yol, boyut)) { await yukle(boyut) }
    }

    private func yukle(_ boyut: CGFloat) async {
        let anahtar = Self.anahtar(yol, boyut)
        guard yuklenen != anahtar else { return }
        let yeni = await SVGRasterlestirici.ortak.resim(goreliYol: yol, nokta: boyut)
        guard !Task.isCancelled else { return }
        // İlk yükleme solarak gelir; boyut değişimi (yürürken) sessizce yerine geçer.
        if resim == nil {
            withAnimation(Tema.Hareket.solma) { resim = yeni }
        } else if let yeni {
            resim = yeni
        }
        yuklenen = anahtar
    }
}

// MARK: - Etiket

/// Öğenin Hollandaca adı: yanıkta krem zemin ve mürekkep, sönükte koyu zemin ve açık yazı; boyut
/// `max(11, 15k + 1)`.
struct KoyEtiketi: View {
    let lemma: String
    let k: Double
    let sonuk: Bool

    var body: some View {
        Text(verbatim: lemma)
            .font(.system(size: CGFloat(max(11, (15 * k + 1).rounded())), weight: .semibold))
            .foregroundStyle(sonuk ? GeceRenkleri.etiketSonukYazi : GeceRenkleri.etiketYanikYazi)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 9)
            .padding(.vertical, 2)
            .background(sonuk ? GeceRenkleri.etiketSonukZemin : GeceRenkleri.etiketYanikZemin,
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .environment(\.locale, Locale(identifier: "nl_NL"))
    }
}
#endif
