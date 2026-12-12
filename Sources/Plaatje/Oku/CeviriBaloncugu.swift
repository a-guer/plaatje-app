#if os(macOS)
import Accessibility
import PlaatjeCore
import SwiftUI

/// Çeviri baloncuğunun çapalandığı sözcüğün (sağ tıklanan) sınırları.
struct CeviriCapasi: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Açık çevirinin cümlesindeki sözcük ve noktalamaların sınırları (cümle vurgusu tek katmanda çizilir).
struct CumleVurgusuCapalari: PreferenceKey {
    static var defaultValue: [Anchor<CGRect>] { [] }
    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
        value.append(contentsOf: nextValue())
    }
}

/// Sözcüğün sağ tık menüsü (yalnız sözcükte, kart kapalıyken).
struct SozcukMenusu {
    let cevir: () -> Void
    let dinle: () -> Void
}

/// Çeviri baloncuğu açıkken cümle vurgusunu taşıyan akış öğeleri (öğe sırası): `aralik` içindeki sözcükler
/// ve cümlenin noktalaması. Noktalama öğesinin belirteci, önündeki sözcüğünkinin bir sonrasıdır (önünde
/// sözcük yoksa sonrakinin bir öncesi). Cümleyi bitiren belirteçte boşluktan sonra gelen noktalama
/// (`". „"`daki açılan tırnak) sonraki cümleye aittir: o cümle açıkken vurgulanır, bu cümlede değil.
func cumleVurgusu(_ ogeler: [AkisOgesi], parcalar: [OkumaParcasi], aralik: ClosedRange<Int>) -> Set<Int> {
    func belirtec(_ o: AkisOgesi) -> Int? {
        guard o.tur == .sozcuk, let p = o.parca, parcalar.indices.contains(p) else { return nil }
        return parcalar[p].id
    }
    var sonrakiSozcuk = [Int?](repeating: nil, count: ogeler.count)
    var sonraki: Int? = nil
    for i in ogeler.indices.reversed() {
        sonrakiSozcuk[i] = sonraki
        if let b = belirtec(ogeler[i]) { sonraki = b }
    }
    var sonuc: Set<Int> = []
    var onceki: Int? = nil
    var bosluktanSonra = false
    for (i, o) in ogeler.enumerated() {
        switch o.tur {
        case .sozcuk:
            guard let b = belirtec(o) else { continue }
            if aralik.contains(b) { sonuc.insert(i) }
            onceki = b
            bosluktanSonra = false
        case .bosluk, .yapisikBosluk, .paragraf:
            bosluktanSonra = true
        case .noktalama:
            guard let b = onceki.map({ $0 + 1 }) ?? sonrakiSozcuk[i].map({ $0 - 1 }) else { continue }
            let icinde = aralik.contains(b) && !(b == aralik.upperBound && bosluktanSonra)
            let acilis = b == aralik.lowerBound - 1 && bosluktanSonra
            if icinde || acilis { sonuc.insert(i) }
        }
    }
    return sonuc
}

