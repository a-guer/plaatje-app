#if os(macOS)
import AppKit
import SwiftUI

/// Ana pencere: sıcak zemin, solda cam kenar çubuğu, sağda seçili bölüm.
struct AnaGorunum: View {
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @Environment(\.openSettings) private var ayarlariAc

    var body: some View {
        HStack(spacing: 0) {
            KenarCubugu()
                // Kelime kartı açıkken kenar çubuğu soluk ve kapalı: kart kipseldir.
                .disabled(kartAcik)
                .opacity(kartAcik ? 0.45 : 1)
                .accessibilityHidden(kartAcik)
                .animation(Tema.Hareket.uygun(hareketiAzalt), value: kartAcik)
                .padding(Self.kenarPayi)
            icerik
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Boş araç çubuğu yalnız trafik ışıklarını konumlar; içerik üstünde kenar bulanıklığı olmaz.
                .scrollEdgeEffectHidden(true, for: .top)
        }
        .background { ArkaPlan(duzen: durum.bolum.okuMu ? .oku : .kitaplik).ignoresSafeArea() }
        .background(PencereAyari())
        .ignoresSafeArea()
        .frame(minWidth: 900, minHeight: 600)
        .task {
            let b = Baslatma.simdiki
            if let klasor = b.svgOlcum, let cikti = b.cikti {
                exit(await SVGOlcum.calistir(klasor: klasor, cikti: cikti))
            }
            await durum.baslat()
            if durum.ekranModu && b.anahtarReddi { durum.anahtarErisimiYok = true }
            if let ekran = b.ekran, let cikti = b.cikti {
                await EkranGoruntusu.al(ekran, cikti: cikti, durum: durum) { ayarlariAc() }
            }
        }
    }

    private var kartAcik: Bool { durum.acikKart != nil && durum.bolum.okuMu }

    /// Kenar çubuğunun pencere kenarlarına uzaklığı (trafik ışıkları çubuğun içinde kalsın diye).
    static let kenarPayi: CGFloat = 10

    @ViewBuilder
    private var icerik: some View {
        ZStack {
            switch durum.bolum {
            case .kitaplik:
                KitaplikGorunumu()
                    .transition(gecis)
            case .oku(let id):
                OkuGorunumu(metinID: id)
                    .id(id)
                    .transition(gecis)
            }
        }
    }

    private var gecis: AnyTransition {
        hareketiAzalt ? .opacity : .opacity.combined(with: .scale(scale: 0.985))
    }
}

/// Veri klasörü açılamazsa gösterilen tasarlanmış hata ekranı.
struct AcilisHatasiGorunumu: View {
    let klasor: String

    var body: some View {
        BosDurum(simge: "externaldrive.badge.exclamationmark",
                 baslik: "Veri klasörü açılamadı",
                 aciklama: "Plaatje metinlerini ve resimlerini şu klasörde saklar:\n\(klasor)\nKlasörün yazılabilir olduğundan emin olup uygulamayı yeniden aç.") {
            Button("Çık") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.glass)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { ArkaPlan().ignoresSafeArea() }
        .ignoresSafeArea()
        .frame(minWidth: 900, minHeight: 600)
    }
}
#endif
