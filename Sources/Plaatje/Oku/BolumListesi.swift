#if os(macOS)
import Foundation
import PlaatjeCore
import SwiftUI

/// Oku araç çubuğundaki bölüm satırının sınırları: bölüm listesi bu satırın hemen altına çapalanır (R4-17).
struct BolumListesiCapasi: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

// MARK: - Araç çubuğundaki satır

/// Başlığın altındaki "Bölüm 2 / 3 · Thuis" satırı (`bolumKonumu`): 12 pt ikincil, yanında 10 pt `chevron.down`.
/// Bir düğmedir; tıklanınca bölüm listesi açılır. Üstüne gelince ve liste açıkken mürekkebe döner, ardında
/// hafif bir kapsül belirir; basılınca içe çöker. Yazı başlıkla aynı hizada durur (kapsül sola taşar).
struct BolumSatiriDugmesi: View {
    let metin: String
    let acik: Bool
    let ac: () -> Void

    var body: some View {
        Button(action: ac) {
            HStack(spacing: 4) {
                Text(metin)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .contentTransition(.opacity)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .rotationEffect(.degrees(acik ? 180 : 0))
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(BolumSatiriBicimi(acik: acik))
        .help("Bölümler")
        .accessibilityLabel(Text(metin))
        .accessibilityHint(Text("Bölüm listesini açar"))
    }
}

private struct BolumSatiriBicimi: ButtonStyle {
    let acik: Bool

    func makeBody(configuration: Configuration) -> some View {
        BolumSatiriGovdesi(etiket: configuration.label, basili: configuration.isPressed, acik: acik)
    }
}

private struct BolumSatiriGovdesi<Etiket: View>: View {
    let etiket: Etiket
    let basili: Bool
    let acik: Bool
    @State private var uzerinde = false
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    /// Kapsülün yatay payı: yazı başlıkla hizalı kalsın diye dışarıdan aynı kadar geri çekilir (genel türde
    /// saklı `static` olamaz).
    private var pay: CGFloat { 6 }

    var body: some View {
        let vurgu = uzerinde || acik
        etiket
            .font(.system(size: 12))
            .monospacedDigit()
            .foregroundStyle(vurgu ? Tema.Renk.murekkep : Tema.Renk.ikincil)
            .padding(.horizontal, pay)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous)
                .fill(Tema.Renk.murekkep.opacity(basili ? 0.1 : (vurgu ? 0.06 : 0))))
            .contentShape(Capsule(style: .continuous))
            .scaleEffect(basili && !hareketiAzalt ? 0.97 : 1)
            .padding(.leading, -pay)
            .onHover { uzerinde = $0 }
            .animation(Tema.Hareket.dokunus, value: uzerinde)
            .animation(Tema.Hareket.dokunus, value: basili)
            .animation(Tema.Hareket.uygun(hareketiAzalt), value: acik)
    }
}

// MARK: - Katman

/// Bölüm listesinin pencere içi katmanı (R4-17, R3-7: açılır pencere değil, tek pencere görüntüsüne girer).
/// Liste bölüm satırının hemen altına çapalanır (`BolumListesiCapasi`), pencere kenarlarına 12 pt'den çok
/// yaklaşmaz. Esc ya da dışarı tıklama kapatır; ↑/↓ satırlar arasında gezer, ↩ seçer.
struct BolumListesiKatmani: View {
    let satirlar: [BolumSatiri]
    let capa: Anchor<CGRect>
    let sec: (BolumSatiri) -> Void
    let kapat: () -> Void
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @FocusState private var odakta: Bool
    /// Fareyle üstüne gelinen ya da klavyeyle seçilen satırın numarası.
    @State private var vurgulu: Int? = nil

    static let genislik: CGFloat = 320
    static let enCokYukseklik: CGFloat = 420
    static let kenarPayi: CGFloat = 12

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                // Dışarı tıklama yakalayıcısı (görünmez).
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: kapat)
                    .accessibilityHidden(true)
                let r = g[capa]
                let gen = Self.genislik
                let x = min(max(r.minX - BolumListesi.icPay, Self.kenarPayi),
                            max(g.size.width - gen - Self.kenarPayi, Self.kenarPayi))
                let y = r.maxY + 8
                let alan = max(g.size.height - y - Self.kenarPayi, BolumListesi.satirYuksekligi + 2 * BolumListesi.icPay)
                BolumListesi(satirlar: satirlar, vurgulu: $vurgulu, sec: sec)
                    .frame(width: gen, height: min(BolumListesi.yukseklik(satirlar.count), Self.enCokYukseklik, alan))
                    .offset(x: x, y: y)
                    .transition(hareketiAzalt ? .opacity
                                : .scale(scale: 0.96, anchor: .topLeading).combined(with: .opacity))
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($odakta)
        .onKeyPress(.escape) {
            kapat()
            return .handled
        }
        .onKeyPress(.downArrow) {
            gez(1)
            return .handled
        }
        .onKeyPress(.upArrow) {
            gez(-1)
            return .handled
        }
        .onKeyPress(.return) {
            guard let no = vurgulu, let s = satirlar.first(where: { $0.no == no }) else { return .ignored }
            sec(s)
            return .handled
        }
        .onAppear {
            odakta = true
            if durum.ekranModu {
                FileHandle.standardError.write(Data(("ekran: bölüm listesi pencerede, satır \(satirlar.count) "
                    + "seçili \(satirlar.first(where: \.secili)?.no ?? 0)\n").utf8))
            }
        }
        .accessibilityAction(.escape, kapat)
        .accessibilityAddTraits(.isModal)
    }

    /// Klavyeyle bir satır aşağı ya da yukarı; ilk basışta seçili bölümden başlar. Uçlarda durur.
    private func gez(_ fark: Int) {
        guard !satirlar.isEmpty else { return }
        let simdiki = vurgulu ?? satirlar.first(where: \.secili)?.no
        guard let simdiki else {
            vurgulu = fark > 0 ? satirlar.first?.no : satirlar.last?.no
            return
        }
        let i = satirlar.firstIndex { $0.no == simdiki } ?? 0
        vurgulu = satirlar[min(max(i + fark, 0), satirlar.count - 1)].no
    }
}