/// Cümle vurgusu: her sözcük ve noktalamanın arkasında de renginde 6 pt köşeli kutu (okunan sözcük vurgusuyla
/// aynı kutu). Kutular tek bir katmanda birleşip %8 saydamlıkla çizilir: üst üste binen kenarlar koyulaşmaz.
/// Görünürlük sayfadan gelir (`gorunur`, solmayla değişir): baloncuk kapanınca cümle aralığı solma bitene dek
/// tutulur, vurgu yerinde söner.
struct CumleVurgusu: View {
    let capalar: [Anchor<CGRect>]
    let gorunur: Bool

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                ForEach(Array(capalar.enumerated()), id: \.offset) { _, capa in
                    let r = g[capa]
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Tema.Renk.de)
                        .frame(width: r.width + 6, height: r.height + OkumaOlculeri.vurguUstPayi + 1)
                        .offset(x: r.minX - 3, y: r.minY - OkumaOlculeri.vurguUstPayi)
                }
            }
        }
        .compositingGroup()
        .opacity(gorunur && !capalar.isEmpty ? 0.08 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Çeviri baloncuğunun pencere içi katmanı (Plan 1 baloncuğunun çapa düzeni): tıklanan sözcüğün satırının
/// altında; altta yer yoksa üstünde, iki yanda da yoksa geniş olan yanda ve görünür alana sıkıştırılmış.
/// Araç çubuğunun altına ve pencere kenarlarına 12 pt'den çok yaklaşmaz. Yalnız baloncuğun kendisi tıklama
/// alır (metin seçilebilir, kapatma ve not düğmeleri).
///
/// Kapanış ve cümle değişimi yerinde söner: her baloncuk kendi çapa dikdörtgenini düzen değeri olarak taşır
/// (çıkan görünüm son değeriyle çizilir); son çapa ayrıca `sonHedef`te tutulur.
///
/// VoiceOver: baloncuk açılınca odak ona taşınır, okuma sırasında sayfanın önüne gelir; durum (geliyor, çeviri,
/// sakin not) duyurulur.
struct CeviriKatmani: View {
    let capa: Anchor<CGRect>?
    let ceviri: AcikCeviri?
    /// Baloncuğun üst kenarının inemeyeceği yer (araç çubuğunun altı).
    let ustSinir: CGFloat
    let kapat: () -> Void
    let yenidenDene: () -> Void
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    /// Son bilinen çapa: çıkan baloncuğun düzen değeri yoksa onunla yerleşir (merkeze sıçramaz).
    @State private var sonHedef: CGRect? = nil
    @AccessibilityFocusState private var baloncukOdakta: Bool
    /// Açık baloncuğun son durumu (gecikmeli ilk duyuru güncel durumu okusun).
    @State private var sonDurum: AcikCeviri.Durum? = nil
    /// İlk duyuru yapıldı: sonraki durum değişiklikleri hemen duyurulur.
    @State private var duyuruYapildi = false

    var body: some View {
        GeometryReader { g in
            let hedef = capa.map { g[$0] }
            CapaYerlesimi(ustSinir: ustSinir, yedekHedef: sonHedef).callAsFunction {
                if let ceviri, let hedef {
                    CeviriBaloncugu(ceviri: ceviri,
                                    enGenis: min(CeviriBaloncugu.enGenis, max(g.size.width - 24, 280)),
                                    kapat: kapat, yenidenDene: yenidenDene)
                        .accessibilityFocused($baloncukOdakta)
                        // Okuma sırasında sayfanın sözcüklerinden önce (açık geçici katman).
                        .accessibilitySortPriority(1)
                        .layoutValue(key: CapaHedefi.self, value: hedef)
                        .transition(hareketiAzalt ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
                        .id(ceviri.parca)
                        .onAppear {
                            if Baslatma.simdiki.ekranModu {
                                FileHandle.standardError.write(Data("ekran: çeviri baloncuğu çizildi \(ceviri.parca)\n".utf8))
                            }
                        }
                }
            }
            .onChange(of: hedef, initial: true) { _, yeni in
                if let yeni, yeni != sonHedef { sonHedef = yeni }
            }
        }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: ceviri)
        .accessibilitySortPriority(1)
        .onChange(of: ceviri?.durum, initial: true) { _, yeni in
            sonDurum = yeni
            if duyuruYapildi, let yeni { Self.duyur(yeni) }
        }
        // VoiceOver sırası: önce odak baloncuğa geçer (kısa "Cümle çevirisi"), ardından güncel durum duyurulur;
        // duyuru odak okumasıyla kesilmesin. Sonraki durum değişiklikleri (çeviri geldi, not) hemen duyurulur.
        .task(id: ceviri?.parca) {
            duyuruYapildi = false
            guard ceviri != nil else { return }
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            baloncukOdakta = true
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, let durum = sonDurum else { return }
            Self.duyur(durum)
            duyuruYapildi = true
        }
    }

    /// VoiceOver duyurusu: yüklenirken "Çeviri geliyor", gelince çevirinin kendisi, hatada sakin not.
    private static func duyur(_ durum: AcikCeviri.Durum) {
        let metin: String
        switch durum {
        case .yukleniyor: metin = "Çeviri geliyor"
        case .hazir(let ceviri): metin = ceviri
        case .not(let n): metin = n.metin
        }
        AccessibilityNotification.Announcement(AttributedString(metin)).post()
    }
}

/// Baloncuğun bağlı olduğu sözcüğün dikdörtgeni (katmanın koordinatlarında).
private struct CapaHedefi: LayoutValueKey {
    static let defaultValue: CGRect? = nil
}

/// Her alt görünümü (baloncuk) kendi doğal boyutunda, kendi hedef dikdörtgeninin altına koyar; altta yer yoksa
/// üstüne, iki yanda da yoksa geniş olan yana, görünür alana sıkıştırarak. Kendisi verilen alanın tamamını
/// kaplar. Konum ölçüm durumu tutmadan, yerleşim adımında hesaplanır.
private struct CapaYerlesimi: Layout {
    let ustSinir: CGFloat
    /// Alt görünümün hedefi yoksa (olmamalı) son bilinen çapa; o da yoksa görünür alanın üstü.
    let yedekHedef: CGRect?
    /// Pencere kenarı payı ve sözcükle baloncuk arası.
    static let kenar: CGFloat = 12
    static let aralik: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let kenar = Self.kenar, aralik = Self.aralik
        for s in subviews {
            let boyut = s.sizeThatFits(.unspecified)
            let hedef = s[CapaHedefi.self] ?? yedekHedef
                ?? CGRect(x: bounds.width / 2, y: ustSinir - aralik, width: 0, height: 0)
            let x = min(max(hedef.midX - boyut.width / 2, kenar), max(bounds.width - boyut.width - kenar, kenar))
            let ust = ustSinir, alt = bounds.height - kenar
            let altta = hedef.maxY + aralik
            let ustte = hedef.minY - aralik - boyut.height
            var y: CGFloat
            if altta + boyut.height <= alt {
                y = altta
            } else if ustte >= ust {
                y = ustte
            } else {
                // İki yana da sığmıyor: geniş yan; görünür alana sıkıştırılır (sığmazsa üst kenara).
                y = alt - hedef.maxY >= hedef.minY - ust ? altta : ustte
            }
            // Sözcük araç çubuğunun altına ya da görünür alanın dışına kaydıysa baloncuk kenarda bekler.
            y = max(min(y, alt - boyut.height), ust)
            s.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), anchor: .topLeading,
                    proposal: ProposedViewSize(boyut))
        }
    }
}

