#if os(macOS)
import SwiftUI

/// Gerçek Liquid Glass yüzey. "Saydamlığı azalt" açıkken opak kâğıt yüzey ve ince kenar.
struct CamYuzey<S: Shape>: ViewModifier {
    let sekil: S
    /// İsteğe bağlı cam tonu (kelime kartı: tuvaldeki sütlü beyaz cam).
    var ton: Color? = nil
    @Environment(\.accessibilityReduceTransparency) private var saydamligiAzalt

    @ViewBuilder
    func body(content: Content) -> some View {
        if saydamligiAzalt {
            content
                .background(Tema.Renk.kagit, in: sekil)
                .overlay(sekil.stroke(Tema.Renk.murekkep.opacity(0.14), lineWidth: 0.5))
        } else {
            content.glassEffect(ton.map { Glass.regular.tint($0) } ?? .regular, in: sekil)
        }
    }
}

extension View {
    func camYuzey<S: Shape>(_ sekil: S, ton: Color? = nil) -> some View { modifier(CamYuzey(sekil: sekil, ton: ton)) }
}

/// Pencerenin sıcak zemini: kâğıt rengi ve iki yumuşak parıltı (tuvaldeki radial-gradient'ler).
/// Her düzen kendi parıltılarını varsayılansız bir `switch` ile seçer (R4-12): yeni düzen unutulamaz.
struct ArkaPlan: View {
    enum Duzen { case kitaplik, oku, hikaye }
    var duzen: Duzen = .kitaplik

    /// Bir parıltı: renk, merkez ve bitiş yarıçapı (çerçevenin kesri).
    private struct Parilti {
        let renk: Color
        let merkez: UnitPoint
        let yaricap: CGFloat
    }

    /// Üstteki (büyük) ve alttaki parıltı.
    private var pariltilar: (ust: Parilti, alt: Parilti) {
        switch duzen {
        case .kitaplik:
            (Parilti(renk: Tema.Renk.maviParilti, merkez: UnitPoint(x: 0.2, y: 0.1), yaricap: 0.75),
             Parilti(renk: Tema.Renk.sicakParilti, merkez: UnitPoint(x: 0.9, y: 0.85), yaricap: 0.65))
        case .oku:
            (Parilti(renk: Tema.Renk.sicakParilti, merkez: UnitPoint(x: 0.12, y: 0.18), yaricap: 0.75),
             Parilti(renk: Tema.Renk.maviParilti, merkez: UnitPoint(x: 0.92, y: 0.9), yaricap: 0.65))
        case .hikaye:
            // Tuval (Hikaye.dc.html): sağ üstte sıcak, sol altta lila parıltı.
            (Parilti(renk: Tema.Renk.sicakParilti, merkez: UnitPoint(x: 0.85, y: 0.12), yaricap: 0.75),
             Parilti(renk: Tema.Renk.lilaParilti, merkez: UnitPoint(x: 0.08, y: 0.92), yaricap: 0.65))
        }
    }

    var body: some View {
        let (ust, alt) = pariltilar
        ZStack {
            Tema.Renk.zemin
            EllipticalGradient(colors: [ust.renk, ust.renk.opacity(0)], center: ust.merkez,
                               startRadiusFraction: 0, endRadiusFraction: ust.yaricap)
            EllipticalGradient(colors: [alt.renk, alt.renk.opacity(0)], center: alt.merkez,
                               startRadiusFraction: 0, endRadiusFraction: alt.yaricap)
        }
        .accessibilityHidden(true)
    }
}

/// Tasarlanmış boş / hata durumu: SF Symbol, Fraunces başlık, kısa açıklama.
struct BosDurum<Eylem: View>: View {
    let simge: String
    let baslik: String
    let aciklama: String
    @ViewBuilder var eylem: Eylem

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: simge)
                .font(.system(size: 44, weight: .light))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Tema.Renk.soluk)
                .frame(width: 92, height: 92)
                .camYuzey(Circle())
                .padding(.bottom, 6)
            Text(baslik)
                .font(Tema.Yazi.baslik(26))
                .foregroundStyle(Tema.Renk.murekkep)
                .multilineTextAlignment(.center)
            Text(aciklama)
                .font(.system(size: 14))
                .foregroundStyle(Tema.Renk.ikincil)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 380)
                .fixedSize(horizontal: false, vertical: true)
            eylem.padding(.top, 8)
        }
        .padding(32)
        .accessibilityElement(children: .contain)
    }
}

extension BosDurum where Eylem == EmptyView {
    init(simge: String, baslik: String, aciklama: String) {
        self.init(simge: simge, baslik: baslik, aciklama: aciklama) { EmptyView() }
    }
}
#endif
