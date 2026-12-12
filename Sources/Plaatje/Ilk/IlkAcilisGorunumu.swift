#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI

/// İlk açılış (tuvaldeki `Ilk.dc.html`): solda cam panelde ~40 kelimelik tarama, sağda soru ve
/// düğmeler; "Bitti"den sonra sağ taraf yay ile sonuca döner ("Aslında yaklaşık N kelime biliyorsun",
/// sayı 0'dan sayarak gelir). Kenar çubuğu yoktur; açık ve koyu kâğıt temasıyla çizilir. Değişen
/// bütün metinler çekirdekten (`taramaBasligi`, `taramaSonucMetni`, `binlik`, `taramaResimleri`).
struct IlkAcilisGorunumu: View {
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    /// "Bitti" ya da "atla" deftere yazılırken düğmeler kapalı (çift tıklama iki kez yazmasın).
    @State private var isleniyor = false

    var body: some View {
        GeometryReader { g in
            ScrollView {
                HStack(alignment: .center, spacing: 40) {
                    TaramaPaneli(sonucta: durum.taramaSonucu != nil)
                        .frame(maxWidth: .infinity)
                    sagSutun
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: 1180)
                .padding(.horizontal, 32)
                .padding(.vertical, 48)
                .frame(maxWidth: .infinity, minHeight: g.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollEdgeEffectHidden(true, for: .top)
        }
        .background { IlkZemini().ignoresSafeArea() }
    }

    // MARK: Sağ sütun

    @ViewBuilder
    private var sagSutun: some View {
        ZStack(alignment: .leading) {
            if let sonuc = durum.taramaSonucu {
                SonucSutunu(metin: taramaSonucMetni(tahmin: sonuc.tahmin),
                            resimler: taramaResimleri(durum.kelimeler)) { hedef in
                    durum.ilkAcilistanCik(hedef)
                }
                .transition(sutunGecisi)
            } else {
                soruSutunu
                    .transition(sutunGecisi)
            }
        }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.taramaSonucu != nil)
    }

    private var sutunGecisi: AnyTransition {
        hareketiAzalt
            ? .opacity
            : .asymmetric(insertion: .opacity.combined(with: .offset(y: 14)),
                          removal: .opacity.combined(with: .offset(y: -14)))
    }

    private var soruSutunu: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Önce seni tanıyayım.")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Tema.Renk.ikincil)
            Text("Hangi kelimeleri zaten biliyorsun?")
                .font(Tema.Yazi.baslik(52))
                .tracking(-0.78)
                .foregroundStyle(Tema.Renk.murekkep)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Emin olmadıklarını boş bırak. Bir seviye seçmen gerekmiyor; tahmini ben çıkarırım.")
                .font(.system(size: 18))
                .lineSpacing(6)
                .foregroundStyle(Tema.Renk.ikincil)
                .frame(maxWidth: 440, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                IlkDugmesi(baslik: "Bitti, tahmini göster", tur: .murekkep, eylem: bitir)
                IlkDugmesi(baslik: "Taramayı atla", tur: .acik, eylem: atla)
            }
            .disabled(isleniyor)
            .padding(.top, 6)
        }
    }

    private func bitir() {
        guard !isleniyor else { return }
        isleniyor = true
        let bilinenler = durum.taramaIsaretliler
        Task {
            await durum.taramayiBitir(bilinenler: bilinenler)
            isleniyor = false
        }
    }

    private func atla() {
        guard !isleniyor else { return }
        isleniyor = true
        Task {
            await durum.taramayiAtla()
            isleniyor = false
        }
    }
}

// MARK: - Sol panel

/// Cam panel: başlık (işaretli sayısı), yönerge, çipler ve not. Sonuç ekranında çipler kapalıdır
/// (tarama kaydedildi) ama işaretleri görünür kalır.
private struct TaramaPaneli: View {
    let sonucta: Bool
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    private let sekil = RoundedRectangle(cornerRadius: 32, style: .continuous)

