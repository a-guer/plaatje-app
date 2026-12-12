#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI
import UniformTypeIdentifiers

/// Ayarlar'ın Veri sekmesi (K2, K10): bütün veri tek bir `.plaatje` dosyasına dışa aktarılır ya da bir yedekten
/// geri yüklenir. Geri yükleme önce dosyayı okuyup bütünüyle doğrular, sonra pencere içi cam onay katmanını açar
/// (K11, R3-7: açılır pencere değil, tek pencere görüntüsüne girer). Onaylanınca yedek kökün yanına hazırlanır ve
/// Plaatje yeniden açılır; takas yeni süreçte, bu süreç çıktıktan sonra yapılır. Hatalar satır içi sakin nottur.
/// Örnek kitaplıkta düğmeler kapalıdır ve not durur; ekran modunda tasarım etkindir, düğmeler bir şey yapmaz
/// (R3-26). Dosya menüsünün isteği (`veriIstegi`) akışı buradan başlatır.
struct VeriSekmesi: View {
    @Environment(UygulamaDurumu.self) private var durum: UygulamaDurumu?
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    /// `.plaatje`: paketin `UTExportedTypeDeclarations`'ında bildirilen tür (JSON'a uyar).
    static let yedekTuru = UTType(exportedAs: "app.plaatje.yedek", conformingTo: .json)
    /// Onay katmanı açıkken sekmenin en az yüksekliği (katman ve çevresindeki pay sığsın).
    static let onayYuksekligi: CGFloat = 300

    private enum DisaAktarmaDurumu: Equatable {
        case bos, hazirlaniyor, kaydedildi(URL), hata(String)
    }

    private enum GeriYuklemeDurumu: Equatable {
        case bos, okunuyor, hata(String)
    }

    @State private var disaAktarma: DisaAktarmaDurumu = .bos
    @State private var geriYukleme: GeriYuklemeDurumu = .bos
    @State private var onaylaniyor = false

    private var ornekModu: Bool { durum?.ornekModu ?? false }
    private var ekranModu: Bool { durum?.ekranModu ?? false }
    /// Örnek kitaplıkta kapalı (R3-26). Onayın ekran görüntüsü özetini örnek verinin yedeğinden alır ama gerçek
    /// akıştaki gibi etkin tasarımla çizilir.
    private var kapali: Bool {
        durum == nil || (ornekModu && !(ekranModu && Baslatma.simdiki.ekran == .ayarlarGeriYukleOnay))
    }

