#if os(macOS)
import SwiftUI

/// Akış öğesinin türü, `AkisDuzeni`'ne alt görünümden iletilir.
struct AkisTuruAnahtari: LayoutValueKey {
    static let defaultValue: AkisTuru = .sozcuk
}

/// Bir resim alt görünümünün bağlı olduğu akış öğesi (sözcük) ve istenen boyutu. Resim alt
/// görünümleri akışa girmez: düzen onları sözcüğün üstüne yerleştirir.
struct AkisResmi: Equatable {
    let oge: Int
    let boyut: CGFloat
}

struct AkisResmiAnahtari: LayoutValueKey {
    static let defaultValue: AkisResmi? = nil
}

extension View {
    func akisTuru(_ tur: AkisTuru) -> some View { layoutValue(key: AkisTuruAnahtari.self, value: tur) }
    func akisResmi(oge: Int, boyut: CGFloat) -> some View {
        layoutValue(key: AkisResmiAnahtari.self, value: AkisResmi(oge: oge, boyut: boyut))
    }
}

/// Sözcükleri satırlara saran ve resimleri sözcüklerin üstüne koyan düzen (mantık
/// `okumaYerlestir`'de, sınanır).
///
/// - Satır yüksekliği sabittir (yazı × 3,2): resimli ve resimsiz satırlar aynı ritimde durur,
///   resimler satır aralığına sığar ve üst satıra değmez.
/// - Her kutu satırın dikey ortasına oturur (CSS satır yüksekliği gibi); bütün kutular aynı yazı
///   tipinde olduğundan taban çizgileri hizalıdır.
/// - Kelime konumları resimlerden bağımsızdır: çözüm gelince ya da bir çizim bitince hiçbir
///   sözcük kaymaz. Çakışan komşu resimler kıpırdar, gerekirse küçülür ya da gizlenir.
/// - Alt görünümler: önce akış öğeleri (sırayla), sonra `akisResmi` ile işaretli resimler.
struct AkisDuzeni: Layout {
    let olcu: OkumaOlculeri

    struct Onbellek {
        /// Akış öğelerinin alt görünüm sıraları (resimler hariç).
        var akisAltlari: [Int]
        var genislikler: [CGFloat]
        var yukseklikler: [CGFloat]
        var turler: [AkisTuru]
        /// Öğe sırasına göre resim boyutu (yoksa 0).
        var resimBoyutlari: [CGFloat]
        /// (alt görünüm sırası, bağlı öğe)
        var resimAltlari: [(alt: Int, oge: Int)]
        var sonGenislik: CGFloat?
        var sonYerlesim: OkumaYerlesimi?
    }

    func makeCache(subviews: Subviews) -> Onbellek {
        var c = Onbellek(akisAltlari: [], genislikler: [], yukseklikler: [], turler: [],
                         resimBoyutlari: [], resimAltlari: [])
        var resimler: [(alt: Int, resim: AkisResmi)] = []
        for (i, alt) in subviews.enumerated() {
            if let r = alt[AkisResmiAnahtari.self] {
                resimler.append((i, r))
                continue
            }
            let boyut = alt.sizeThatFits(.unspecified)
            c.akisAltlari.append(i)
            c.genislikler.append(boyut.width)
            c.yukseklikler.append(boyut.height)
            c.turler.append(alt[AkisTuruAnahtari.self])
        }
        c.resimBoyutlari = Array(repeating: 0, count: c.turler.count)
        for (alt, r) in resimler where c.resimBoyutlari.indices.contains(r.oge) {
            c.resimBoyutlari[r.oge] = r.boyut
            c.resimAltlari.append((alt, r.oge))
        }
        return c
    }

    func updateCache(_ cache: inout Onbellek, subviews: Subviews) {
        cache = makeCache(subviews: subviews)
    }

    private func yerlesim(_ genislik: CGFloat, _ cache: inout Onbellek) -> OkumaYerlesimi {
        if let g = cache.sonGenislik, g == genislik, let y = cache.sonYerlesim { return y }
        let y = okumaYerlestir(genislikler: cache.genislikler, turler: cache.turler,
                               resimler: cache.resimBoyutlari, enGenis: genislik, olcu: olcu)
        cache.sonGenislik = genislik
        cache.sonYerlesim = y
        return y
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Onbellek) -> CGSize {
        let enGenis = proposal.width ?? .infinity
        let y = yerlesim(enGenis, &cache).akis
        return CGSize(width: enGenis.isFinite ? enGenis : y.genislik, height: y.yukseklik)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Onbellek) {
        let yer = yerlesim(bounds.width, &cache)
        let y = yer.akis
        let L = olcu.satirYuksekligi
        func satirUstu(_ s: Int) -> CGFloat { y.satirUstleri.indices.contains(s) ? y.satirUstleri[s] : 0 }

        for (i, altSira) in cache.akisAltlari.enumerated() {
            let alt = subviews[altSira]
            let k = y.konumlar[i]
            let boyut = CGSize(width: cache.genislikler[i], height: cache.yukseklikler[i])
            guard k.gorunur else {
                alt.place(at: CGPoint(x: bounds.minX, y: bounds.minY + satirUstu(k.satir)), anchor: .topLeading,
                          proposal: ProposedViewSize(width: 0, height: 0))
                continue
            }
            let ust = bounds.minY + satirUstu(k.satir) + (L - boyut.height) / 2
            alt.place(at: CGPoint(x: bounds.minX + k.x, y: ust), anchor: .topLeading, proposal: ProposedViewSize(boyut))
        }

        // Resim: alt kenarı sözcüğün yazı kutusunun üstünde (`resimAltKenari`), sözcüğe ortalı + kayma.
        for (altSira, oge) in cache.resimAltlari {
            let alt = subviews[altSira]
            let k = y.konumlar[oge]
            guard let r = yer.resimler[oge], r.gorunur, k.gorunur else {
                alt.place(at: CGPoint(x: bounds.minX + k.x, y: bounds.minY + satirUstu(k.satir)), anchor: .bottom,
                          proposal: ProposedViewSize(width: 0, height: 0))
                continue
            }
            let kutuUstu = bounds.minY + satirUstu(k.satir) + (L - cache.yukseklikler[oge]) / 2
            let merkez = bounds.minX + k.x + cache.genislikler[oge] / 2 + r.kayma
            alt.place(at: CGPoint(x: merkez, y: kutuUstu + olcu.resimAltKenari), anchor: .bottom,
                      proposal: ProposedViewSize(width: r.boyut, height: r.boyut))
        }
    }
}
#endif
