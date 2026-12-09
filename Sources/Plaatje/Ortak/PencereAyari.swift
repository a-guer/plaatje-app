#if os(macOS)
import AppKit
import SwiftUI

/// Ana pencereye boş, saydam bir birleşik araç çubuğu ekler. Böylece başlık alanı yükselir ve
/// trafik ışıkları cam kenar çubuğunun içine, tuvaldeki gibi üst-sol köşeden içeri oturur.
/// Başlık ve araç çubuğu arka planı görünmez; içerik pencerenin tepesine uzanır.
struct PencereAyari: NSViewRepresentable {
    func makeNSView(context: Context) -> Gorunum { Gorunum() }
    func updateNSView(_ nsView: Gorunum, context: Context) { nsView.uygula() }

    final class Gorunum: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            uygula()
        }

        func uygula() {
            guard let pencere = window else { return }
            if pencere.toolbar == nil {
                pencere.toolbar = NSToolbar(identifier: "app.plaatje.ana")
            }
            pencere.toolbarStyle = .unified
            pencere.titleVisibility = .hidden
            pencere.titlebarAppearsTransparent = true
            pencere.styleMask.insert(.fullSizeContentView)
        }
    }
}
#endif
