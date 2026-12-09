#if os(macOS)
import AppKit
import SwiftUI

@main
struct PlaatjeApp: App {
    @NSApplicationDelegateAdaptor(UygulamaTemsilcisi.self) private var temsilci
    @State private var durum: UygulamaDurumu?
    private let veriKoku: URL

    init() {
        Tema.fontlariKaydet()
        let baslatma = Baslatma.simdiki
        let kok = baslatma.veriKoku ?? Baslatma.varsayilanVeriKoku()
        veriKoku = kok
        _durum = State(initialValue: try? UygulamaDurumu(kok: kok, ekranModu: baslatma.otomatik))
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