    var body: some View {
        let isaretli = durum.taramaIsaretliler.count
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: taramaBasligi(isaretli: isaretli))
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Tema.Renk.soluk)
                .contentTransition(.numericText(value: Double(isaretli)))
            Text("Anlamını bildiğin kelimelere dokun.")
                .font(Tema.Yazi.baslik(24, agirlik: 600))
                .foregroundStyle(Tema.Renk.murekkep)
                .fixedSize(horizontal: false, vertical: true)
            SarmaDuzeni(yatay: 8, dikey: 8) {
                ForEach(durum.taramaKelimeleri) { k in
                    TaramaCipi(kelime: k.kelime, isaretli: durum.taramaIsaretliler.contains(k.kelime)) {
                        degistir(k.kelime)
                    }
                }
            }
            .environment(\.locale, Locale(identifier: "nl_NL"))
            .disabled(sonucta)
            Text("Kelimeler sık kullanılandan seyreğe doğru sıralı; bildiklerin ve bilmediklerin birlikte tahmini veriyor. Bunlar için resim çizilmez.")
                .font(.system(size: 13))
                .foregroundStyle(Tema.Renk.soluk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .camYuzey(sekil, ton: Tema.Renk.kartCami)
        .shadow(color: Color(nsColor: NSColor(onaltilik: 0x23302A)).opacity(0.12), radius: 25, y: 16)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.taramaIsaretliler)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Kelime taraması"))
    }

    private func degistir(_ kelime: String) {
        if durum.taramaIsaretliler.contains(kelime) {
            durum.taramaIsaretliler.remove(kelime)
        } else {
            durum.taramaIsaretliler.insert(kelime)
        }
    }
}

/// 40 pt kapsül, 15 pt orta kalın Hollandaca kelime. İşaretli: beyaz zemin, 2 pt tarama yeşili halka,
/// önde yeşil `checkmark`; işaretsiz: %35 beyaz, soluk yazı. Fareyle üstünde hafifçe kalkar, basılınca
/// içe çöker; odaktayken boşluk ya da ↩ işaretler. VoiceOver "seçili / seçili değil" der.
private struct TaramaCipi: View {
    let kelime: String
    let isaretli: Bool
    let eylem: () -> Void

    var body: some View {
        Button(action: eylem) {
            HStack(spacing: 6) {
                if isaretli {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(IlkRenk.yesil)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                        .accessibilityHidden(true)
                }
                Text(verbatim: kelime)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isaretli ? Tema.Renk.murekkep : IlkRenk.cipYazisi)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
        }
        .buttonStyle(CipBicimi(isaretli: isaretli))
        .onKeyPress(.return) {
            eylem()
            return .handled
        }
        .accessibilityValue(Text(taramaCipiErisimDegeri(isaretli: isaretli)))
        .accessibilityHint(Text("Anlamını biliyorsan işaretle"))
    }
}

private struct CipBicimi: ButtonStyle {
    let isaretli: Bool

    func makeBody(configuration: Configuration) -> some View {
        Govde(etiket: configuration.label, basili: configuration.isPressed, isaretli: isaretli)
    }

    private struct Govde<Etiket: View>: View {
        let etiket: Etiket
        let basili: Bool
        let isaretli: Bool
        @State private var uzerinde = false
        @Environment(\.isEnabled) private var etkin
        @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

        /// Fareyle üstünde hafif kalkma (yalnız etkinken); "Hareketi azalt"ta yalnız ton değişir.
        private var kalkik: Bool { uzerinde && etkin && !basili }

        var body: some View {
            etiket
                .background(isaretli ? IlkRenk.cipIsaretli : (kalkik ? IlkRenk.cipUstunde : IlkRenk.cipIsaretsiz),
                            in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(IlkRenk.yesil, lineWidth: 2)
                        .opacity(isaretli ? 1 : 0)
                }
                .overlay(Capsule().fill(Tema.Renk.murekkep.opacity(basili ? 0.06 : 0)))
                .shadow(color: Color.black.opacity(kalkik ? 0.10 : 0), radius: kalkik ? 6 : 0, y: kalkik ? 3 : 0)
                .offset(y: kalkik && !hareketiAzalt ? -1.5 : 0)
                .scaleEffect(basili && !hareketiAzalt ? 0.96 : 1)
                .contentShape(Capsule())
                .onHover { uzerinde = $0 }
                .animation(hareketiAzalt ? Tema.Hareket.solma : Tema.Hareket.yay, value: kalkik)
                .animation(Tema.Hareket.dokunus, value: basili)
        }
    }
}

