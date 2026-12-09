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
struct ArkaPlan: View {
    enum Duzen { case kitaplik, oku }
    var duzen: Duzen = .kitaplik

    var body: some View {
        let (ust, alt) = duzen == .kitaplik
            ? (Tema.Renk.maviParilti, Tema.Renk.sicakParilti)
            : (Tema.Renk.sicakParilti, Tema.Renk.maviParilti)
        ZStack {
            Tema.Renk.zemin
            EllipticalGradient(colors: [ust, ust.opacity(0)],
                               center: UnitPoint(x: duzen == .kitaplik ? 0.2 : 0.12, y: duzen == .kitaplik ? 0.1 : 0.18),
                               startRadiusFraction: 0, endRadiusFraction: 0.75)
            EllipticalGradient(colors: [alt, alt.opacity(0)],
                               center: UnitPoint(x: duzen == .kitaplik ? 0.9 : 0.92, y: duzen == .kitaplik ? 0.85 : 0.9),
                               startRadiusFraction: 0, endRadiusFraction: 0.65)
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
