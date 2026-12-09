#if os(macOS)
import PlaatjeCore
import SwiftUI

/// Tuvaldeki cam kenar çubuğu: 236 pt, 26 pt köşe, "Plaatje" Fraunces 28, 44 pt satırlar.
struct KenarCubugu: View {
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @Namespace private var secim

    /// Trafik ışıklarına ayrılan üst boşluk.
    static let isikPayi: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear.frame(height: Self.isikPayi)

            Text("Plaatje")
                .font(Tema.Yazi.baslik(28))
                .tracking(-0.28)
                .foregroundStyle(Tema.Renk.murekkep)
                .padding(.horizontal, 10)
                .padding(.bottom, 14)
                .accessibilityAddTraits(.isHeader)

            KenarSatiri(baslik: "Oku", simge: "book.pages", secili: durum.bolum.okuMu, ad: secim) {
                gec { durum.okuyaGit() }
            }
            YakindaSatiri(baslik: "Köy", simge: "house")
            YakindaSatiri(baslik: "Hikâye", simge: "square.grid.2x2")
            KenarSatiri(baslik: "Kitaplık", simge: "books.vertical", secili: durum.bolum == .kitaplik, ad: secim) {
                gec { durum.bolum = .kitaplik }
            }

            Spacer(minLength: 12)

            if !durum.oturumKelimeleri.isEmpty {
                OturumKutusu(anahtarlar: durum.oturumKelimeleri, kelimeler: durum.kelimeler)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if durum.yuklendi && durum.ornekModu {
                OrnekNotu()
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else if durum.yuklendi && !durum.ayarlarTamam {
                BaglantiNotu(erisimYok: durum.anahtarErisimiYok)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(width: 236)
        .frame(maxHeight: .infinity, alignment: .top)
        .camYuzey(RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous))
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.ayarlarTamam)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.anahtarErisimiYok)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.oturumKelimeleri)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Bölümler")
    }

    private func gec(_ degistir: () -> Void) {
        withAnimation(Tema.Hareket.uygun(hareketiAzalt), degistir)
    }
}

/// Seçilebilir satır: sistem düğmesi davranışı (üstüne gelme, basılma), seçili satır beyaz %85.
private struct KenarSatiri: View {
    let baslik: String
    let simge: String
    let secili: Bool
    let ad: Namespace.ID
    let eylem: () -> Void

    var body: some View {
        Button(action: eylem) {
            HStack(spacing: 12) {
                Image(systemName: simge)
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 15, weight: secili ? .semibold : .regular))
                    .frame(width: 22)
                Text(baslik)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(KenarSatiriBicimi(secili: secili, ad: ad))
        .accessibilityLabel(baslik)
        .accessibilityAddTraits(secili ? .isSelected : [])
    }
}

private struct KenarSatiriBicimi: ButtonStyle {
    let secili: Bool
    let ad: Namespace.ID

    func makeBody(configuration: Configuration) -> some View {
        KenarSatiriGovdesi(etiket: configuration.label, basili: configuration.isPressed, secili: secili, ad: ad)
    }
}

private struct KenarSatiriGovdesi<Etiket: View>: View {
    let etiket: Etiket
    let basili: Bool
    let secili: Bool
    let ad: Namespace.ID
    @State private var uzerinde = false
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    private let sekil = RoundedRectangle(cornerRadius: Tema.Kose.satir, style: .continuous)

    var body: some View {
        etiket
            .font(.system(size: 15, weight: secili ? .semibold : .regular))
            .foregroundStyle(secili ? Tema.Renk.murekkep : Tema.Renk.ikincil)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44, alignment: .leading)
            .background {
                ZStack {
                    if secili {
                        sekil.fill(Tema.Renk.secili)
                            .shadow(color: Color.black.opacity(0.08), radius: 1.5, y: 1)
                            .matchedGeometryEffect(id: "secim", in: ad)
                    }
                    sekil.fill(Tema.Renk.murekkep.opacity(basili ? 0.08 : (uzerinde && !secili ? 0.045 : 0)))
                }
            }
            .contentShape(sekil)
            // "Hareketi azalt": basılınca küçülmez; yalnız ton değişir.
            .scaleEffect(basili && !hareketiAzalt ? 0.985 : 1)
            .onHover { uzerinde = $0 }
            .animation(Tema.Hareket.dokunus, value: uzerinde)
            .animation(Tema.Hareket.dokunus, value: basili)
    }
}