// MARK: - Liste

/// 320 pt cam liste; en çok 420 pt yüksek, sığmazsa kaydırmalı (açılınca seçili bölüm ortada). 40 pt satırlar:
/// solda eş aralıklı 13 pt ikincil numara, ortada 15 pt Hollandaca başlık, sağda 12 pt ikincil "s. 12".
/// Seçili satır kenar çubuğundaki gibi beyaz %85 zeminlidir.
private struct BolumListesi: View {
    let satirlar: [BolumSatiri]
    @Binding var vurgulu: Int?
    let sec: (BolumSatiri) -> Void

    static let satirYuksekligi: CGFloat = 40
    /// Satırlarla camın kenarı arası (satırın 14 pt köşesi camın 20 pt köşesiyle eş merkezli).
    static let icPay: CGFloat = 6
    private static let kose: CGFloat = Tema.Kose.satir + icPay

    static func yukseklik(_ satir: Int) -> CGFloat { CGFloat(max(satir, 1)) * satirYuksekligi + 2 * icPay }

    var body: some View {
        let sekil = RoundedRectangle(cornerRadius: Self.kose, style: .continuous)
        // Numara sütunu en uzun numaraya göre: satırlarda başlıklar aynı hizadan başlar.
        let noGenisligi = CGFloat(String(satirlar.count).count) * 8.5 + 2
        ScrollViewReader { kaydirici in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(satirlar) { s in
                        Button { sec(s) } label: {
                            satir(s, noGenisligi: noGenisligi)
                        }
                        .buttonStyle(BolumListesiSatiriBicimi(secili: s.secili, vurgulu: vurgulu == s.no))
                        .onHover { ustunde in
                            if ustunde { vurgulu = s.no } else if vurgulu == s.no { vurgulu = nil }
                        }
                        .id(s.no)
                        .accessibilityLabel(Text(verbatim: "Bölüm \(s.no), \(s.baslik), sayfa \(s.sayfa)"))
                        .accessibilityAddTraits(s.secili ? .isSelected : [])
                    }
                }
                .padding(Self.icPay)
            }
            .scrollIndicators(.automatic)
            .onAppear {
                if let secili = satirlar.first(where: \.secili) { kaydirici.scrollTo(secili.no, anchor: .center) }
            }
            .onChange(of: vurgulu) { _, yeni in
                if let yeni { kaydirici.scrollTo(yeni) }
            }
        }
        .camYuzey(sekil)
        .clipShape(sekil)
        .shadow(color: Color.black.opacity(0.16), radius: 24, y: 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Bölümler"))
    }

    private func satir(_ s: BolumSatiri, noGenisligi: CGFloat) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: "\(s.no)")
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(Tema.Renk.ikincil)
                .frame(width: noGenisligi, alignment: .trailing)
            Text(s.baslik)
                .font(.system(size: 15, weight: s.secili ? .semibold : .regular))
                .foregroundStyle(Tema.Renk.murekkep)
                .lineLimit(1)
                .truncationMode(.tail)
                .environment(\.locale, Locale(identifier: "nl_NL"))
            Spacer(minLength: 8)
            Text(verbatim: "s. \(s.sayfa)")
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(Tema.Renk.ikincil)
        }
        .padding(.horizontal, 12)
        .frame(height: Self.satirYuksekligi)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Liste satırı: seçili satır beyaz %85 zemin ve ince gölge (kenar çubuğu satırı gibi); üstüne gelinen ya da
/// klavyeyle seçilen satırda hafif ton; basılınca koyu ton ve içe çökme ("Hareketi azalt"ta yalnız ton).
private struct BolumListesiSatiriBicimi: ButtonStyle {
    let secili: Bool
    let vurgulu: Bool

    func makeBody(configuration: Configuration) -> some View {
        BolumListesiSatiri(etiket: configuration.label, basili: configuration.isPressed, secili: secili,
                           vurgulu: vurgulu)
    }
}

private struct BolumListesiSatiri<Etiket: View>: View {
    let etiket: Etiket
    let basili: Bool
    let secili: Bool
    let vurgulu: Bool
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    private let sekil = RoundedRectangle(cornerRadius: Tema.Kose.satir, style: .continuous)

    var body: some View {
        etiket
            .background {
                ZStack {
                    if secili {
                        sekil.fill(Tema.Renk.secili)
                            .shadow(color: Color.black.opacity(0.08), radius: 1.5, y: 1)
                    }
                    sekil.fill(Tema.Renk.murekkep.opacity(basili ? 0.08 : (vurgulu && !secili ? 0.045 : 0)))
                }
            }
            .contentShape(sekil)
            .scaleEffect(basili && !hareketiAzalt ? 0.985 : 1)
            .animation(Tema.Hareket.dokunus, value: vurgulu)
            .animation(Tema.Hareket.dokunus, value: basili)
    }
}
#endif
