#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI

/// Rehberin açıldığı yer: Oku'daki Dinle düğmesi, kartın ses düğmesi ya da Hikâye'nin Dinle düğmesi (R4-2).
enum SesRehberiYeri: Hashable, Sendable { case dinle, kart, hikaye }

/// Rehberin çapalandığı düğmelerin sınırları (yer → düğme).
struct SesRehberiCapasi: PreferenceKey {
    static var defaultValue: [SesRehberiYeri: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [SesRehberiYeri: Anchor<CGRect>],
                       nextValue: () -> [SesRehberiYeri: Anchor<CGRect>]) {
        value.merge(nextValue()) { a, _ in a }
    }
}

/// Hollandaca ses indirme rehberi (K11, R3-7): pencere içinde çizilen 320 pt cam katman (açılır
/// pencere değil: tek pencere görüntüsüne girer). Metinler `SesRehberi`'nden gelir. Ayarlar'ın Ses
/// sekmesinde `satirIci` olarak camsız, form satırının içinde durur.
struct SesRehberiGorunumu: View {
    let rehber: SesRehberi
    var satirIci = false

    static let genislik: CGFloat = 320

    var body: some View {
        if satirIci {
            icerik
                .padding(.vertical, 6)
        } else {
            icerik
                .padding(20)
                .frame(width: Self.genislik)
                .camYuzey(RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous))
                .shadow(color: Color.black.opacity(0.16), radius: 24, y: 12)
        }
    }

    private var icerik: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: rehber.simge)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Tema.Renk.de)
                Text(rehber.baslik)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Tema.Renk.murekkep)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            Text(rehber.metin)
                .font(.system(size: 13))
                .foregroundStyle(Tema.Renk.ikincil)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(rehber.adimlar.enumerated()), id: \.offset) { i, adim in
                    HStack(alignment: .firstTextBaseline, spacing: 9) {
                        Text("\(i + 1)")
                            .font(.system(size: 10.5, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(Tema.Renk.murekkep)
                            .frame(width: 16, height: 16)
                            .background(Circle().fill(Tema.Renk.murekkep.opacity(0.09)))
                        Text(adim)
                            .font(.system(size: 13))
                            .foregroundStyle(Tema.Renk.murekkep)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            Button(action: sistemAyarlariniAc) {
                Text("Sistem Ayarları'nı aç")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.glassProminent)
            .tint(Tema.Renk.dugme)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .padding(.top, 2)
            .help("Erişilebilirlik › Seslendirilen İçerik")

            Text("Ses inince Plaatje kendiliğinden fark eder.")
                .font(.system(size: 11.5))
                .foregroundStyle(Tema.Renk.soluk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    /// Seslendirilen İçerik bölmesi; açılmazsa Erişilebilirlik. Ekran görüntüsü modunda hiçbir şey
    /// yapmaz (R3-26).
    private func sistemAyarlariniAc() {
        guard !Baslatma.simdiki.ekranModu else { return }
        let adresler = ["x-apple.systempreferences:com.apple.preference.universalaccess?SpokenContent",
                        "x-apple.systempreferences:com.apple.preference.universalaccess"]
        for adres in adresler {
            if let url = URL(string: adres), NSWorkspace.shared.open(url) { return }
        }
    }
}

/// Rehberin pencere içi katmanı: dışarı tıklama ya da Esc kapatır. Rehber, açan düğmenin altına
/// çapalanır (`SesRehberiCapasi`); pencere kenarlarına 12 pt'den çok yaklaşmaz.
struct SesRehberiKatmani: View {
    let yer: SesRehberiYeri
    let rehber: SesRehberi
    let capalar: [SesRehberiYeri: Anchor<CGRect>]
    let kapat: () -> Void
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @FocusState private var odakta: Bool

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                // Dışarı tıklama yakalayıcısı (görünmez).
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: kapat)
                    .accessibilityHidden(true)
                if let capa = capalar[yer] {
                    let r = g[capa]
                    let gen = SesRehberiGorunumu.genislik
                    let x = min(max(r.midX - gen / 2, 12), max(g.size.width - gen - 12, 12))
                    SesRehberiGorunumu(rehber: rehber)
                        .offset(x: x, y: r.maxY + 10)
                        .transition(hareketiAzalt ? .opacity
                                    : .scale(scale: 0.96, anchor: .top).combined(with: .opacity))
                }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($odakta)
        .onKeyPress(.escape) {
            kapat()
            return .handled
        }
        .onAppear { odakta = true }
        .accessibilityAction(.escape, kapat)
        .accessibilityAddTraits(.isModal)
    }
}
#endif