    var body: some View {
        let onay = durum?.geriYuklemeOnayi
        Form {
            if kapali && ornekModu { OrnekNotu() }
            Section {
                Text("Bütün metinler, kelimeler, resimler ve öğrenme geçmişi tek bir dosyaya yazılır. "
                     + "Bağlantı anahtarı yedeğe girmez.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                disaAktarmaSatiri
                geriYuklemeSatiri
                if kapali && ornekModu {
                    Label(ornekKitaplikNotu, systemImage: "lock")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Veri")
            }
        }
        .disabled(onay != nil)
        .accessibilityHidden(onay != nil)
        .ayarSekmesi(enAz: onay != nil ? Self.onayYuksekligi : 0)
        .overlay {
            if let onay {
                GeriYuklemeOnayKatmani(ozet: onay, calisiyor: onaylaniyor, vazgec: vazgec, onayla: onayla)
                    .transition(.opacity)
            }
        }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: onay)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: disaAktarma)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: geriYukleme)
        // Sekme ya da Ayarlar kapanınca onay bırakılır: okunan yedek (512 MB'a dek) bellekte kalmaz.
        .onDisappear {
            guard let durum, !durum.ekranModu, !onaylaniyor else { return }
            durum.geriYuklemeOnayindanVazgec()
        }
        .onChange(of: durum?.veriIstegi, initial: true) { _, istek in
            guard let istek, let durum else { return }
            durum.veriIstegi = nil
            switch istek {
            case .disaAktar: disaAktar()
            case .geriYukle: geriYukle()
            }
        }
    }

    // MARK: Satırlar

    private var disaAktarmaSatiri: some View {
        let calisiyor = disaAktarma == .hazirlaniyor
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button(action: disaAktar) { DugmeEtiketi(yedekDugmesi(.disaAktar, calisiyor: calisiyor)) }
                    .buttonStyle(.glass)
                    .disabled(kapali || calisiyor)
                    .help(kapali ? ornekKitaplikNotu : "Bütün veriyi tek bir .plaatje dosyasına kaydet")
                Spacer(minLength: 8)
            }
            switch disaAktarma {
            case .kaydedildi(let url):
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle")
                        .foregroundStyle(.secondary)
                    Text("Yedek kaydedildi")
                    Text(verbatim: "·")
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                    Button("Finder'da göster") { finderdaGoster(url) }
                        .buttonStyle(.link)
                }
                .font(.system(size: 12.5))
                .transition(.opacity)
            case .hata(let not):
                NotSatiri(simge: "exclamationmark.triangle.fill", metin: not, uyari: true)
                    .transition(.opacity)
            case .bos, .hazirlaniyor:
                EmptyView()
            }
        }
        .padding(.vertical, 2)
    }

    private var geriYuklemeSatiri: some View {
        let calisiyor = geriYukleme == .okunuyor
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button(action: geriYukle) { DugmeEtiketi(yedekDugmesi(.geriYukle, calisiyor: calisiyor)) }
                    .buttonStyle(.glass)
                    .disabled(kapali || calisiyor)
                    .help(kapali ? ornekKitaplikNotu : "Bir .plaatje yedeğini seç; yüklemeden önce özetini gösterir")
                Spacer(minLength: 8)
            }
            if case .hata(let not) = geriYukleme {
                NotSatiri(simge: "exclamationmark.triangle.fill", metin: not, uyari: true)
                    .transition(.opacity)
            } else if durum?.yenidenAcilamadi == true {
                NotSatiri(simge: "info.circle", metin: geriYuklemeYenidenAcNotu, uyari: false)
                    .transition(.opacity)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: Akışlar

    private func disaAktar() {
        // Onay katmanı açıkken (ör. Dosya menüsünden) dışa aktarma başlamaz.
        guard let durum, !kapali, !durum.ekranModu, disaAktarma != .hazirlaniyor, durum.geriYuklemeOnayi == nil
        else { return }
        let panel = NSSavePanel()
        panel.title = "Yedeği dışa aktar"
        panel.prompt = "Kaydet"
        panel.nameFieldStringValue = YedekAlma.dosyaAdi(Date(), takvim: .current)
        panel.allowedContentTypes = [Self.yedekTuru]
        panel.canCreateDirectories = true
        Task {
            guard let hedef = await Self.goster(panel) else { return }
            disaAktarma = .hazirlaniyor
            do throws(YedekHatasi) {
                try await durum.yedegiDisaAktar(hedef)
                disaAktarma = .kaydedildi(hedef)
            } catch {
                disaAktarma = .hata(yedekNotu(error))
            }
        }
    }

    private func geriYukle() {
        guard let durum, !kapali, !durum.ekranModu, geriYukleme != .okunuyor, durum.geriYuklemeOnayi == nil
        else { return }
        let panel = NSOpenPanel()
        panel.title = "Yedekten geri yükle"
        panel.prompt = "Seç"
        panel.allowedContentTypes = [Self.yedekTuru, .json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        Task {
            guard let kaynak = await Self.goster(panel) else { return }
            geriYukleme = .okunuyor
            do throws(YedekHatasi) {
                _ = try await durum.yedegiHazirla(kaynak)
                geriYukleme = .bos
            } catch {
                geriYukleme = .hata(yedekNotu(error))
            }
        }
    }

    private func vazgec() {
        guard let durum, !durum.ekranModu, !onaylaniyor else { return }
        durum.geriYuklemeOnayindanVazgec()
    }

    /// Hazırlık düşerse katman kapanır ve satır içi not çıkar; not hiçbir şey vaat etmez (N6).
    private func onayla() {
        guard let durum, !durum.ekranModu, !onaylaniyor else { return }
        onaylaniyor = true
        Task {
            do throws(YedekHatasi) {
                try await durum.geriYuklemeyiOnayla()
            } catch {
                geriYukleme = .hata(geriYuklemeHazirlikNotu(error, oncekiBekliyor: durum.bekleyenGeriYuklemeVar))
            }
            onaylaniyor = false
        }
    }

    private func finderdaGoster(_ url: URL) {
        guard !ekranModu else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Paneli Ayarlar penceresine bağlı sayfa olarak açar (pencere yoksa ayrı pencere); seçilen adres ya da nil.
    private static func goster(_ panel: NSSavePanel) async -> URL? {
        let yanit: NSApplication.ModalResponse
        if let pencere = NSApp.keyWindow {
            yanit = await withCheckedContinuation { (devam: CheckedContinuation<NSApplication.ModalResponse, Never>) in
                panel.beginSheetModal(for: pencere) { devam.resume(returning: $0) }
            }
        } else {
            yanit = panel.runModal()
        }
        return yanit == .OK ? panel.url : nil
    }
}

/// Düğme etiketi: simgeli ad ya da (iş sürerken) küçük ilerleme ve ad.
private struct DugmeEtiketi: View {
    let ad: String
    let simge: String?

    init(_ d: (ad: String, simge: String?)) {
        ad = d.ad
        simge = d.simge
    }

    var body: some View {
        if let simge {
            Label(ad, systemImage: simge)
        } else {
            HStack(spacing: 7) {
                ProgressView()
                    .controlSize(.small)
                Text(ad)
            }
        }
    }
}

/// Satır içi sakin not (hata penceresi yok).
private struct NotSatiri: View {
    let simge: String
    let metin: String
    let uyari: Bool

    var body: some View {
        Label {
            Text(metin)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: simge)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(uyari ? Color.orange : Color.secondary)
        }
        .font(.system(size: 12.5))
        .foregroundStyle(.secondary)
    }
}

/// Geri yükleme onayı (K11): Ayarlar penceresinin içinde, sekmeyi karartan cam katman; 440 pt, 26 pt köşe.
/// "Vazgeç" Esc ile, "Yükle ve yeniden aç" ↩ ile. Katman açıkken arkadaki form kapalıdır.
private struct GeriYuklemeOnayKatmani: View {
    let ozet: YedekOzeti
    let calisiyor: Bool
    let vazgec: () -> Void
    let onayla: () -> Void
    @Environment(\.colorScheme) private var renkDuzeni
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    static let genislik: CGFloat = 440

    var body: some View {
        ZStack {
            // Karartma: arkadaki sekmeye tıklanmaz.
            Color.black.opacity(renkDuzeni == .dark ? 0.34 : 0.16)
                .contentShape(Rectangle())
                .onTapGesture {}
                .accessibilityHidden(true)
            kart
                .transition(hareketiAzalt ? .opacity : .scale(scale: 0.97).combined(with: .opacity))
        }
    }

    private var kart: some View {
        let dugme = yedekDugmesi(.onayla, calisiyor: calisiyor)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Bu yedek yüklensin mi?")
                .font(Tema.Yazi.baslik(24))
                .foregroundStyle(Tema.Renk.murekkep)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: yedekOzetiMetni(ozet, takvim: .current))
                .font(.system(size: 13))
                .foregroundStyle(Tema.Renk.ikincil)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Text("Şimdiki verinin tam bir kopyası önce güvenlik yedeği olarak saklanır; istersen ona geri "
                 + "dönebilirsin. Yükleme için Plaatje yeniden açılır.")
                .font(.system(size: 13))
                .foregroundStyle(Tema.Renk.ikincil)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
            HStack(spacing: 10) {
                Spacer(minLength: 0)
                Button("Vazgeç", action: vazgec)
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .keyboardShortcut(.cancelAction)
                    .disabled(calisiyor)
                Button(action: onayla) {
                    HStack(spacing: 7) {
                        if calisiyor {
                            ProgressView()
                                .controlSize(.small)
                        }
                        Text(dugme.ad)
                            .font(.system(size: 13, weight: .semibold))
                    }
                }
                .buttonStyle(.glassProminent)
                .tint(Tema.Renk.dugme)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(calisiyor)
            }
            .padding(.top, 22)
        }
        .padding(24)
        .frame(width: Self.genislik, alignment: .leading)
        .camYuzey(RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous))
        .shadow(color: Color.black.opacity(0.18), radius: 28, y: 14)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, vazgec)
    }
}
#endif