/// Sağ tıkla "Cümleyi çevir" denen cümlenin cam baloncuğu (K6): üstte "Çeviri" ve kapatma düğmesi, altında
/// Hollandaca cümle (Newsreader italik) ve Türkçe çevirisi (seçilebilir). Yüklenirken kartın parıltılı
/// iskeleti, hata durumunda çekirdeğin sakin notu (`SakinNotlar.ceviri`) ve düğmesi.
struct CeviriBaloncugu: View {
    let ceviri: AcikCeviri
    /// Dış genişliğin üst sınırı (pencere darsa daha az).
    let enGenis: CGFloat
    let kapat: () -> Void
    let yenidenDene: () -> Void

    static let enGenis: CGFloat = 520
    static let icBosluk: CGFloat = 16

    var body: some View {
        IcerikGenisligi(enGenis: enGenis - 2 * Self.icBosluk, enAz: 260).callAsFunction {
            VStack(alignment: .leading, spacing: 0) {
                ustSatir
                Text(ceviri.cumle)
                    .font(Tema.Yazi.okuma(15, italik: true))
                    .foregroundStyle(Tema.Renk.ikincil)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.locale, Locale(identifier: "nl_NL"))
                    .padding(.top, 10)
                Rectangle()
                    .fill(Tema.Renk.ayirici)
                    .frame(height: 0.5)
                    .padding(.vertical, 12)
                    .accessibilityHidden(true)
                icerik
                    .animation(Tema.Hareket.solma, value: ceviri.durum)
            }
        }
        .padding(Self.icBosluk)
        .camYuzey(RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous))
        .shadow(color: Color.black.opacity(0.16), radius: 24, y: 12)
        .onKeyPress(.escape) {
            kapat()
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Cümle çevirisi"))
        .accessibilityAction(.escape, kapat)
    }

    private var ustSatir: some View {
        HStack(spacing: 6) {
            Label("Çeviri", systemImage: "translate")
                .labelStyle(.titleAndIcon)
                .font(.system(size: 12, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Tema.Renk.ikincil)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            KapatmaDugmesi(kapat: kapat)
        }
    }

    @ViewBuilder
    private var icerik: some View {
        switch ceviri.durum {
        case .yukleniyor:
            VStack(alignment: .leading, spacing: 9) {
                iskeletCizgisi(oran: 0.92)
                iskeletCizgisi(oran: 0.58)
            }
            .parilti()
            .transition(.opacity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Çeviri geliyor"))
        case .hazir(let metin):
            Text(metin)
                .font(.system(size: 17))
                .foregroundStyle(Tema.Renk.murekkep)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .transition(.opacity)
        case .not(let n):
            SakinNotSatiri(not: n, sarilir: true, yenidenDene: yenidenDene)
                .font(.system(size: 13.5, weight: .medium))
                .transition(.opacity)
        }
    }

    /// Kartın iskelet çizgisi: 17 pt satırda 13 pt yüksek kapsül; genişlik içeriğin oranı.
    private func iskeletCizgisi(oran: CGFloat) -> some View {
        GeometryReader { g in
            Capsule()
                .fill(Tema.Renk.murekkep.opacity(0.08))
                .frame(width: g.size.width * oran, height: 13)
                .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: 20)
    }
}

/// Sakin not satırı (kâğıttaki şerit ve çeviri baloncuğu ortak): simge, metin ve (varsa) eylem bağlantısı.
/// Kendiliğinden geçecek ya da eylemsiz not sakin renkte; kullanıcıdan bir şey isteyen vurgulu. Metin ve
/// düğme etiketi çekirdekten (`SakinNot`, R3-25). Yazı tipi çağırandan.
struct SakinNotSatiri: View {
    let not: SakinNot
    /// Dar yerde metin satıra sarılır (baloncuk); şeritte tek satır.
    var sarilir = false
    let yenidenDene: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: not.simge)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(not.kendiligindenYeniden || not.eylem == .yok ? Tema.Renk.soluk : Tema.Renk.het)
                .accessibilityHidden(true)
            Text(not.metin)
                .foregroundStyle(Tema.Renk.ikincil)
                .fixedSize(horizontal: false, vertical: sarilir)
            if let dugme = not.dugme {
                Text("·").foregroundStyle(Tema.Renk.soluk).accessibilityHidden(true)
                switch not.eylem {
                case .ayarlar:
                    SettingsLink { Text(dugme) }
                        .buttonStyle(.link)
                        .foregroundStyle(Tema.Renk.de)
                        .fontWeight(.semibold)
                case .yenidenDene, .yok:
                    Button(dugme, action: yenidenDene)
                        .buttonStyle(.link)
                        .foregroundStyle(Tema.Renk.de)
                        .fontWeight(.semibold)
                }
            }
        }
    }
}