/// Henüz gelmeyen bölüm: soluk, seçilemez, "yakında" çipi (12 pt köşe).
private struct YakindaSatiri: View {
    let baslik: String
    let simge: String

    var body: some View {
        HStack(spacing: 12) {
            Group {
                Image(systemName: simge)
                    .symbolRenderingMode(.hierarchical)
                    .frame(width: 22)
                Text(baslik)
            }
            .opacity(0.45)
            Spacer(minLength: 4)
            Text("yakında")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Tema.Renk.soluk)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Tema.Renk.murekkep.opacity(0.06),
                            in: RoundedRectangle(cornerRadius: Tema.Kose.cip, style: .continuous))
        }
        .font(.system(size: 15))
        .foregroundStyle(Tema.Renk.ikincil)
        .padding(.horizontal, 12)
        .frame(height: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(baslik), yakında")
    }
}

/// "Bu oturumda N yeni ev": bu oturumda kartı açılan kelimelerin küçük resimleri (en yenisi
/// solda, en çok beş) ve sayısı. Tuvaldeki kenar çubuğu kutusu; köşesi satırlarla eşmerkezli.
private struct OturumKutusu: View {
    let anahtarlar: [KelimeAnahtari]
    let kelimeler: [KelimeAnahtari: KelimeKaydi]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Array(anahtarlar.suffix(5).reversed()), id: \.self) { a in
                    SVGResmi(kelimeler[a]?.guncelCizim?.dosya, boyut: 30)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            Text("Bu oturumda \(Text("\(anahtarlar.count) yeni ev").fontWeight(.semibold).foregroundStyle(Tema.Renk.murekkep))")
                .font(.system(size: 13))
                .monospacedDigit()
                .foregroundStyle(Tema.Renk.ikincil)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tema.Renk.kartYuzeyi.opacity(0.8),
                    in: RoundedRectangle(cornerRadius: Tema.Kose.satir, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Bu oturumda \(anahtarlar.count) yeni ev: \(anahtarlar.map(\.lemma).joined(separator: ", "))"))
    }
}

/// `--ornek`: bağlantı notunun yerinde duran, aynı biçimde ama düğmesiz kısa not. Uygulamanın ağsız
/// bir deneme kitaplığıyla açıldığını söyler.
private struct OrnekNotu: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: "sparkles")
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Tema.Renk.de)
                Text("Örnek kitaplık")
                    .foregroundStyle(Tema.Renk.murekkep)
                    .lineLimit(1)
            }
            .font(.system(size: 13, weight: .semibold))
            Text("Ağsız bir deneme: kelimelere\ntıkla, kartları gez.")
                .font(.system(size: 12))
                .foregroundStyle(Tema.Renk.ikincil)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tema.Renk.murekkep.opacity(0.045),
                    in: RoundedRectangle(cornerRadius: Tema.Kose.satir, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Bağlantı ayarlanmamışken kenar çubuğunun altında duran sakin not. Köşesi kenar çubuğuyla
/// eşmerkezli (satırlarla aynı 14 pt), dolgusu yüzeyin bir tonu: ayrı bir pano gibi durmaz.
/// Anahtar Zinciri erişimi reddedildiyse kilit simgesiyle bunu söyler. Metin iki dengeli satırdır
/// (188 pt genişlikte son satırda tek sözcük kalmasın diye satır sonu elle verilir).
private struct BaglantiNotu: View {
    let erisimYok: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: erisimYok ? "lock.fill" : "paintbrush.pointed")
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Tema.Renk.het)
                    .contentTransition(.symbolEffect(.replace))
                Text(erisimYok ? "Anahtar Zinciri erişimi yok" : "Bağlantı gerekli")
                    .foregroundStyle(Tema.Renk.murekkep)
                    .lineLimit(1)
                    // 188 pt satıra sığmazsa tek satırda hafifçe küçülür (iki satıra bölünmez).
                    .minimumScaleFactor(0.85)
            }
            .font(.system(size: 13, weight: .semibold))
            Text(erisimYok ? "Anahtarı Ayarlar'da\nyeniden girip kaydet." : "Resimleri Claude çizer.\nAyarlar'dan bağlantıyı kur.")
                .font(.system(size: 12))
                .foregroundStyle(Tema.Renk.ikincil)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            SettingsLink {
                Label("Ayarları aç", systemImage: "gearshape")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(Tema.Renk.dugme)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .padding(.top, 6)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tema.Renk.murekkep.opacity(0.045),
                    in: RoundedRectangle(cornerRadius: Tema.Kose.satir, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}
#endif
