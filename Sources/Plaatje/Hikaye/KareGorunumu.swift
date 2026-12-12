#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI

/// Hikâyenin bir karesi (tuvaldeki `Hikaye.dc.html`): 4:3 çerçeve, 18 pt köşe, 3 pt mürekkep kenar, krem zemin.
///
/// - Resim `SVGResmi` ile 340 pt kare bitmap olarak istenir ve çerçeveyi doldurarak kırpılır. Kare olmayan viewBox
///   kareye ortalanmış sığdırıldığından üst ve alt saydam şeritler çerçevenin dışında kalır. Koyu görünümde Plan 1'in
///   okuyucu resim işlemini alır (`okumaResmi`: hafif kısılır, göz almaz).
/// - Resim yokken hâl çekirdekten gelir (`kareHali`): sırada (saat), çiziliyor (kalem çizgisi) ya da kelime kartının
///   sakin notu (R4-15). "Ayarlar'ı aç" kartta olduğu gibi `SettingsLink`; "Yeniden dene" kareyi yeniden ister ve
///   çizilemedi işaretini siler (R4-13).
/// - Hâl değişince (ör. kare çizilince) yeni hâl yay ile belirir (ölçek 0,96 → 1, solma); "Hareketi azalt"ta solma.
/// - Dinle bu karenin altyazısını okurken çerçevenin çevresinde 3 pt amber halka yay ile gelir.
///
/// VoiceOver etiketi kareyi ve altyazısını birlikte taşıyan hücrededir (`HikayeGorunumu`); burada her şey gizli.
struct KareGorunumu: View {
    let no: Int
    let hal: KareHali
    /// Dinle bu karenin altyazısını okuyor (`altyaziKaresi`).
    let okunuyor: Bool
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @Environment(\.colorScheme) private var renkDuzeni

    /// İstenen kare bitmap (pt; `SVGRasterlestirici.boyutlar`). En geniş kare (700 pt ızgarada ~339 pt) bunu aşmaz.
    static let bitmap: CGFloat = 340
    static let kose: CGFloat = 18
    static let kenar: CGFloat = 3
    /// Okunan karenin halkası: tuvaldeki amber (`#F5BF4F`), kenar çubuğu noktasıyla aynı.
    private static let amber = Color(nsColor: NSColor(onaltilik: 0xF5BF4F))
    /// Halkanın çerçeveden uzaklığı; halkanın köşesi eş merkezli kalır.
    private static let halkaPayi: CGFloat = 5

    private var sekil: RoundedRectangle { RoundedRectangle(cornerRadius: Self.kose, style: .continuous) }

    /// Geçiş kimliği: yalnız hâl türü ya da resim dosyası değişince yay ile değişir.
    private var kimlik: String {
        switch hal {
        case .resim(let yol): "resim:\(yol)"
        case .sirada: "sirada"
        case .ciziliyor: "ciziliyor"
        case .not(let n): "not:\(n)"
        }
    }

    /// Resmin krem kâğıdı her görünümde aynıdır (çizimle bütünleşir). Resimsiz hâllerde koyu görünümde okuyucunun
    /// koyu kâğıdı: krem bir kutu koyu sayfada parlamasın (kartın `KagitDaire`'si gibi).
    private var zemin: Color {
        if case .resim = hal { return Tema.Renk.resimKagidi }
        return renkDuzeni == .dark ? Tema.Renk.sayfa : Tema.Renk.resimKagidi
    }

    var body: some View {
        ZStack {
            zemin
            ic
                .id(kimlik)
                .transition(hareketiAzalt ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
        }
        .aspectRatio(4.0 / 3.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(sekil)
        .overlay { sekil.strokeBorder(Tema.Renk.murekkep, lineWidth: Self.kenar) }
        .overlay { halka }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: kimlik)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: okunuyor)
    }

    /// Okunan karenin amber halkası: çerçevenin 5 pt dışında; yay ile hafifçe büyüyüp solarak gelir.
    private var halka: some View {
        RoundedRectangle(cornerRadius: Self.kose + Self.halkaPayi, style: .continuous)
            .strokeBorder(Self.amber, lineWidth: 3)
            .padding(-Self.halkaPayi)
            .scaleEffect(okunuyor || hareketiAzalt ? 1 : 0.98)
            .opacity(okunuyor ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var ic: some View {
        switch hal {
        case .resim(let yol):
            // Kare bitmap çerçeve genişliğine ölçeklenir; 4:3 çerçeve üst ve alt şeritleri kırpar.
            GeometryReader { g in
                SVGResmi(yol, boyut: Self.bitmap, daire: false, cerceve: false, solarak: true)
                    .scaleEffect(g.size.width / Self.bitmap)
                    .frame(width: g.size.width, height: g.size.height)
            }
            .environment(\.okumaResmi, true)
            .accessibilityHidden(true)
        case .sirada:
            VStack(spacing: 10) {
                Image(systemName: "clock")
                    .font(.system(size: 26, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Tema.Renk.soluk)
                Text(HikayeMetni.siradaMetni)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Tema.Renk.soluk)
            }
            .accessibilityHidden(true)
        case .ciziliyor:
            VStack(spacing: 10) {
                KalemCizgisi()
                    .frame(width: 120, height: 48)
                Text(HikayeMetni.ciziliyorMetni)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Tema.Renk.soluk)
            }
            .accessibilityHidden(true)
        case .not(let n):
            VStack(spacing: 10) {
                Image(systemName: n.simge)
                    .font(.system(size: 26, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Tema.Renk.soluk)
                Text(n.metin)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Tema.Renk.murekkep)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let eylem = n.eylem {
                    eylemDugmesi(eylem)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    /// Notun tek eylemi, kartın resim dairesindeki gibi cam kapsül (sistemin üstüne gelme ve basılma durumları).
    @ViewBuilder
    private func eylemDugmesi(_ eylem: KartEylemi) -> some View {
        Group {
            switch eylem {
            case .ayarlariAc:
                SettingsLink {
                    Label(KartEylemi.ayarlariAc.metin, systemImage: "gearshape")
                        .font(.system(size: 13, weight: .semibold))
                }
            case .yenidenDene:
                Button {
                    Task { await durum.kareyiYenidenCiz(no) }
                } label: {
                    Label(KartEylemi.yenidenDene.metin, systemImage: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                }
            }
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    }
}
#endif
