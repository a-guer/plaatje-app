#if os(macOS)
import PlaatjeCore
import SwiftUI

/// Açık baloncuğun bağlı olduğu sözcüğün sınırları (Oku ekranı baloncuğu bunun üstüne koyar).
struct BaloncukCapasi: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Sesli okunan sözcüğün sınırları (Oku ekranı otomatik kaydırmayı buna göre yapar) ve kaydırma hedefi.
struct OkunanCapasi: PreferenceKey {
    /// Okunan sözcüğün arkasındaki işaretin kimliği (`ScrollViewReader.scrollTo`). Resimlerin `Int`
    /// kimlikleriyle karışmasın diye ayrı bir dize.
    static let kimlik = "okunan-sozcuk"
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Metindeki bir sözcük. Çözülmüş sözcük bir düğmedir: tıklayınca kartı açılır, fareyle üstüne
/// gelince yumuşak bir vurgu ve el imleci görünür; resimli sözcükte 0,6 sn beklenince cam baloncuk
/// açılır (baloncuğu Oku ekranı çizer). Sağ tık menüsü "Cümleyi çevir" ve "Buradan dinle" der.
///
/// Resim bu görünümün parçası değildir (`SozcukResmi`, düzen yerleştirir): sözcük ve satır resim
/// gelmeden önce de sonra da aynı yerdedir.
struct SozcukGorunumu: View {
    let parca: OkumaParcasi
    let olcu: OkumaOlculeri
    /// VoiceOver etiketi (sondaki noktalama dahil).
    let etiket: String
    /// Fare sözcükte ya da resminde (sayfanın durumu).
    let etkin: Bool
    let baloncukAcik: Bool
    /// Sesli okunan sözcük: arkasında de renginde yumuşak vurgu.
    let okunuyor: Bool
    /// Fare olayları buraya gider; durum sayfadan gelir.
    let fare: OkumaFaresi
    let tikla: () -> Void
    /// Çeviri baloncuğu bu sözcüğe çapalı.
    var ceviriCapasi = false
    /// Sözcük açık çevirinin cümlesinde: cümle vurgusu (sayfa tek katmanda çizer) bu sözcüğü kapsar.
    var cumlede = false
    /// Sağ tık menüsü; nil: menü yok (kart açık).
    var menu: SozcukMenusu? = nil

    static func resimBoyutu(_ parca: OkumaParcasi, _ olcu: OkumaOlculeri) -> CGFloat? {
        parca.resim == nil ? nil : olcu.resim(parca.resimBoyutu ?? 44)
    }

    var body: some View {
        // Çözüm gelmeden de her sözcük tıklanır (kart yüzey biçiminden açılır).
        Group {
            if parca.kartAnahtari == nil {
                yazi.accessibilityLabel(Text(etiket))
            } else {
                dugme
            }
        }
        .background { OkunanVurgusu(gorunur: okunuyor) }
        .anchorPreference(key: OkunanCapasi.self, value: .bounds) { okunuyor ? $0 : nil }
        .anchorPreference(key: CeviriCapasi.self, value: .bounds) { ceviriCapasi ? $0 : nil }
        .anchorPreference(key: CumleVurgusuCapalari.self, value: .bounds) { cumlede ? [$0] : [] }
        // Menü yalnız sözcükte; boş içerik menüyü kapatır.
        .contextMenu {
            if let menu, parca.kelimeMi {
                Button(action: menu.cevir) { Label("Cümleyi çevir", systemImage: "translate") }
                Button(action: menu.dinle) { Label("Buradan dinle", systemImage: "speaker.wave.2") }
            }
        }
        // VoiceOver: aynı iki eylem sözcüğün eylemleri arasında.
        .accessibilityActions {
            if let menu, parca.kelimeMi {
                Button("Cümleyi çevir", action: menu.cevir)
                Button("Buradan dinle", action: menu.dinle)
            }
        }
    }

    private var yazi: some View {
        Text(parca.metin)
            .font(Tema.Yazi.okuma(olcu.yazi))
            .foregroundStyle(Tema.Renk.murekkep)
            .lineLimit(1)
            .fixedSize()
    }

    private var dugme: some View {
        Button {
            fare.tiklandi(parca.id)
            tikla()
        } label: {
            yazi
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    if parca.ayrikParcacik {
                        NoktaliCizgi()
                            .stroke(Tema.Renk.notr, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0, 4.5]))
                            .frame(height: 2)
                            .padding(.horizontal, 2)
                            .offset(y: 1)
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(SozcukDugmesi(vurgu: SozcukGorunumu.vurguRengi(parca), etkin: etkin || baloncukAcik))
        .onHover { fare.sozcuk(parca.id, $0, resimli: parca.resim != nil) }
        .pointerStyle(.link)
        .anchorPreference(key: BaloncukCapasi.self, value: .bounds) { baloncukAcik ? $0 : nil }
        .accessibilityLabel(Text(etiket))
        .accessibilityHint(Text(parca.resim == nil ? "" : "resimli kelime"))
    }

