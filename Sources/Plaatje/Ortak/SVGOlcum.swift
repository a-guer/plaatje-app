#if os(macOS)
import AppKit
import PlaatjeCore

/// `--svg-olcum <klasör> --cikti <klasör>`: yerel SVG çözmeyi (CoreSVG) WebKit'le karşılaştırır ve
/// yolları zamanlar; sonuçları `olcum.txt` ve PNG'ler olarak yazıp çıkar. Yalnız CI'da kullanılır.
@MainActor
enum SVGOlcum {
    static let nokta: CGFloat = 64
    static let piksel = 128

    static func calistir(klasor: URL, cikti: URL) async -> Int32 {
        try? FileManager.default.createDirectory(at: cikti, withIntermediateDirectories: true)
        var satirlar: [String] = []
        func yaz(_ s: String) {
            satirlar.append(s)
            FileHandle.standardError.write(Data("olcum: \(s)\n".utf8))
        }
        let saat = ContinuousClock()

        let turler = NSImage.imageTypes.filter { $0.lowercased().contains("svg") }
        yaz("NSImage.imageTypes svg: \(turler) · yerelDestek=\(SVGCizim.yerelDestek)")

        let adlar = ((try? FileManager.default.contentsOfDirectory(atPath: klasor.path)) ?? [])
            .filter { $0.hasSuffix(".svg") }.sorted()
        var dosyalar: [(String, String)] = []
        for ad in adlar {
            guard let ham = try? String(contentsOf: klasor.appendingPathComponent(ad), encoding: .utf8) else { continue }
            guard let svg = try? svgTemizle(ham) else { yaz("temizlenemedi: \(ad)"); continue }
            dosyalar.append((ad, svg))
        }
        yaz("dosya \(dosyalar.count)")
        guard !dosyalar.isEmpty else { return 3 }
        let svgler = dosyalar.map(\.1)

        // 1. Yerel çizim, dosya dosya.
        var yerel: [CGImage?] = []
        var yerelSure = Duration.zero
        for svg in svgler {
            let t = saat.now
            yerel.append(SVGCizim.yerel(svg, piksel: piksel))
            yerelSure += saat.now - t
        }

        // 2. WebKit: hepsi tek tabakada; ayrıca ilk 11'i tek tek (eski yol: hücre başına gezinme).
        let cizici = WebCizici()
        var t = saat.now
        let toplu = await cizici.ciz(svgler: svgler, nokta: nokta, piksel: piksel).map { $0?.cg }
        let topluSure = saat.now - t

        // 3. Dosya başına karşılaştırma.
        yaz("dosya | yerel | yerel boş | webkit boş | ort. fark yerel↔webkit (0-255)")
        var farklar: [Double] = []
        for (i, (ad, _)) in dosyalar.enumerated() {
            let y = yerel[i], w = toplu[i]
            var fark = "-"
            if let y, let w {
                let f = SVGCizim.ortalamaFark(y, w, piksel: piksel)
                farklar.append(f)
                fark = String(format: "%.2f", f)
            }
            yaz("\(ad) | \(y == nil ? "RED" : "ok") | \(y.map { SVGCizim.bosMu($0) ? "BOŞ" : "-" } ?? "-") | "
                + "\(w.map { SVGCizim.bosMu($0) ? "BOŞ" : "-" } ?? "YOK") | \(fark)")
        }
        if !farklar.isEmpty {
            let ort = farklar.reduce(0, +) / Double(farklar.count)
            yaz(String(format: "ortalama fark %.2f · en büyük %.2f", ort, farklar.max() ?? 0))
        }

        // 4. Tabaka doğruluğu: tek hücreli WebKit ile tabaka hücresi aynı mı?
        let ilk11 = Array(svgler.prefix(11))
        var tekler: [CGImage?] = []
        t = saat.now
        for svg in ilk11 {
            tekler.append(await cizici.ciz(svgler: [svg], nokta: nokta, piksel: piksel).first??.cg)
        }
        let tek11 = saat.now - t
        var tabakaFarki: [Double] = []
        for (i, tek) in tekler.enumerated() {
            if let tek, let w = toplu[i] { tabakaFarki.append(SVGCizim.ortalamaFark(tek, w, piksel: piksel)) }
        }
        yaz(String(format: "tabaka↔tek hücre ort. fark %.2f (n=%d)",
                   tabakaFarki.reduce(0, +) / Double(max(tabakaFarki.count, 1)), tabakaFarki.count))

        // 5. Süreler: 11 ve 36 resim.
        let otuzAlti = (0..<36).map { svgler[$0 % svgler.count] }
        let p = piksel
        func paralelYerel(_ liste: [String]) async -> Duration {
            let t0 = saat.now
            await withTaskGroup(of: Void.self) { grup in
                for svg in liste {
                    grup.addTask {
                        if let cg = SVGCizim.yerel(svg, piksel: p) { _ = SVGCizim.png(cg) }
                    }
                }
            }
            return saat.now - t0
        }
        func tabakalar(_ liste: [String]) async -> Duration {
            let t0 = saat.now
            var i = 0
            while i < liste.count {
                let parca = Array(liste[i..<min(i + SVGRasterlestirici.turBoyu, liste.count)])
                _ = await cizici.ciz(svgler: parca, nokta: nokta, piksel: piksel)
                i += parca.count
            }
            return saat.now - t0
        }
        let yerel11 = await paralelYerel(ilk11)
        let yerel36 = await paralelYerel(otuzAlti)
        let toplu11 = await tabakalar(ilk11)
        let toplu36 = await tabakalar(otuzAlti)
        t = saat.now
        for svg in otuzAlti { _ = await cizici.ciz(svgler: [svg], nokta: nokta, piksel: piksel) }
        let tek36 = saat.now - t
        let ms = CizimOlcumu.ms
        yaz("süre 11 resim: önce (WebKit tek tek) \(ms(tek11)) ms · WebKit tabaka \(ms(toplu11)) ms · yerel paralel+PNG \(ms(yerel11)) ms")
        yaz("süre 36 resim: önce (WebKit tek tek) \(ms(tek36)) ms · WebKit tabaka \(ms(toplu36)) ms · yerel paralel+PNG \(ms(yerel36)) ms")
        yaz("yerel sıralı ort \(ms(yerelSure / svgler.count)) ms/resim · tümü tek tabaka (\(svgler.count)) \(ms(topluSure)) ms")

        // 6. Görseller: tüm dosyalar iki yolla (ızgara) ve üç örnek 4x yan yana.
        let zemin = CGColor(srgbRed: 0.86, green: 0.84, blue: 0.80, alpha: 1)
        if let g = SVGCizim.izgara(yerel, hucre: piksel, sutun: 6, zemin: zemin) {
            SVGCizim.kaydet(g, cikti.appendingPathComponent("tumu-yerel.png"))
        }
        if let g = SVGCizim.izgara(toplu, hucre: piksel, sutun: 6, zemin: zemin) {
            SVGCizim.kaydet(g, cikti.appendingPathComponent("tumu-webkit.png"))
        }
        let ornekAdlari = ["ozellik.svg", "opbellen.svg", "regenjas.svg"]
        var yanYana: [CGImage?] = []
        for ad in ornekAdlari {
            guard let svg = dosyalar.first(where: { $0.0 == ad })?.1 else { continue }
            let y4 = SVGCizim.yerel(svg, piksel: 4 * piksel / 2)
            let w4 = await cizici.ciz(svgler: [svg], nokta: 2 * nokta, piksel: 4 * piksel / 2).first??.cg
            let kok = ad.replacingOccurrences(of: ".svg", with: "")
            if let y4 { SVGCizim.kaydet(y4, cikti.appendingPathComponent("ornek-\(kok)-yerel.png")) }
            if let w4 { SVGCizim.kaydet(w4, cikti.appendingPathComponent("ornek-\(kok)-webkit.png")) }
            yanYana.append(y4)
            yanYana.append(w4)
        }
        if let g = SVGCizim.izgara(yanYana, hucre: 2 * piksel, sutun: 2, bosluk: 12, zemin: zemin) {
            SVGCizim.kaydet(g, cikti.appendingPathComponent("yan-yana.png"))
        }
        yaz("sıra (ızgaralar, soldan sağa): \(dosyalar.map(\.0).joined(separator: " "))")
        yaz("yan-yana.png satırları (sol yerel, sağ WebKit): \(ornekAdlari.joined(separator: ", "))")

        try? satirlar.joined(separator: "\n").write(to: cikti.appendingPathComponent("olcum.txt"),
                                                    atomically: true, encoding: .utf8)
        cizici.kapat()
        return 0
    }
}
#endif