// MARK: - Sonuç

/// Sonuç: üst satır, Fraunces 52 başlık (sayı *de* mavisiyle, 0'dan sayarak), paragraf, resim sırası
/// ve iki düğme. "Hareketi azalt"ta sayı doğrudan gelir.
private struct SonucSutunu: View {
    let metin: TaramaSonucMetni
    let resimler: [String]
    let cik: (Bolum) -> Void
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @State private var sayac = 0

    /// Ekrandaki sayı. "Hareketi azalt"ta ilk karede bile sonuçtur: sayım yok, "yaklaşık 0 kelime" bir
    /// an da görünmez.
    private var gosterilen: Int { hareketiAzalt ? (metin.deger ?? 0) : sayac }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(verbatim: metin.ustSatir)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Tema.Renk.ikincil)
            baslik
                .font(Tema.Yazi.baslik(52))
                .tracking(-0.78)
                .foregroundStyle(Tema.Renk.murekkep)
                .contentTransition(.numericText(value: Double(gosterilen)))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: metin.onEk + (metin.sayi ?? "") + metin.sonEk))
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: metin.paragraf)
                .font(.system(size: 18))
                .lineSpacing(6)
                .foregroundStyle(Tema.Renk.ikincil)
                .frame(maxWidth: 440, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            ResimSirasi(resimler: resimler)
                .padding(.vertical, 4)
            HStack(spacing: 12) {
                IlkDugmesi(baslik: "Köyümü kur", tur: .murekkep) { cik(.koy) }
                    .keyboardShortcut(.defaultAction)
                IlkDugmesi(baslik: "Önce bir metin getireyim", tur: .acik) { cik(.kitaplik) }
            }
            .padding(.top, 6)
        }
        .task {
            guard let hedef = metin.deger else { return }
            if hareketiAzalt {
                sayac = hedef
                return
            }
            // Sütun yerine otursun, sonra sayı 0'dan yay ile sayar.
            try? await Task.sleep(for: .milliseconds(220))
            withAnimation(Tema.Hareket.yay) { sayac = hedef }
        }
    }

    /// `onEk` + sayı (de mavisi) + `sonEk`; sayı yoksa yalnız `onEk`.
    private var baslik: Text {
        guard metin.deger != nil else { return Text(verbatim: metin.onEk) }
        let sayi = Text(verbatim: binlik(gosterilen)).foregroundStyle(Tema.Renk.de)
        return Text("\(Text(verbatim: metin.onEk))\(sayi)\(Text(verbatim: metin.sonEk))")
    }
}

/// Kitaplıkta çizimi olan ilk dört kelimenin 56 pt resmi (−12 pt bindirmeli, 3 pt `#FFFDF8` halka) ve
/// cümle; hiç çizim yoksa resimsiz yalnız cümle.
private struct ResimSirasi: View {
    let resimler: [String]
    private static let halka: CGFloat = 3