/// Baloncuğun sağ üstündeki kapatma düğmesi: çerçevesiz, üstüne gelince yumuşak daire.
private struct KapatmaDugmesi: View {
    let kapat: () -> Void
    @State private var ustunde = false

    var body: some View {
        Button(action: kapat) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(ustunde ? Tema.Renk.murekkep : Tema.Renk.soluk)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Tema.Renk.murekkep.opacity(ustunde ? 0.08 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.borderless)
        .onHover { ustunde = $0 }
        .animation(Tema.Hareket.dokunus, value: ustunde)
        .help("Çeviriyi kapat · Esc")
        .accessibilityLabel(Text("Çeviriyi kapat"))
    }
}

/// Baloncuk içeriğinin genişliği: içeriğin tek satırlık doğal genişliği, en az `enAz`, en çok `enGenis`
/// (ve önerilen genişlik). Uzun cümle bu genişlikte sarılır; kısa cümlede baloncuk dar kalır.
private struct IcerikGenisligi: Layout {
    let enGenis: CGFloat
    let enAz: CGFloat

    private func genislik(_ oneri: ProposedViewSize, _ alt: Subviews) -> CGFloat {
        let ust = min(enGenis, oneri.width ?? .infinity)
        let dogal = alt.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        return max(min(dogal, ust), min(enAz, ust))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = genislik(proposal, subviews)
        let h = subviews.map { $0.sizeThatFits(ProposedViewSize(width: w, height: nil)).height }.max() ?? 0
        return CGSize(width: w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for s in subviews {
            s.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}
#endif