    static func vurguRengi(_ parca: OkumaParcasi) -> Color {
        switch parca.artikel {
        case .de: Tema.Renk.de
        case .het: Tema.Renk.het
        case nil: Tema.Renk.murekkep
        }
    }
}

/// Sesli okunan sözcüğün vurgusu: de renginde %14 (koyuda %24) dolgu, 6 pt köşe, yatayda 3 pt taşar
/// (fare vurgusuyla aynı kutu). Yay ile gelir ve gider (`response 0.18`); "Hareketi azalt"ta animasyonsuz.
/// Okunan sözcükte kaydırma hedefi işaretini de taşır. Hikâye altyazısı da aynı vurguyu kullanır.
struct OkunanVurgusu: View {
    let gorunur: Bool
    @Environment(\.colorScheme) private var renkDuzeni
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Tema.Renk.de.opacity(renkDuzeni == .dark ? 0.24 : 0.14))
            .padding(.horizontal, -3)
            .padding(.top, -OkumaOlculeri.vurguUstPayi)
            .padding(.bottom, -1)
            .opacity(gorunur ? 1 : 0)
            .animation(hareketiAzalt ? nil : Animation.spring(response: 0.18), value: gorunur)
            .overlay {
                if gorunur { Color.clear.id(OkunanCapasi.kimlik) }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Sözcüğün üstündeki yuvarlak resim. `AkisDuzeni` yerleştirir ve boyutunu önerir (çakışmada
/// küçülebilir; sıfır önerilirse gizlidir). Tıklama ve fare sözcükle aynıdır; tek tıklama hedefi.
/// Saydamlık kelimenin durumundan (`resimSaydamligi`, K2: oturan kelimede 0,55); değişim yay ile,
/// "Hareketi azalt"ta solma.
struct SozcukResmi: View {
    let parca: OkumaParcasi
    let fare: OkumaFaresi
    let tikla: () -> Void
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        GeometryReader { g in
            let boyut = g.size.width.rounded()
            if boyut >= 8 {
                SVGResmi(parca.resim, boyut: boyut, yerTutucu: false)
                    .contentShape(Circle())
                    .onHover { fare.resim(parca.id, $0) }
                    .onTapGesture {
                        fare.tiklandi(parca.id)
                        tikla()
                    }
                    .pointerStyle(.link)
            }
        }
        .opacity(parca.resimSaydamligi)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: parca.resimSaydamligi)
        .accessibilityHidden(true)
    }
}

/// Sözcük düğmesi: tuvaldeki yumuşak vurgu (artikel renginde %10, köşe 6), basılınca koyulaşır.
/// Vurgu yazı kutusunun 4 pt üstünden başlar ve 3 pt yanlara taşar; düzeni etkilemez.
private struct SozcukDugmesi: ButtonStyle {
    let vurgu: Color
    let etkin: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(vurgu.opacity(configuration.isPressed ? 0.18 : (etkin ? 0.10 : 0)))
                    .padding(.horizontal, -3)
                    .padding(.top, -OkumaOlculeri.vurguUstPayi)
                    .padding(.bottom, -1)
            }
            .animation(Tema.Hareket.dokunus, value: etkin)
            .animation(Tema.Hareket.dokunus, value: configuration.isPressed)
    }
}

/// Ayrık parçacığın altındaki noktalı çizgi: dikdörtgenin ortasından geçen yatay çizgi (Oku ve Hikâye altyazısı).
struct NoktaliCizgi: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 1, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.midY))
        return p
    }
}

/// Resimli sözcüğün üstünde 0,6 sn beklenince açılan cam baloncuk (tuvaldeki baloncuk; Kart'la
/// uyumlu): 150 pt resim, artikel renginde 4 pt halka, Hollandaca sözcük ve "Hatırladın mı?".
/// Türkçe anlam yoktur.
struct BaloncukGorunumu: View {
    let parca: OkumaParcasi

    static let genislik: CGFloat = 188
    /// Yerleşim kararı için tahmini yükseklik (resim + halka + iki satır + iç boşluk).
    static let tahminiYukseklik: CGFloat = 256

    private var halka: Color {
        switch parca.artikel {
        case .de: Tema.Renk.de
        case .het: Tema.Renk.het
        case nil: Tema.Renk.notr
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            SVGResmi(parca.resim, boyut: 150, cerceve: false)
                .padding(4)
                .background(Circle().fill(halka))
                .shadow(color: halka.opacity(0.22), radius: 10, y: 6)
            VStack(spacing: 3) {
                baslik
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .environment(\.locale, Locale(identifier: "nl_NL"))
                // Dar baloncukta iki dengeli satır (tek satıra sığmaz; kendiliğinden bölünse
                // ikinci satırda yalnız iki sözcük kalırdı).
                Text("Hatırladın mı?\nTıkla, kart açılsın.")
                    .font(.system(size: 12))
                    .foregroundStyle(Tema.Renk.soluk)
                    .multilineTextAlignment(.center)
                    .lineSpacing(1)
                    .fixedSize()
            }
        }
        .padding(.top, 15)
        .padding(.horizontal, 12)
        .padding(.bottom, 14)
        .frame(width: Self.genislik)
        .camYuzey(RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous))
        .shadow(color: Color.black.opacity(0.16), radius: 24, y: 12)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var baslik: some View {
        let lemma = parca.anahtar?.lemma ?? parca.metin
        if let artikel = parca.artikel {
            Text("\(Text(artikel.rawValue).font(Tema.Yazi.baslik(19, agirlik: 500, italik: true)).foregroundStyle(halka)) \(Text(lemma).font(Tema.Yazi.baslik(19, agirlik: 600)).foregroundStyle(Tema.Renk.murekkep))")
        } else {
            Text(lemma)
                .font(Tema.Yazi.baslik(19, agirlik: 600))
                .foregroundStyle(Tema.Renk.murekkep)
        }
    }
}
#endif