    var body: some View {
        HStack(spacing: 14) {
            if !resimler.isEmpty {
                // Resimler 44 pt arayla (56 − 12); halka düzene katılmaz.
                HStack(spacing: -12 - 2 * Self.halka) {
                    ForEach(resimler, id: \.self) { yol in
                        SVGResmi(yol, boyut: 56, cerceve: false)
                            .padding(Self.halka)
                            .background(Circle().fill(Tema.Renk.halka)
                                .shadow(color: Color.black.opacity(0.10), radius: 2, y: 1))
                    }
                }
                .accessibilityHidden(true)
            }
            Text("Bildiğin kelimeler köyünün ufkunda, uzak şehrin yanan pencereleri olur.")
                .font(.system(size: 14))
                .foregroundStyle(Tema.Renk.ikincil)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Düğmeler

/// 52 pt kapsül: mürekkep (16 pt yarı kalın, açık yazı) ya da açık (beyaz %80, 16 pt orta kalın).
private struct IlkDugmesi: View {
    enum Tur { case murekkep, acik }
    let baslik: String
    let tur: Tur
    let eylem: () -> Void

    var body: some View {
        Button(action: eylem) {
            Text(baslik)
                .font(.system(size: 16, weight: tur == .murekkep ? .semibold : .medium))
                .foregroundStyle(tur == .murekkep ? IlkRenk.dugmeYazisi : Tema.Renk.murekkep)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, tur == .murekkep ? 26 : 20)
                .frame(height: 52)
        }
        .buttonStyle(IlkDugmeBicimi(tur: tur))
    }
}

private struct IlkDugmeBicimi: ButtonStyle {
    let tur: IlkDugmesi.Tur

    func makeBody(configuration: Configuration) -> some View {
        Govde(etiket: configuration.label, basili: configuration.isPressed, tur: tur)
    }

    private struct Govde<Etiket: View>: View {
        let etiket: Etiket
        let basili: Bool
        let tur: IlkDugmesi.Tur
        @State private var uzerinde = false
        @Environment(\.isEnabled) private var etkin
        @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

        var body: some View {
            etiket
                .background(tur == .murekkep ? Tema.Renk.dugme : IlkRenk.acikDugme, in: Capsule())
                .overlay {
                    Capsule()
                        .fill((tur == .murekkep ? Color.white : Tema.Renk.murekkep)
                            .opacity(basili ? 0.1 : (uzerinde && etkin ? 0.06 : 0)))
                        .allowsHitTesting(false)
                }
                .opacity(etkin ? 1 : 0.55)
                .contentShape(Capsule())
                .scaleEffect(basili && !hareketiAzalt ? 0.97 : 1)
                .onHover { uzerinde = $0 }
                .animation(Tema.Hareket.dokunus, value: uzerinde)
                .animation(Tema.Hareket.dokunus, value: basili)
                .animation(Tema.Hareket.dokunus, value: etkin)
        }
    }
}

// MARK: - Zemin ve renkler

/// Tuvaldeki zemin: `#EDE6D8` ve iki radyal parıltı (`#F7D9B8` %78/%40, `#CFE0F0` %15/%80); koyuda
/// Plan 1'in koyu kâğıdı ve kısık parıltıları (`Tema.Renk`).
private struct IlkZemini: View {
    var body: some View {
        ZStack {
            Tema.Renk.zemin
            EllipticalGradient(colors: [Tema.Renk.sicakParilti, Tema.Renk.sicakParilti.opacity(0)],
                               center: UnitPoint(x: 0.78, y: 0.40),
                               startRadiusFraction: 0, endRadiusFraction: 0.7)
            EllipticalGradient(colors: [Tema.Renk.maviParilti, Tema.Renk.maviParilti.opacity(0)],
                               center: UnitPoint(x: 0.15, y: 0.80),
                               startRadiusFraction: 0, endRadiusFraction: 0.65)
        }
        .accessibilityHidden(true)
    }
}

/// İlk açılışa özgü renkler (açık / koyu). Tarama yeşili `#4F9D69` (koyuda biraz açık).
private enum IlkRenk {
    static var yesil: Color { ikili(0x4F9D69, 0x6DB585) }
    static var cipIsaretli: Color { ikili(0xFFFFFF, 0xFFFFFF, acikAlfa: 1, koyuAlfa: 0.14) }
    static var cipIsaretsiz: Color { ikili(0xFFFFFF, 0xFFFFFF, acikAlfa: 0.35, koyuAlfa: 0.06) }
    static var cipUstunde: Color { ikili(0xFFFFFF, 0xFFFFFF, acikAlfa: 0.6, koyuAlfa: 0.10) }
    static var cipYazisi: Color { ikili(0x5E6A63, 0xA39C90) }
    static var acikDugme: Color { ikili(0xFFFFFF, 0xFFFFFF, acikAlfa: 0.8, koyuAlfa: 0.12) }
    /// Mürekkep düğmenin yazısı: `#FFFDF8` (koyudaki yeşil dolguda da).
    static var dugmeYazisi: Color { ikili(0xFFFDF8, 0xFFFDF8) }

    private static func ikili(_ acik: UInt32, _ koyu: UInt32,
                              acikAlfa: CGFloat = 1, koyuAlfa: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { gorunum in
            gorunum.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(onaltilik: koyu, alfa: koyuAlfa)
                : NSColor(onaltilik: acik, alfa: acikAlfa)
        })
    }
}
#endif
