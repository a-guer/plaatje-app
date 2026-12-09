#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI

@main
struct PlaatjeApp: App {
    @NSApplicationDelegateAdaptor(UygulamaTemsilcisi.self) private var temsilci
    @State private var durum: UygulamaDurumu?
    private let veriKoku: URL

    init() {
        Tema.fontlariKaydet()
        let baslatma = Baslatma.simdiki
        let kok = baslatma.etkinVeriKoku()
        // Örnek kitaplık her açılışta kendi geçici klasöründe sıfırdan kurulur (`baslat()`).
        if baslatma.ornek { try? FileManager.default.removeItem(at: kok) }
        veriKoku = kok
        if let dosya = baslatma.ayarDosyasi, !baslatma.otomatik, !baslatma.ornek {
            if case .failure(let hata) = AyarIceAktar.iceAktar(dosya) {
                FileHandle.standardError.write(Data("Plaatje: ayar içe aktarılamadı. \(hata.localizedDescription)\n".utf8))
            }
        }
        _durum = State(initialValue: try? UygulamaDurumu(
            kok: kok, ekranModu: baslatma.otomatik,
            ornek: baslatma.ornek ? UygulamaDurumu.OrnekKurulumu.kur(svgKlasoru: OrnekKlasoru.svgKlasoru()) : nil))
    }

    var body: some Scene {
        Window("Plaatje", id: "ana") {
            if let durum {
                AnaGorunum()
                    .environment(durum)
            } else {
                AcilisHatasiGorunumu(klasor: veriKoku.path)
            }
        }
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        Settings {
            AyarlarGorunumu()
                .environment(durum)
        }
        .windowResizability(.contentSize)
    }
}

@MainActor
final class UygulamaTemsilcisi: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
#endif
