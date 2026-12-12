#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI

/// Tuvaldeki cam kenar çubuğu: 236 pt, 26 pt köşe, "Plaatje" Fraunces 28, 44 pt satırlar.
/// Köy ve Akşam yürüyüşünde gece camıdır (koyu görünüm, `AnaGorunum`) ve altında köyün toplamı durur.
struct KenarCubugu: View {
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @Namespace private var secim

    /// Trafik ışıklarına ayrılan üst boşluk.
    static let isikPayi: CGFloat = 30
    static let genislik: CGFloat = 236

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
            KenarSatiri(baslik: "Köy", simge: "house", secili: durum.bolum == .koy, ad: secim,
                        rozet: sonukLamba > 0 ? sonukLamba : nil,
                        erisimEtiketi: sonukLamba > 0 ? "Köy, bu akşam \(sonukLamba) lamba sönük" : nil) {
                gec { durum.bolum = .koy }
            }
            KenarSatiri(baslik: "Hikâye", simge: "square.grid.2x2", secili: durum.bolum == .hikaye, ad: secim,
                        nokta: durum.hikayeBekliyorMu,
                        erisimEtiketi: durum.hikayeBekliyorMu ? HikayeMetni.kenarErisim : nil) {
                gec { durum.bolum = .hikaye }
            }
            KenarSatiri(baslik: "Kitaplık", simge: "books.vertical", secili: durum.bolum == .kitaplik, ad: secim) {
                gec { durum.bolum = .kitaplik }
            }

            Spacer(minLength: 12)

            if gece {
                KoyToplamKarti(toplam: koyToplami(koy: durum.koy, sehir: durum.koySehir))
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else if !durum.oturumKelimeleri.isEmpty {
                OturumKutusu(anahtarlar: durum.oturumKelimeleri, kelimeler: durum.kelimeler)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if durum.yuklendi && durum.ornekModu {
                KenarOrnekNotu(kurulamadi: durum.ornekKurulamadi)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else if durum.yuklendi && !durum.ayarlarTamam {
                BaglantiNotu(erisimYok: durum.anahtarErisimiYok)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(width: Self.genislik)
        .frame(maxHeight: .infinity, alignment: .top)
        .camYuzey(RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous))
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.ayarlarTamam)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.anahtarErisimiYok)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.oturumKelimeleri)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: sonukLamba)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.hikayeBekliyorMu)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Bölümler")
    }

    /// Köy ve Akşam yürüyüşü: gece kenar çubuğu ve köyün toplamı.
    private var gece: Bool { durum.bolum == .koy || durum.bolum == .yuruyus }

    /// Bu akşamın sönük lambaları (≤ 12; birikmiş sayı değil, K6). 0'da rozet yok.
    private var sonukLamba: Int { durum.anlik.sonukler.count }

    private func gec(_ degistir: () -> Void) {
        withAnimation(Tema.Hareket.uygun(hareketiAzalt), degistir)
    }
}

/// Seçilebilir satır: sistem düğmesi davranışı (üstüne gelme, basılma), seçili satır beyaz %85.
/// Sağda isteğe bağlı amber rozet (Köy: bu akşamın sönük lambaları; kırmızı değil) ya da aynı yerde
/// sayısız amber nokta (Hikâye: bekleyen hikâye). İkisi birlikte verilmez; verilirse rozet görünür.
private struct KenarSatiri: View {
    let baslik: String
    let simge: String
    let secili: Bool
    let ad: Namespace.ID
    var rozet: Int? = nil
    /// 8 pt amber nokta (sayı değil, suçluluk değil; K7).
    var nokta: Bool = false
    /// Rozet ya da nokta varken VoiceOver etiketi (ör. "Köy, bu akşam 6 lamba sönük").
    var erisimEtiketi: String? = nil
    let eylem: () -> Void
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        Button(action: eylem) {
            HStack(spacing: 12) {
                Image(systemName: simge)
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 15, weight: secili ? .semibold : .regular))
                    .frame(width: 22)
                Text(baslik)
                Spacer(minLength: 0)
                if let rozet {
                    AmberRozet(sayi: rozet)
                        .transition(hareketiAzalt ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
                } else if nokta {
                    AmberNokta()
                        .transition(hareketiAzalt ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
                }
            }
        }
        .buttonStyle(KenarSatiriBicimi(secili: secili, ad: ad))
        .accessibilityLabel(erisimEtiketi ?? baslik)
        .accessibilityAddTraits(secili ? .isSelected : [])
    }
}

/// Rozetin ve noktanın amberi (`#F5BF4F`, iki görünümde de).
private let kenarAmber = Color(nsColor: NSColor(onaltilik: 0xF5BF4F))

/// Tuvaldeki rozet: `#F5BF4F` zemin, mürekkep (`#23302A`, iki görünümde de) 12 pt yarı kalın sayı.
private struct AmberRozet: View {
    let sayi: Int
    private static let zemin = kenarAmber
    private static let yazi = Color(nsColor: NSColor(onaltilik: 0x23302A))

    var body: some View {
        Text(verbatim: "\(sayi)")
            .font(.system(size: 12, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(Self.yazi)
            .contentTransition(.numericText(value: Double(sayi)))
            .padding(.horizontal, 8)
            .padding(.vertical, 1)
            .frame(minWidth: 22)
            .background(Self.zemin, in: Capsule())
            .accessibilityHidden(true)
    }
}

/// Bekleyen hikâyenin noktası: 8 pt amber daire, rozetin merkezinde (22 pt'lik yerinde) durur.
private struct AmberNokta: View {
    var body: some View {
        Circle()
            .fill(kenarAmber)
            .frame(width: 8, height: 8)
            .frame(width: 22)
            .accessibilityHidden(true)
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

/// Tuvaldeki köy kartı: köydeki ve uzak şehirdeki kelimelerin toplamı (Fraunces 34) ve "kelime
/// köyünde yaşıyor"; 18 pt köşe, beyaz %10 zemin (tuval).
private struct KoyToplamKarti: View {
    let toplam: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: binlik(toplam))
                .font(Tema.Yazi.baslik(34))
                .foregroundStyle(GeceRenkleri.krem)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(toplam)))
            Text("kelime köyünde yaşıyor")
                .font(.system(size: 13))
                .foregroundStyle(GeceRenkleri.soluk)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(binlik(toplam)) kelime köyünde yaşıyor"))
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
/// bir deneme kitaplığıyla açıldığını söyler. Örnek kurulamadıysa (çizimler pakette yoksa) aynı
/// yerde, alarm vermeden bunu söyler: kitaplığın neden boş olduğu anlaşılsın.
private struct KenarOrnekNotu: View {
    let kurulamadi: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: kurulamadi ? "exclamationmark.circle" : "sparkles")
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(kurulamadi ? Tema.Renk.ikincil : Tema.Renk.de)
                Text(kurulamadi ? "Örnek açılamadı" : "Örnek kitaplık")
                    .foregroundStyle(Tema.Renk.murekkep)
                    .lineLimit(1)
            }
            .font(.system(size: 13, weight: .semibold))
            Text(kurulamadi ? "Örnek çizimler bulunamadı;\nkitaplık boş açıldı."
                            : "Ağsız bir deneme: kelimelere\ntıkla, kartları gez.")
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
