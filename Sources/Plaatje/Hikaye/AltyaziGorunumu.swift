#if os(macOS)
import PlaatjeCore
import SwiftUI

/// Bir karenin altyazısı (tuval): Newsreader 18, Plan 1'in `AkisDuzeni`'yle. Altyazıdaki kelimeler kendi küçük
/// resimlerini (28 pt, `ResimDestegi.hikaye`) Oku'daki gibi sözcüğün üstünde taşır; ayrık parçacık noktalı alt çizgi
/// taşır. Dinle'nin okuduğu sözcük Plan 3'ün Oku vurgusunu alır. Etkileşim yoktur.
///
/// Türkçe varsayılan olarak görünmez: "Türkçesini göster" açıkken altında 15 pt italik Türkçe, yay ile yukarıdan
/// 6 pt kayarak gelir ("Hareketi azalt"ta solma). VoiceOver etiketi hücrededir (`HikayeGorunumu`).
struct AltyaziGorunumu: View {
    /// Bu karenin parçaları (`altyaziParcalari`); kimlikler bütün altyazının belirteç sırasıdır.
    let parcalar: [OkumaParcasi]
    let tr: String
    let turkce: Bool
    /// Dinle'nin okuduğu belirteç (`dinleme.okunan`).
    let okunan: Int?
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    static let yazi: CGFloat = 18
    /// Tuvaldeki `line-height: 48px` (Oku'nun yazı × 3,2'si 58 ederdi). 28 pt resim, `bindirme` ile üst satırın
    /// yazı kutusundan yine ayrı kalır (`ustSatiraPay` ≥ 0).
    static let satir: CGFloat = 48
    /// Tuvaldeki `padding-top: 4px`: ilk satırın resmi karenin alt kenarına değmez.
    static let ustBosluk: CGFloat = 4

    static func olcu(kutu: CGFloat) -> OkumaOlculeri { OkumaOlculeri(yazi: yazi, kutu: kutu, satir: satir) }

    var body: some View {
        let o = Tema.okumaOlcusu(Self.yazi)
        let olcu = Self.olcu(kutu: o.kutu)
        let ogeler = akisOgeleri(parcalar)
        let resimliler = ogeler.indices.compactMap { i -> (oge: Int, parca: OkumaParcasi, boyut: CGFloat)? in
            guard let p = ogeler[i].parca, parcalar.indices.contains(p),
                  let b = SozcukGorunumu.resimBoyutu(parcalar[p], olcu) else { return nil }
            return (i, parcalar[p], b)
        }
        VStack(alignment: .leading, spacing: 2) {
            AkisDuzeni(olcu: olcu) {
                ForEach(Array(ogeler.enumerated()), id: \.offset) { _, oge in
                    ogeGorunumu(oge, bosluk: o.bosluk)
                        .akisTuru(oge.tur)
                }
                // Resimler akıştan sonra: düzen onları sözcüklerin üstüne koyar, kelimeleri itmez.
                ForEach(resimliler, id: \.parca.id) { r in
                    AltyaziResmi(parca: r.parca)
                        .akisResmi(oge: r.oge, boyut: r.boyut)
                        .transition(hareketiAzalt ? .opacity
                                    : .scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                }
            }
            .environment(\.locale, Locale(identifier: "nl_NL"))
            .padding(.top, Self.ustBosluk)

            if turkce {
                Text(tr)
                    .font(.system(size: 15).italic())
                    .foregroundStyle(Tema.Renk.ikincil)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(hareketiAzalt ? .opacity : .offset(y: -6).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: turkce)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func ogeGorunumu(_ oge: AkisOgesi, bosluk: CGFloat) -> some View {
        switch oge.tur {
        case .sozcuk:
            if let i = oge.parca, parcalar.indices.contains(i) {
                AltyaziSozcugu(parca: parcalar[i], okunuyor: okunan == parcalar[i].id)
            } else {
                // Her öğe tam bir alt görünüm olmalı (düzen öğe sırasına göre resim bağlar).
                Color.clear.frame(width: 0, height: 0)
            }
        case .noktalama:
            Text(oge.metin)
                .font(Tema.Yazi.okuma(Self.yazi))
                .foregroundStyle(Tema.Renk.murekkep)
                .lineLimit(1)
                .fixedSize()
        case .bosluk, .yapisikBosluk:
            Color.clear.frame(width: bosluk, height: 1)
        case .paragraf:
            Color.clear.frame(width: 0, height: 0)
        }
    }
}

/// Altyazıdaki sözcük: okunurken Oku'nun vurgusu (`OkunanVurgusu`), ayrık parçacıkta 2 pt noktalı alt çizgi
/// (tuvaldeki `#8A938D`, `Tema.Renk.notr`).
private struct AltyaziSozcugu: View {
    let parca: OkumaParcasi
    let okunuyor: Bool

    var body: some View {
        Text(parca.metin)
            .font(Tema.Yazi.okuma(AltyaziGorunumu.yazi))
            .foregroundStyle(Tema.Renk.murekkep)
            .lineLimit(1)
            .fixedSize()
            .overlay(alignment: .bottom) {
                if parca.ayrikParcacik {
                    NoktaliCizgi()
                        .stroke(Tema.Renk.notr, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0, 4.5]))
                        .frame(height: 2)
                        .padding(.horizontal, 2)
                        .offset(y: 1)
                }
            }
            .background { OkunanVurgusu(gorunur: okunuyor) }
    }
}

/// Sözcüğün üstündeki yuvarlak resim (Oku'nun `SozcukResmi`'si gibi, etkileşimsiz): `AkisDuzeni` boyutunu önerir;
/// çakışmada küçülebilir, sıfır önerilirse gizlidir.
private struct AltyaziResmi: View {
    let parca: OkumaParcasi
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        GeometryReader { g in
            let boyut = g.size.width.rounded()
            if boyut >= 8 {
                SVGResmi(parca.resim, boyut: boyut, yerTutucu: false)
            }
        }
        .opacity(parca.resimSaydamligi)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: parca.resimSaydamligi)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
#endif
