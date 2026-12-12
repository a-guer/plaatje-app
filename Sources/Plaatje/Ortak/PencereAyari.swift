#if os(macOS)
import AppKit
import SwiftUI

/// Ana pencereye boş, saydam bir birleşik araç çubuğu ekler. Böylece başlık alanı yükselir ve
/// trafik ışıkları cam kenar çubuğunun içine, tuvaldeki gibi üst-sol köşeden içeri oturur.
/// Başlık ve araç çubuğu arka planı görünmez; içerik pencerenin tepesine uzanır.
///
/// Tam ekranda araç çubuğu gizlenir (`tamEkranaGeciyor`/`tamEkrandanCikti`): macOS tam ekranda
/// araç çubuğunu pencereden ayırıp saydam olmayan ayrı bir şerit olarak sürekli gösterir. İçerik
/// güvenli alanı yok saydığı için bu boş şerit başlığı ve kenar çubuğunun tepesini örtüyordu.
/// Tam ekranda trafik ışıkları yoktur; araç çubuğunun tek işi olan konumlama gereksizdir.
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
                pencere.toolbar = NSToolbar(identifier: PencereAyari.aracCubuguKimligi)
            }
            pencere.toolbarStyle = .unified
            pencere.titleVisibility = .hidden
            pencere.titlebarAppearsTransparent = true
            pencere.styleMask.insert(.fullSizeContentView)
            pencere.toolbar?.isVisible = !pencere.styleMask.contains(.fullScreen)
        }
    }

    static let aracCubuguKimligi = "app.plaatje.ana"

    /// Tam ekran geçişi başlarken (stil maskesinde henüz `.fullScreen` yokken) araç çubuğunu gizler.
    @MainActor static func tamEkranaGeciyor(_ bildirim: Notification) {
        guard let pencere = bildirim.object as? NSWindow,
              pencere.toolbar?.identifier == aracCubuguKimligi else { return }
        pencere.toolbar?.isVisible = false
    }

    /// Tam ekrandan çıkınca araç çubuğunu geri getirir (trafik ışıkları yine kenar çubuğunun içinde).
    @MainActor static func tamEkrandanCikti(_ bildirim: Notification) {
        guard let pencere = bildirim.object as? NSWindow,
              pencere.toolbar?.identifier == aracCubuguKimligi else { return }
        pencere.toolbar?.isVisible = true
    }
}
#endif
