#if os(macOS)
import PlaatjeCore
import SwiftUI

/// Ayarlar'ın Öğrenme sekmesi: tarama özeti ve "Taramayı yeniden yap" (R2-18: durum `bekliyor` olur,
/// İlk açılış hemen gelir; kayıtlar silinmez). Örnek ve ekran modunda, liste yokken ya da defter
/// kapalıyken düğme kapalı.
struct OgrenmeSekmesi: View {
    @Environment(UygulamaDurumu.self) private var durum: UygulamaDurumu?
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @Environment(\.openWindow) private var pencereAc
    @Environment(\.dismiss) private var kapat

    private var ornekModu: Bool { durum?.ornekModu ?? false }

    var body: some View {
        let taramaDurumu = durum?.taramaDurumu ?? .bekliyor
        let acik = durum?.taramaYenilenebilirMi ?? false
        return Form {
            if ornekModu { OrnekNotu() }
            Section {
                HStack(spacing: 10) {
                    Text(verbatim: taramaOzetMetni(durum?.anlik.tarama, durum: taramaDurumu, tarih: Self.tarihMetni))
                        .monospacedDigit()
                        .contentTransition(.opacity)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Taramayı yeniden yap", action: taramayiYenidenAc)
                        .buttonStyle(.glass)
                        .disabled(!acik)
                        .help(ornekModu
                              ? "Örnek kitaplıkta öğrenme ayarları salt okunur"
                              : "Kelime taramasını şimdi yeniden aç; öğrendiklerin silinmez")
                }
                .frame(minHeight: 30)
                .animation(Tema.Hareket.uygun(hareketiAzalt), value: taramaDurumu)
            } header: {
                Text("Öğrenme")
            } footer: {
                Text("Sıklık listesi: Hermit Dave, FrequencyWords (OpenSubtitles 2018), CC BY-SA 4.0 · süzgeç: OpenTaal")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .ayarSekmesi()
    }

    /// İlk açılış ana pencerede gelir: ana pencere öne alınır ve Ayarlar kapanır (yoksa tarama Ayarlar'ın
    /// arkasında açılır, kullanıcı bir şey olmadı sanır).
    private func taramayiYenidenAc() {
        guard let durum, durum.taramaYenilenebilirMi else { return }
        durum.taramayiYenidenAc()
        pencereAc(id: PlaatjeApp.anaPencere)
        kapat()
    }

    private static func tarihMetni(_ tarih: Date) -> String {
        tarih.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "tr_TR")))
    }
}
#endif
