#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI

/// `--ekran <bolum> --cikti <png> [--koyu] [--yazi <pt>]` (bölüm `kart…` ise kelime kartı okuyucunun üstünde): bölümü 1280×800 pencerede (istenirse koyu görünümde) gösterir,
/// camın ve kapak resimlerinin oturması için bekler,
/// pencereyi PNG'ye yazar ve çıkar. Gerçek Liquid Glass için pencere sunucusundan `screencapture -l`
/// ile alınır; olmazsa görünümün kendi önbellek çizimine düşer.
@MainActor
enum EkranGoruntusu {
    static func al(_ bolum: Baslatma.EkranBolumu, cikti: URL, durum: UygulamaDurumu,
                   ayarlariAc: () -> Void) async {
        NSApplication.shared.setActivationPolicy(.regular)
        if Baslatma.simdiki.koyu { NSApplication.shared.appearance = NSAppearance(named: .darkAqua) }
        NSApplication.shared.activate()
        // Gerçek imleç pencerenin üstünde kalmasın: cam düğmeler fareye doğru esner (üstüne gelme
        // durumu) ve görüntüye karışır. İmleç ana ekranın sağ kenarının ortasına alınır.
        if let ekran = NSScreen.main?.frame {
            CGWarpMouseCursorPosition(CGPoint(x: ekran.maxX - 2, y: ekran.height / 2))
        }
        durum.bolum = .kitaplik
        if bolum.okuMu, let ilk = durum.metinler.first {
            // Örnek verinin en yeni metni (sayfa çözümü ve resimlerle). Kenar çubuğundaki oturum
            // kutusu tuvaldeki üç kelimeyle dolu gösterilir.
            durum.bolum = .oku(ilk.id)
            // Yalnız bellekte: ekran modu örnek veriye yazmaz.
            if let s = Baslatma.simdiki.sayfa, ilk.sayfalar.indices.contains(s) { durum.metinler[0].sonSayfa = s }
            durum.oturumKelimeleri = ["fiets", "regenjas", "krijt"]
                .map { KelimeAnahtari(lemma: $0, anlamNo: 1) }
                .filter { durum.kelimeler[$0]?.guncelCizim != nil }
            let yazi = Baslatma.simdiki.yazi ?? OkumaOlculeri.varsayilan
            let o = Tema.okumaOlcusu(yazi)
            let olcu = OkumaOlculeri(yazi: yazi, kutu: o.kutu)
            FileHandle.standardError.write(Data(("ekran: oku yazı \(yazi) kutu \(o.kutu) boşluk \(o.bosluk) "
                + "satır \(olcu.satirYuksekligi) resim \(olcu.resim()) üst satıra pay \(olcu.ustSatiraPay(resim: olcu.resim()))\n").utf8))
        }
        if let kelime = bolum.kartKelimesi { karti(kelime, durum: durum) }
        let ana = anaPencere()
        if let ana {
            ana.setContentSize(bolum.pencereBoyutu)
            ana.center()
            ana.makeKeyAndOrderFront(nil)
        }
        if bolum == .ayarlar { ayarlariAc() }
        let uzun = bolum.uzunPencere ? uzunPencere(durum: durum, boyut: bolum.pencereBoyutu) : nil
        // Etkin pencere: düğmeler (ör. "Okumaya dön") etkin pencere renkleriyle çizilsin.
        if let uzun {
            uzun.makeKeyAndOrderFront(nil)
            uzun.makeMain()
            NSApplication.shared.activate()
        }
        let ekran = NSScreen.main?.frame ?? .zero
        FileHandle.standardError.write(Data(("ekran: ekran \(Int(ekran.width))×\(Int(ekran.height)) pencere "
            + "\(Int((uzun ?? ana)?.frame.width ?? 0))×\(Int((uzun ?? ana)?.frame.height ?? 0))\n").utf8))
        // Görünümler yerleşsin ve resim isteklerini versin; sonra rasterleştirici boşalana kadar
        // (en çok 10 sn) beklenir, son olarak belirme animasyonu ve cam otursun.
        let saat = ContinuousClock()
        let t0 = saat.now
        try? await Task.sleep(for: .milliseconds(1200))
        let bosaldi = await SVGRasterlestirici.ortak.bostaBekle(enFazla: .seconds(10))
        let hazir = saat.now - t0
        try? await Task.sleep(for: .milliseconds(700))
        let r = SVGRasterlestirici.ortak
        FileHandle.standardError.write(Data(("ekran: resimler \(bosaldi ? "hazır" : "ZAMAN AŞIMI") "
            + "\(CizimOlcumu.ms(hazir)) ms (yöntem \(r.yontem.rawValue)) · \(r.olcum.ozet)\n").utf8))

        let hedef: NSWindow? = bolum == .ayarlar
            ? NSApplication.shared.windows.first { $0.isVisible && $0 !== ana && $0.canBecomeKey }
            : uzun ?? ana
        var tamam = false
        if let hedef {
            try? FileManager.default.createDirectory(at: cikti.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            tamam = await sistemle(hedef, cikti)
            if !tamam { tamam = onbellekle(hedef, cikti) }
        }
        let ileti = tamam ? "ekran: \(bolum.rawValue) -> \(cikti.path)\n" : "ekran: \(bolum.rawValue) alınamadı\n"
        FileHandle.standardError.write(Data(ileti.utf8))
        exit(tamam ? 0 : 3)
    }

    /// Kelime kartını okuyucunun üstünde açar; zorlanan durum yalnız bellekte kurulur (diske yazılmaz,
    /// servise gidilmez).
    private static func karti(_ lemma: String, durum: UygulamaDurumu) {
        let a = KelimeAnahtari(lemma: lemma, anlamNo: 1)
        guard var kayit = durum.kelimeler[a] else {
            FileHandle.standardError.write(Data("ekran: kart \(lemma) örnek veride yok\n".utf8))
            return
        }
        let zorlama = Baslatma.simdiki.kartZorlamasi
        let isi = kayit.kart.map { CizimIsi.kelime(a, anlam: $0.anlam) }
        switch zorlama {
        case .gecikmeli:
            // İskeletle açılır; içerik az sonra gelir (gerçek akıştaki gibi), kart üstten sabit kalmalı.
            let tam = kayit
            kayit.kart = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(900))
                durum.kelimeler[a] = tam
                FileHandle.standardError.write(Data("ekran: kart \(lemma) içerik geldi\n".utf8))
            }
        case .iskelet, .hata:
            // Yeni kelime: içerik ve resim henüz yok (hatada içerik alınamadı).
            kayit.kart = nil
            kayit.cizimler = []
        case .ciziliyor:
            kayit.cizimler = []
            if let isi { durum.cizimDurumlari[isi] = .ciziliyor }
        case .cizilemedi:
            kayit.cizimler = []
            if let isi { durum.cizimDurumlari[isi] = .cizilemedi }
        case .yarin:
            kayit.cizimler = []
            if let isi { durum.cizimDurumlari[isi] = .yarin }
        case nil:
            break
        }
        durum.kelimeler[a] = kayit
        durum.kartGoster(a, tur: kayit.tur)
        if zorlama == .hata { durum.kartHatasi = .baglanti }
        let parca = kayit.kart?.parcalar.count ?? 0
        FileHandle.standardError.write(Data(("ekran: kart \(lemma) zorlama \(zorlama.map { "\($0)" } ?? "yok") "
            + "parça \(parca) resim \(kayit.guncelCizim?.dosya ?? "yok")\n").utf8))
    }

    /// `kart-uzun`: CI ekranı 1280×800 pencereyi almıyor (677 pt). Okuyucu ve kart, ekranla
    /// sınırlanmayan çerçevesiz 1280×900 pencerede: tuvaldeki tam ölçüler (280 / 58 / 64) görünür.
    private static func uzunPencere(durum: UygulamaDurumu, boyut: NSSize) -> NSWindow? {
        guard case .oku(let id) = durum.bolum else { return nil }
        let p = CerceveSizPencere(contentRect: NSRect(origin: .zero, size: boyut), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
        let kok = OkuGorunumu(metinID: id)
            .environment(durum)
            .frame(width: boyut.width, height: boyut.height)
            .background { ArkaPlan(duzen: .oku).ignoresSafeArea() }
        let barindiran = NSHostingView(rootView: kok)
        barindiran.sizingOptions = []
        p.contentView = barindiran
        p.isReleasedWhenClosed = false
        let ekran = NSScreen.main?.visibleFrame ?? .zero
        p.setFrame(NSRect(x: ekran.minX, y: ekran.maxY - boyut.height, width: boyut.width, height: boyut.height),
                   display: true)
        return p
    }

    private final class CerceveSizPencere: NSWindow {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { true }
        // Ekrandan taşabilir: çerçeve ekrana sığdırılmaz.
        override func constrainFrameRect(_ r: NSRect, to screen: NSScreen?) -> NSRect { r }
    }

    private static func anaPencere() -> NSWindow? {
        NSApplication.shared.windows.first { $0.isVisible && $0.canBecomeMain }
            ?? NSApplication.shared.windows.first
    }

    /// Pencere sunucusundan, gölgesiz (`-o`), sessiz (`-x`).
    private static func sistemle(_ pencere: NSWindow, _ cikti: URL) async -> Bool {
        try? FileManager.default.removeItem(at: cikti)
        let surec = Process()
        surec.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        surec.arguments = ["-l", String(pencere.windowNumber), "-o", "-x", cikti.path]
        let bitti: Int32? = await withCheckedContinuation { devam in
            surec.terminationHandler = { s in devam.resume(returning: s.terminationStatus) }
            do { try surec.run() } catch {
                surec.terminationHandler = nil
                devam.resume(returning: nil)
            }
        }
        guard bitti == 0,
              let nitelik = try? FileManager.default.attributesOfItem(atPath: cikti.path),
              let boyut = nitelik[.size] as? NSNumber, boyut.intValue > 10_000 else { return false }
        return true
    }

    private static func onbellekle(_ pencere: NSWindow, _ cikti: URL) -> Bool {
        guard let gorunum = pencere.contentView,
              let temsil = gorunum.bitmapImageRepForCachingDisplay(in: gorunum.bounds) else { return false }
        gorunum.cacheDisplay(in: gorunum.bounds, to: temsil)
        guard let veri = temsil.representation(using: .png, properties: [:]) else { return false }
        return (try? veri.write(to: cikti)) != nil
    }
}
#endif
