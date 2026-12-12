#if os(macOS)
import PlaatjeCore
import SwiftUI

/// Oku araç çubuğundaki Kolaylaştır (K5): mod kapalıyken "Kolaylaştır" cam kapsülü (tuvaldeki
/// `Main.dc.html`), açıkken 40 pt cam kapsül içinde iki parçalı "Asıl | Kolay" seçimi. "Asıl"a basmak modu
/// kapatır; kolay sayfa hazırlanırken "Kolay" parçasında küçük bir gösterge döner. ⌘K "Okuma" menüsündedir.
struct KolayDenetimi: View {
    /// Metin kolay sürümde mi (`Metin.kolayGorunum`).
    let acik: Bool
    /// Gösterilen sayfanın kolay sürümü hazırlanıyor.
    let hazirlaniyor: Bool
    /// `true`: Kolay, `false`: Asıl.
    let degistir: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    static let yukseklik: CGFloat = 40

    var body: some View {
        ZStack {
            if acik {
                SurumSecimi(kolay: true, asilYuzde: nil, kolayYuzde: nil, hazirlaniyor: hazirlaniyor,
                            bicim: .arac, sec: degistir)
                    .frame(height: Self.yukseklik)
                    .glassEffect(.regular, in: Capsule())
                    .transition(.opacity)
            } else {
                kolaylastirDugmesi
                    .transition(.opacity)
            }
        }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: acik)
    }

    /// Mod kapalı: Dinle ile aynı ölçüde cam kapsül.
    private var kolaylastirDugmesi: some View {
        Button { degistir(true) } label: {
            Label("Kolaylaştır", systemImage: "line.3.horizontal.decrease")
                .font(.system(size: 13, weight: .medium))
                // Dar çubukta da tek satır: okurken Dinle genişleyince "Kolaylaştı/r" diye kırılıyordu (tas-3).
                .lineLimit(1)
                .fixedSize()
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Tema.Renk.murekkep)
                .padding(.horizontal, 14)
                .frame(height: Self.yukseklik)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Capsule())
        .help("Sayfayı bildiğin kelimelerle yeniden yaz · ⌘K")
        .accessibilityLabel(Text("Kolaylaştır"))
    }
}

// MARK: - Asıl / Kolay seçimi

/// İki parçalı "Asıl | Kolay" seçimi: Oku araç çubuğunda (cam kapsülün içinde, yüzdesiz) ve Kitaplık
/// kartında ("Asıl · %71 / Kolay · %88", tuvaldeki `Kitaplik.dc.html`). Etiketler `surumEtiketi`'nden.
/// Seçili parça beyaz (%90), yarı kalın ve hafif gölgeli; seçim değişince parçalar arasında kayar
/// ("Hareketi azalt"ta solar).
struct SurumSecimi: View {
    enum Bicim {
        /// Araç çubuğu: kapsül parçalar, doğal genişlik.
        case arac
        /// Kitaplık kartı: 4 pt iç boşluk, 16 pt köşe, mürekkep %6 zemin; parçalar eşit genişlikte.
        case kart
    }

    /// Seçili sürüm: `true` Kolay.
    let kolay: Bool
    let asilYuzde: Int?
    let kolayYuzde: Int?
    /// "Kolay" parçasında küçük gösterge.
    let hazirlaniyor: Bool
    let bicim: Bicim
    let sec: (Bool) -> Void
    @Namespace private var alan
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    /// Açık kurucu: özel `@Namespace` kendiliğinden kurulan üye kurucusunu daraltmasın.
    init(kolay: Bool, asilYuzde: Int?, kolayYuzde: Int?, hazirlaniyor: Bool, bicim: Bicim,
         sec: @escaping (Bool) -> Void) {
        self.kolay = kolay; self.asilYuzde = asilYuzde; self.kolayYuzde = kolayYuzde
        self.hazirlaniyor = hazirlaniyor; self.bicim = bicim; self.sec = sec
    }

    var body: some View {
        HStack(spacing: bicim == .kart ? 4 : 2) {
            parca(kolay: false, yuzde: asilYuzde)
            parca(kolay: true, yuzde: kolayYuzde)
        }
        .padding(4)
        .background {
            if bicim == .kart {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Tema.Renk.murekkep.opacity(0.06))
            }
        }
        .animation(hareketiAzalt ? Tema.Hareket.solma : Tema.Hareket.yay, value: kolay)
        .animation(Tema.Hareket.solma, value: hazirlaniyor)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Metin sürümü"))
    }

    private func parca(kolay surum: Bool, yuzde: Int?) -> some View {
        SurumParcasi(etiket: surumEtiketi(kolay: surum, yuzde: yuzde), secili: surum == kolay,
                     hazirlaniyor: surum && hazirlaniyor, bicim: bicim, alan: alan,
                     hareketiAzalt: hareketiAzalt, sec: { if surum != kolay { sec(surum) } })
    }
}

private struct SurumParcasi: View {
    let etiket: (metin: String, erisim: String)
    let secili: Bool
    let hazirlaniyor: Bool
    let bicim: SurumSecimi.Bicim
    let alan: Namespace.ID
    let hareketiAzalt: Bool
    let sec: () -> Void
    @State private var uzerinde = false

    private var sekil: AnyShape {
        bicim == .kart ? AnyShape(RoundedRectangle(cornerRadius: 12, style: .continuous)) : AnyShape(Capsule())
    }

    var body: some View {
        Button(action: sec) {
            HStack(spacing: 6) {
                if hazirlaniyor {
                    ProgressView()
                        .controlSize(.mini)
                        .transition(.opacity)
                        .accessibilityHidden(true)
                }
                Text(etiket.metin)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .font(.system(size: 13, weight: secili ? .semibold : .medium))
            .foregroundStyle(secili ? Tema.Renk.murekkep : Tema.Renk.ikincil)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, bicim == .kart ? 6 : 0)
            .frame(maxWidth: bicim == .kart ? .infinity : nil, maxHeight: bicim == .arac ? .infinity : nil)
            .background {
                if secili {
                    sekil.fill(Tema.Renk.seciliParca)
                        .shadow(color: Color.black.opacity(0.12), radius: 3, y: 1)
                        // "Hareketi azalt"ta parçaların kendi kimliği: seçim kaymaz, solar.
                        .matchedGeometryEffect(id: hareketiAzalt ? "secili-\(etiket.metin)" : "secili", in: alan)
                } else if uzerinde {
                    sekil.fill(Tema.Renk.murekkep.opacity(0.05))
                        .transition(.opacity)
                }
            }
            .contentShape(sekil)
        }
        .buttonStyle(ParcaBasmaBicimi())
        .onHover { u in withAnimation(Tema.Hareket.dokunus) { uzerinde = u } }
        .accessibilityLabel(Text(etiket.erisim))
        .accessibilityAddTraits(secili ? .isSelected : [])
    }
}

/// Basılınca parça hafifçe solar (seçili parça da; basış hissedilsin).
private struct ParcaBasmaBicimi: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(Tema.Hareket.dokunus, value: configuration.isPressed)
    }
}
#endif
