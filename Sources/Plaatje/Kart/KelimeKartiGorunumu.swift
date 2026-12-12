#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI

// Kelime kartı (tuvaldeki `Kart.dc.html`): okuyucunun üstünde, bulanıklaşmış sayfanın ve sıcak bir
// örtünün üstünde en çok 900 pt genişlikte cam pencere. Solda de/het renginde 6 pt halkalı 280 pt resim;
// sağda artikel + kelime (Fraunces 58), anlam, aha satırı ve yaka. Altta "Nasıl kurulmuş?" paneli
// (Lego tuğlaları ve aile çipleri), düğmeler ve "Daha fazla". Kararlar `KartMantigi`ndedir.

extension EnvironmentValues {
    /// Kartın ölçüleri (`ViewThatFits` her aday için ayrı verir): kart ve alt görünümleri aynı ölçüyü okur.
    @Entry var kartOlcu: KartOlcu = .normal
    /// Okuyucunun üstünde kart açık: sayfa ve araç çubuğu kendi içlerinde bulanıklaşır.
    @Entry var kartAcik: Bool = false
}

private func artikelRengi(_ a: Artikel?) -> Color {
    switch a {
    case .de: Tema.Renk.de
    case .het: Tema.Renk.het
    case nil: Tema.Renk.notr
    }
}

// MARK: - Zemin

/// Kartın arkası: sıcak örtü (zeminin %30'u, üstüne mürekkep %18; koyuda siyah %36). Sayfanın ve
/// araç çubuğunun bulanıklığı kendi içlerindedir (`kartAcik`): SwiftUI `.blur` atadan AppKit tabanlı
/// kaydırma görünümüne ve cama ulaşmaz. Tıklanınca kart kapanır.
struct KartZemini: View {
    let kapat: () -> Void
    @Environment(\.colorScheme) private var renkDuzeni

    var body: some View {
        ZStack {
            Tema.Renk.zemin.opacity(0.30)
            renkDuzeni == .dark ? Color.black.opacity(0.36) : Tema.Renk.murekkep.opacity(0.18)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: kapat)
        .accessibilityHidden(true)
    }
}

// MARK: - Kart

struct KelimeKarti: View {
    let anahtar: KelimeAnahtari
    /// Kartın açıldığı alanın yüksekliği: kartın üst kenarı buna göre yerleşir.
    let alanYuksekligi: CGFloat
    let kapat: () -> Void

    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @State private var fazla: Bool
    @State private var genislik: CGFloat = 0
    /// Kaydırmalı düzende üstte / altta görünmeyen içerik var (okuyucudaki gibi solma).
    @State private var yukaridaVar = false
    @State private var asagidaVar = false
    /// Kartın ölçülen yüksekliği ve üst kenarı: ilk ölçümde ortalanır, sonra içerik gelince üst kenar
    /// yerinde kalır, kart aşağı uzar (`KartOlcu.ustKonum`). nil: henüz ölçülmedi (ortada).
    @State private var kartYuksekligi: CGFloat = 0
    @State private var ust: CGFloat? = nil
    @FocusState private var odakta: Bool

    init(anahtar: KelimeAnahtari, alanYuksekligi: CGFloat, kapat: @escaping () -> Void) {
        self.anahtar = anahtar
        self.alanYuksekligi = alanYuksekligi
        self.kapat = kapat
        let b = Baslatma.simdiki
        _fazla = State(initialValue: b.ekranModu && (b.ekran?.kartFazlaAcik ?? false))
    }

    /// Görünümün bir kerede okuduğu her şey.
    private struct Hal {
        let lemma: String
        let kart: KartIcerigi?
        let tur: SozcukTuru?
        /// Tür çözümlemeden geldi mi (K14); yoksa resim ve "yeniden çiz" bekler.
        let turBelli: Bool
        let hata: KartHatasi?
        let cizim: CizimDurumu
        let resim: KartResmi
        /// Diskte bir çizimi var (köy satırı: "yerleşti" ya da "yerleşecek").
        let cizimVar: Bool
        var artikel: Artikel? { kart?.artikel }
        /// Kelimenin köydeki yeri; türü belli değilse ya da köye girmeyen türse nil (satır yok).
        var koyYeri: KoyYeri? {
            guard turBelli, let tur = tur else { return nil }
            return PlaatjeCore.koyYeri(tur: tur, artikel: artikel)
        }
        var yukleniyor: Bool { kart == nil && hata == nil }
    }

    private var hal: Hal {
        let kayit = durum.kelimeler[anahtar]
        let kart = kayit?.kart
        let tur = kayit?.tur ?? durum.kartIstegi?.tur
        let turBelli = kayit?.turBiliniyor ?? durum.kartIstegi?.cozumlu ?? true
        let hata = kart == nil ? durum.kartHatasi : nil
        let cizim = kart.map { durum.cizimDurumu(.kelime(anahtar, anlam: $0.anlam)) } ?? .yok
        let resim = KartMantigi.resim(kart: kart, tur: tur, durum: cizim, guncel: kayit?.guncelCizim?.dosya,
                                      kartHatasi: hata != nil, turBelli: turBelli)
        return Hal(lemma: anahtar.lemma, kart: kart, tur: tur, turBelli: turBelli, hata: hata,
                   cizim: cizim, resim: resim, cizimVar: kayit?.guncelCizim != nil)
    }

    var body: some View {
        let h = hal
        kart(h)
            // Kartın kendi yüksekliği (sarmalayan çerçevenin değil).
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { yukseklikDegisti($0) }
            // Ölçü seçimi kartın konumundan bağımsız: tüm alan eksi dış paylar. Kutunun üstü
            // `disPay`'de; ölçülünce kart üste hizalanır ve sabit üst kenara kaydırılır.
            .frame(maxHeight: alanYuksekligi > 0 ? max(alanYuksekligi - 2 * KartOlcu.disPay, 0) : .infinity,
                   alignment: ust == nil ? .center : .top)
            .offset(y: KartOlcu.ustKaydirmasi(ust: ust))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: alanYuksekligi) { _, alan in
                ust = alan > 0 && kartYuksekligi > 0 ? KartOlcu.ustKonum(alan: alan, kart: kartYuksekligi) : nil
            }
    }

    private func yukseklikDegisti(_ y: CGFloat) {
        kartYuksekligi = y
        defer {
            if durum.ekranModu {
                FileHandle.standardError.write(Data(("ekran: kart yükseklik \(Int(y)) alan \(Int(alanYuksekligi)) "
                    + "üst \(ust.map { "\(Int($0))" } ?? "yok")\n").utf8))
            }
        }
        guard alanYuksekligi > 0, y > 0 else { return }
        guard let onceki = ust else {
            ust = KartOlcu.ustKonum(alan: alanYuksekligi, kart: y)
            return
        }
        let yeni = KartOlcu.ustKonum(onceki: onceki, alan: alanYuksekligi, kart: y)
        if yeni != onceki {
            withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { ust = yeni }
        }
    }

    /// Cam kart: tuvaldeki ölçüler sığıyorsa onlar, yoksa sıkışık ölçüler, o da sığmazsa kaydırma.
    private func kart(_ h: Hal) -> some View {
        ViewThatFits(in: .vertical) {
            icerik(h, .normal)
                .environment(\.kartOlcu, .normal)
            icerik(h, .sikisik)
                .environment(\.kartOlcu, .sikisik)
            kaydirmali(h)
                .environment(\.kartOlcu, .sikisik)
        }
        .frame(maxWidth: KartOlcu.enGenis)
        // Kartın boş yerine tıklamak arkadaki zemine geçip kartı kapatmasın.
        .contentShape(RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous))
        .camYuzey(RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous), ton: Tema.Renk.kartCami)
        .overlay {
            RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous)
                .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .topTrailing) {
            KapatDugmesi(kapat: kapat)
                .padding(18)
        }
        .shadow(color: Color.black.opacity(0.22), radius: 45, y: 30)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { genislik = $0 }
        .animation(hareketiAzalt ? Tema.Hareket.solma : Tema.Hareket.yay, value: h.yukleniyor)
        .animation(hareketiAzalt ? Tema.Hareket.solma : Tema.Hareket.yay, value: fazla)
        // Odak kartın içinde: Esc ("Okumaya dön" `.cancelAction`) kapatır; kapanınca okuyucu odağı
        // geri alır (←/→).
        .focusable()
        .focusEffectDisabled()
        .focused($odakta)
        .focusSection()
        .onAppear { odakta = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Kelime kartı: \(h.lemma)"))
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, kapat)
    }

    private struct Kenarlar: Equatable {
        var ust = false
        var alt = false
    }

    /// Hiçbir ölçü sığmazsa (ör. "Daha fazla" açık ve pencere kısa): kaydırılır; çubuk yerine okuyucudaki
    /// gibi üstte ve altta solma ipucu. "Daha fazla" açılınca bölümün başı görünür alana kayar.
    private func kaydirmali(_ h: Hal) -> some View {
        ScrollViewReader { kaydirma in
            ScrollView {
                icerik(h, .sikisik)
            }
            .scrollIndicators(.never)
            .onScrollGeometryChange(for: Kenarlar.self) { g in
                Kenarlar(ust: g.visibleRect.minY > 2, alt: g.visibleRect.maxY < g.contentSize.height - 2)
            } action: { _, yeni in
                withAnimation(Tema.Hareket.solma) {
                    yukaridaVar = yeni.ust
                    asagidaVar = yeni.alt
                }
            }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: yukaridaVar ? Self.solmaYuksekligi : 0)
                    Rectangle()
                    LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: asagidaVar ? Self.solmaYuksekligi : 0)
                }
            }
            .task {
                // Açık başlayan ya da açılınca bu düzene geçen "Daha fazla": düzen oturunca bölüme kay.
                guard fazla else { return }
                try? await Task.sleep(for: .milliseconds(300))
                kaydirma.scrollTo(Self.bolumKimligi, anchor: .top)
            }
            .onChange(of: fazla) { _, acik in
                guard acik else { return }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(60))
                    withAnimation(Tema.Hareket.uygun(hareketiAzalt)) {
                        kaydirma.scrollTo(Self.bolumKimligi, anchor: .top)
                    }
                }
            }
        }
    }

    private static let solmaYuksekligi: CGFloat = 48
    /// "Daha fazla" bölümünün başının üstündeki işaret: kaydırınca bölüm üst solmanın altında başlar.
    private static let bolumKimligi = "dahaFazla"
    private static let bolumUstPayi: CGFloat = 64

    private var dar: Bool { genislik > 0 && genislik < KartOlcu.darGenislik }

    // MARK: İçerik

    private func icerik(_ h: Hal, _ olcu: KartOlcu) -> some View {
        VStack(alignment: .leading, spacing: olcu.bolumAraligi) {
            let ust = dar ? AnyLayout(VStackLayout(alignment: .center, spacing: 24))
                : AnyLayout(HStackLayout(alignment: .center, spacing: olcu.ustAralik))
            ust {
                KartResimAlani(lemma: h.lemma, artikel: h.artikel, resim: h.resim, iskelet: h.yukleniyor,
                               yumusakHalka: h.kart == nil, anahtar: anahtar)
                yaziSutunu(h, olcu)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.trailing, dar ? 0 : 36)   // kapatma düğmesine değmesin

            if let kart = h.kart, !kart.parcalar.isEmpty {
                KurulusPaneli(lemma: h.lemma, kart: kart)
                    .transition(.opacity)
            } else if h.yukleniyor && KartMantigi.cizilir(h.tur) {
                // Parçalı kelimede panel gelir: iskelet yerini tutar. Kartın üst kenarı bu yükseklikle
                // yerleşir; parça yoksa panel kalkar, kart alttan kısalır, kelime yerinde kalır.
                IskeletPaneli()
                    .transition(.opacity)
            }

            dugmeSatiri(h)

            if fazla, let kart = h.kart {
                DahaFazlaBolumu(kart: kart)
                    .background(alignment: .top) {
                        Color.clear
                            .frame(height: Self.bolumUstPayi)
                            .alignmentGuide(.top) { d in d[.bottom] }
                            .id(Self.bolumKimligi)
                    }
                    .transition(.opacity.combined(with: .offset(y: hareketiAzalt ? 0 : -6)))
            }
        }
        .padding(olcu.icPay)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Yazı sütunu

    @ViewBuilder
    private func yaziSutunu(_ h: Hal, _ olcu: KartOlcu) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            baslikSatiri(h, olcu)
            if let kart = h.kart {
                Text(kart.anlam)
                    .font(.system(size: olcu.anlam, weight: .medium))
                    .foregroundStyle(Tema.Renk.murekkep)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
                if !kart.aha.isEmpty {
                    ahaMetni(kart.aha, olcu)
                        .font(Tema.Yazi.okuma(olcu.aha, italik: true))
                        .foregroundStyle(Tema.Renk.ikincil)
                        .lineSpacing(olcu.ahaSatirAraligi)
                        .frame(maxWidth: 440, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                        .transition(.opacity)
                }
                if let satir = kartYeriSatiri(h.koyYeri, cizimVar: h.cizimVar) {
                    KoySatiri(satir: satir, artikel: kart.artikel, yaka: h.koyYeri == .deYakasi || h.koyYeri == .hetYakasi)
                        .padding(.top, 6)
                        .transition(.opacity)
                }
            } else if let hata = h.hata {
                KartHataGorunumu(hata: hata)
                    .transition(.opacity)
            } else {
                iskeletSatirlari(koySatiri: h.koyYeri != nil, olcu)
                    .transition(.opacity)
            }
        }
    }

    private func baslikSatiri(_ h: Hal, _ olcu: KartOlcu) -> some View {
        HStack(alignment: .center, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if let a = h.artikel {
                    Text(a.rawValue)
                        .font(Tema.Yazi.baslik(olcu.artikel, agirlik: 500, italik: true))
                        .foregroundStyle(artikelRengi(a))
                        .transition(.opacity)
                } else if h.yukleniyor && h.tur == .isim {
                    // Yer tutucu en sık artikel olan "de" ile aynı genişlikte ve taban çizgisinde:
                    // artikel gelince kelime yatayda kaymaz ("het" gelirse yalnız bir harf kadar).
                    Text(verbatim: "de")
                        .font(Tema.Yazi.baslik(olcu.artikel, agirlik: 500, italik: true))
                        .hidden()
                        .overlay {
                            Capsule()
                                .fill(Tema.Renk.murekkep.opacity(0.08))
                                .frame(height: 20)
                                .parilti()
                        }
                }
                Text(h.lemma)
                    .font(Tema.Yazi.baslik(olcu.baslik, agirlik: 650))
                    .tracking(-0.015 * olcu.baslik)
                    .foregroundStyle(Tema.Renk.murekkep)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }
            .environment(\.locale, Locale(identifier: "nl_NL"))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            sesDugmesi(h)
        }
    }

    /// "Sesli oku": 44 pt cam daire. İsimde artikeliyle okur (`KartMantigi.sesliMetin`); sayfa okunuyorsa
    /// duraklatır (R3-30). Okurken hoparlör dalgalanır. Ses yoksa rehber bu düğmenin altında açılır.
    private func sesDugmesi(_ h: Hal) -> some View {
        let okunuyor = durum.seslendirici.kelimeOkunuyor
        return Button {
            let metin = KartMantigi.sesliMetin(lemma: h.lemma, tur: h.tur, artikel: h.artikel)
            if durum.seslendirici.kelimeyiOku(metin) == .sesYok { durum.sesRehberiYeri = .kart }
        } label: {
            Image(systemName: "speaker.wave.2")
                .font(.system(size: 17, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Tema.Renk.murekkep)
                .symbolEffect(.variableColor.iterative, isActive: okunuyor && !hareketiAzalt)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .anchorPreference(key: SesRehberiCapasi.self, value: .bounds) { [.kart: $0] }
        .help("Sesli oku")
        .accessibilityLabel(Text("Sesli oku"))
    }

    /// Aha satırı: tırnak içi kalın ve mürekkep renginde (tuvaldeki "hastalar evi").
    private func ahaMetni(_ aha: String, _ olcu: KartOlcu) -> Text {
        KartMantigi.ahaParcalari(aha).reduce(Text(verbatim: "")) { onceki, p in
            let parca = p.vurgu
                ? Text(verbatim: p.metin).font(Tema.Yazi.okuma(olcu.aha, agirlik: 600, italik: true))
                    .foregroundStyle(Tema.Renk.murekkep)
                : Text(verbatim: p.metin)
            return Text("\(onceki)\(parca)")
        }
    }

    /// İçerik gelmeden önce son düzenle aynı yükseklikte çizgiler (anlam, iki satır aha, köy satırı).
    private func iskeletSatirlari(koySatiri: Bool, _ olcu: KartOlcu) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            iskeletCizgisi(genislik: 150, yukseklik: olcu.anlam * 0.9, satir: (olcu.anlam * 1.22).rounded())
            // Satır aralıkları CI görüntüsünde ölçüldü (aha satırları 26 pt arayla; yaka 36 pt aşağıda):
            // iskelet sütunu gerçek sütunla aynı yükseklikte, kelime aynı yerde durur.
            VStack(alignment: .leading, spacing: 0) {
                iskeletCizgisi(genislik: 420, yukseklik: 13, satir: olcu.aha + olcu.ahaSatirAraligi)
                iskeletCizgisi(genislik: 300, yukseklik: 13, satir: olcu.aha + olcu.ahaSatirAraligi)
            }
            .padding(.top, 2)
            if koySatiri {
                iskeletCizgisi(genislik: 112, yukseklik: 11, satir: 18)
                    .padding(.top, 4)
            }
        }
        .parilti()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Anlam geliyor"))
    }

    private func iskeletCizgisi(genislik: CGFloat, yukseklik: CGFloat, satir: CGFloat) -> some View {
        Capsule()
            .fill(Tema.Renk.murekkep.opacity(0.08))
            .frame(width: genislik, height: yukseklik)
            .frame(height: satir, alignment: .center)
    }

    // MARK: Düğmeler

    private func dugmeSatiri(_ h: Hal) -> some View {
        HStack(spacing: 10) {
            if h.yukleniyor {
                // Gelecek düğmelerin yeri ("Daha fazla", "Resmi yeniden çiz").
                HStack(spacing: 10) {
                    Capsule().fill(Tema.Renk.murekkep.opacity(0.07)).frame(width: 150, height: KartOlcu.dugmeYuksekligi)
                    if KartMantigi.cizilir(h.tur) {
                        Capsule().fill(Tema.Renk.murekkep.opacity(0.05)).frame(width: 150, height: KartOlcu.dugmeYuksekligi)
                    }
                }
                .parilti()
                .accessibilityHidden(true)
                .transition(.opacity)
            }
            if let kart = h.kart, let baslik = KartMantigi.dahaFazla(kart) {
                Button {
                    fazla.toggle()
                } label: {
                    Label {
                        Text(baslik)
                    } icon: {
                        Image(systemName: "chevron.down")
                            .rotationEffect(.degrees(fazla ? 180 : 0))
                    }
                    .font(.system(size: 14, weight: .medium))
                    .padding(.vertical, 3)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .controlSize(.extraLarge)
                .accessibilityValue(Text(fazla ? "açık" : "kapalı"))
            }
            if KartMantigi.yenidenCizGorunur(kart: h.kart, tur: h.tur) {
                let olur = KartMantigi.yenidenCizilebilir(kart: h.kart, tur: h.tur, durum: h.cizim,
                                                          turBelli: h.turBelli)
                Button {
                    Task { await durum.yenidenCiz(anahtar) }
                } label: {
                    Text("Resmi yeniden çiz")
                        .font(.system(size: 14, weight: .medium))
                }
                .buttonStyle(SadeDugme())
                .disabled(!olur)
                // Kapalıysa nedeni (bağlantı, anahtar, adres, günlük sınır, yoğunluk ya da süren çizim).
                .help(KartMantigi.yenidenCizEngeli(h.cizim, turBelli: h.turBelli)
                      ?? "Bu anlam için yeni bir resim çizilir; eskisi kaybolmaz")
                .accessibilityHint(Text(KartMantigi.yenidenCizEngeli(h.cizim, turBelli: h.turBelli) ?? ""))
            }
            if case .resim(_, let not?) = h.resim {
                NotSatiri(not: not, anahtar: anahtar)
                    .transition(.opacity)
            }
            Spacer(minLength: 8)
            Button(action: kapat) {
                Text("Okumaya dön")
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
            }
            .buttonStyle(.glassProminent)
            .tint(Tema.Renk.dugme)
            .buttonBorderShape(.capsule)
            .controlSize(.extraLarge)
            // Ses rehberi kartın üstündeyken Esc önce onu kapatır (rehber katmanı kendi Esc'ini alır).
            .keyboardShortcut(durum.sesRehberiYeri == nil ? KeyboardShortcut.cancelAction : nil)
            .help("Okumaya dön (Esc)")
        }
        .symbolRenderingMode(.hierarchical)
    }
}

// MARK: - Resim alanı

/// 280 pt resim ve 6 pt artikel halkası; resim, kalem, not, iskelet ya da sessiz daire. Alan her
/// hâlde aynı boyuttadır: hâl değişince hiçbir şey kaymaz.
private struct KartResimAlani: View {
    let lemma: String
    let artikel: Artikel?
    let resim: KartResmi
    let iskelet: Bool
    /// İçerik yokken (yükleniyor ya da hata) halka artikel rengi yerine soluk.
    let yumusakHalka: Bool
    let anahtar: KelimeAnahtari
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @Environment(\.kartOlcu) private var olcu

    private var halka: Color { yumusakHalka ? Tema.Renk.murekkep.opacity(0.08) : artikelRengi(artikel) }

    /// Geçiş kimliği: yalnız hâl türü ya da resim dosyası değişince solarak değişir.
    private var kimlik: String {
        switch resim {
        case .iskelet: "iskelet"
        case .ciziliyor: "ciziliyor"
        case .resim(let yol, _): "resim:\(yol)"
        case .not(let n): "not:\(n)"
        case .resimsiz: "resimsiz"
        }
    }

    var body: some View {
        ZStack {
            Circle().fill(halka)
            ic
                .frame(width: olcu.resim, height: olcu.resim)
                .id(kimlik)
                .transition(.opacity)
        }
        .frame(width: olcu.resimAlani, height: olcu.resimAlani)
        .compositingGroup()
        .shadow(color: iskelet ? .clear : halka.opacity(0.25), radius: 20, y: 18)
        .animation(.easeInOut(duration: hareketiAzalt ? 0.2 : 0.45), value: kimlik)
        .animation(.easeInOut(duration: 0.3), value: iskelet)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var ic: some View {
        switch resim {
        case .resim(let yol, _):
            SVGResmi(yol, boyut: olcu.resim, cerceve: false, solarak: true)
                .accessibilityElement()
                .accessibilityLabel(Text(KartMantigi.resimEtiketi(lemma)))
                .accessibilityAddTraits(.isImage)
        case .ciziliyor:
            KagitDaire {
                VStack(spacing: olcu.resim * 0.06) {
                    KalemCizgisi()
                        .frame(width: olcu.resim * 0.52, height: olcu.resim * 0.22)
                    Text(KartMantigi.ciziliyorMetni)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Tema.Renk.soluk)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: olcu.resim * 0.66)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .offset(y: olcu.resim * 0.03)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(KartMantigi.resimEtiketi(lemma)): \(KartMantigi.ciziliyorMetni)"))
        case .not(let not):
            KagitDaire {
                VStack(spacing: 12) {
                    Image(systemName: not.simge)
                        .font(.system(size: 30, weight: .regular))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Tema.Renk.soluk)
                    Text(not.metin)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Tema.Renk.murekkep)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .frame(maxWidth: olcu.resim * 0.68)
                        .fixedSize(horizontal: false, vertical: true)
                    if let eylem = not.eylem {
                        EylemDugmesi(eylem: eylem, anahtar: anahtar)
                            .padding(.top, 4)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(KartMantigi.resimEtiketi(lemma)))
        case .iskelet:
            Circle()
                .fill(Tema.Renk.murekkep.opacity(0.06))
                .parilti()
                .accessibilityHidden(true)
        case .resimsiz:
            // Çizilmeyen kelime (işlev sözcüğü, özel ad): boş kâğıt daire.
            KagitDaire { EmptyView() }
                .accessibilityHidden(true)
        }
    }
}

/// Resim yerine gösterilen hâllerin (kalem, not, boş) dairesi: açıkta çizimlerin krem kâğıdı, koyuda
/// okuyucunun koyu kâğıdı (krem daire koyu kartta parlar; krem yalnız gerçek çizimlerde kalır).
private struct KagitDaire<Icerik: View>: View {
    @ViewBuilder var icerik: Icerik
    @Environment(\.colorScheme) private var renkDuzeni

    var body: some View {
        ZStack {
            Circle()
                .fill(renkDuzeni == .dark ? Tema.Renk.sayfa : Tema.Renk.resimKagidi)
            icerik
        }
    }
}

// MARK: - Kalem

/// Kâğıt dairede yavaş nefes alan kurşun kalem çizgisi: el yazısı halkaları yavaşça çizilir, kalem
/// ucunu izler, çizgi bekler ve solar; döngü yeniden başlar. "Hareketi azalt" açıkken durağan. Hikâye
/// karelerinde ve hazırlanıyor durumunda da kullanılır.
struct KalemCizgisi: View {
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    private static let dongu: Double = 4.2
    private static let cizim: Double = 2.8
    private static let bekleme: Double = 0.6

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: hareketiAzalt)) { baglam in
            let z = hareketiAzalt ? Self.cizim : baglam.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: Self.dongu)
            let ilerleme = Self.yumusak(min(z / Self.cizim, 1))
            let solma = z > Self.cizim + Self.bekleme
                ? max(0, 1 - (z - Self.cizim - Self.bekleme) / (Self.dongu - Self.cizim - Self.bekleme)) : 1
            let kalkma = z > Self.cizim ? min((z - Self.cizim) / 0.5, 1) : 0
            GeometryReader { g in
                let r = CGRect(origin: .zero, size: g.size)
                let uc = KalemYolu().path(in: r).trimmedPath(from: 0, to: max(ilerleme, 0.001)).currentPoint
                    ?? CGPoint(x: r.minX, y: r.maxY)
                ZStack {
                    KalemYolu()
                        .trim(from: 0, to: ilerleme)
                        .stroke(Tema.Renk.murekkep.opacity(0.55),
                                style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
                        .opacity(solma)
                    Image(systemName: "pencil")
                        .font(.system(size: 30, weight: .regular))
                        .foregroundStyle(Tema.Renk.murekkep.opacity(0.85))
                        // Kalemin ucu (simgenin sol altı) çizginin ucunda.
                        .position(x: uc.x + 12, y: uc.y - 12 - 6 * kalkma)
                        .opacity(1 - 0.5 * kalkma * (1 - solma))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private static func yumusak(_ t: Double) -> Double { t * t * (3 - 2 * t) }
}

/// Üç el yazısı halkası (uzamış sikloit: x = t − b·sin t, y = −b·cos t), çerçeveye ölçeklenir.
private struct KalemYolu: Shape {
    func path(in r: CGRect) -> Path {
        let b = 1.7
        let bas = Double.pi, son = 7 * Double.pi
        let n = 150
        var noktalar: [CGPoint] = []
        noktalar.reserveCapacity(n + 1)
        for i in 0...n {
            let t = bas + (son - bas) * Double(i) / Double(n)
            noktalar.append(CGPoint(x: t - b * sin(t), y: -b * cos(t)))
        }
        let xs = noktalar.map(\.x), ys = noktalar.map(\.y)
        let x0 = xs.min()!, x1 = xs.max()!, y0 = ys.min()!, y1 = ys.max()!
        var p = Path()
        p.addLines(noktalar.map {
            CGPoint(x: r.minX + ($0.x - x0) / (x1 - x0) * r.width,
                    y: r.minY + ($0.y - y0) / (y1 - y0) * r.height)
        })
        return p
    }
}

/// Parça simgesi gelene kadar: kâğıt daire ve hafifçe nefes alan kalem ucu (kartın kalem dili).
private struct ParcaYerTutucu: View {
    let nefes: Bool
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !nefes || hareketiAzalt)) { baglam in
            let s = nefes && !hareketiAzalt
                ? 0.5 + 0.5 * sin(baglam.date.timeIntervalSinceReferenceDate * 2 * .pi / 2.4) : 0.5
            KagitDaire {
                Image(systemName: "pencil.tip")
                    .font(.system(size: 20, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Tema.Renk.soluk.opacity(0.35 + 0.3 * s))
                    .offset(x: 1.5 * s, y: -1.5 * s)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Parıltı

/// İskelet çizgilerinde yavaş kayan ince parıltı; "Hareketi azalt" açıkken durağan iskelet. Çeviri
/// baloncuğunun iskeleti de bunu kullanır.
struct Parilti: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @Environment(\.colorScheme) private var renkDuzeni

    func body(content: Content) -> some View {
        content.overlay {
            if !hareketiAzalt {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { baglam in
                    let faz = baglam.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8) / 1.8
                    GeometryReader { g in
                        let w = max(g.size.width, 120)
                        LinearGradient(colors: [.clear, Color.white.opacity(renkDuzeni == .dark ? 0.10 : 0.55), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: w * 0.5)
                            .offset(x: -w * 0.5 + CGFloat(faz) * w * 1.5)
                    }
                }
                .mask(content)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}

extension View {
    func parilti() -> some View { modifier(Parilti()) }
}

// MARK: - Nasıl kurulmuş?

/// Bileşik isim gelirken "Nasıl kurulmuş?" panelinin yeri: başlık, üç tuğla, sonuç ve çip satırı
/// yaklaşık aynı yükseklikte (kart içerik gelince aşağı doğru zıplamaz).
private struct IskeletPaneli: View {
    @Environment(\.kartOlcu) private var olcu

    private var tuglaYuksekligi: CGFloat {
        olcu.tuglaUst + olcu.parcaSimgesi + olcu.tuglaAraligi + (olcu.tuglaMetin * 1.25).rounded(.up)
            + olcu.tuglaAraligi + 16 + olcu.tuglaAlt
    }

    var body: some View {
        let dolgu = Tema.Renk.murekkep.opacity(0.06)
        VStack(alignment: .leading, spacing: olcu.panelAraligi) {
            Capsule().fill(dolgu).frame(width: 120, height: 12).frame(height: 16)
            HStack(spacing: 18) {
                ForEach(0..<2, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: Tema.Kose.kart, style: .continuous)
                        .fill(dolgu)
                        .frame(width: olcu.tuglaGenisligi, height: tuglaYuksekligi)
                        .padding(.top, KartOlcu.cikinti)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Capsule().fill(dolgu).frame(width: 170, height: olcu.sonuc * 0.8)
                    Capsule().fill(dolgu).frame(width: 130, height: 13)
                }
            }
            HStack(spacing: 10) {
                Capsule().fill(dolgu).frame(width: 150, height: 12)
                ForEach(0..<2, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: Tema.Kose.cip, style: .continuous)
                        .fill(dolgu)
                        .frame(width: 104, height: olcu.cipYuksekligi)
                }
            }
            .padding(.top, olcu.cipUstPay)
        }
        .parilti()
        .padding(.top, olcu.panelUst)
        .padding(.horizontal, olcu.panelYatay)
        .padding(.bottom, olcu.panelAlt)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tema.Renk.kartYuzeyi, in: RoundedRectangle(cornerRadius: Tema.Kose.kart, style: .continuous))
        .accessibilityHidden(true)
    }
}

private struct KurulusPaneli: View {
    let lemma: String
    let kart: KartIcerigi
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.kartOlcu) private var olcu

    var body: some View {
        let tuglalar = KartMantigi.tuglalar(kart.parcalar)
        let renk = kart.artikel == nil ? Tema.Renk.ikincil : artikelRengi(kart.artikel)
        let sonuc = KartMantigi.sonucSatiri(kart)
        VStack(alignment: .leading, spacing: olcu.panelAraligi) {
            Text("Nasıl kurulmuş?")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Tema.Renk.soluk)
                .accessibilityAddTraits(.isHeader)

            SarmaDuzeni(yatay: 18, dikey: 14) {
                ForEach(tuglalar) { t in
                    HStack(spacing: 18) {
                        TuglaGorunumu(tugla: t, durum: durum.cizimDurumu(.parca(anahtar: t.anahtar, anlam: t.anlam)))
                        Text(verbatim: t.id == tuglalar.count - 1 ? "=" : "+")
                            .font(Tema.Yazi.baslik(olcu.isaret, agirlik: 500))
                            .foregroundStyle(renk)
                            .accessibilityHidden(true)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(lemma)
                        .font(Tema.Yazi.baslik(olcu.sonuc, agirlik: 650))
                        .foregroundStyle(Tema.Renk.murekkep)
                        .environment(\.locale, Locale(identifier: "nl_NL"))
                    Text("\(sonuc.sol) → \(Text(sonuc.anlam).fontWeight(.semibold).foregroundStyle(Tema.Renk.murekkep))")
                        .font(.system(size: 15))
                        .foregroundStyle(Tema.Renk.ikincil)
                }
                .accessibilityElement(children: .combine)
            }

            if !kart.aile.isEmpty {
                SarmaDuzeni(yatay: 10, dikey: 10) {
                    Text("Aynı parçalar başka yerde:")
                        .font(.system(size: 13))
                        .foregroundStyle(Tema.Renk.soluk)
                        .padding(.trailing, 4)
                        .frame(height: olcu.cipYuksekligi)
                    ForEach(Array(kart.aile.enumerated()), id: \.offset) { _, kelime in
                        AileCipi(kelime: kelime, simge: KartMantigi.aileSimgesi(kelime, parcalar: kart.parcalar))
                    }
                }
                .padding(.top, olcu.cipUstPay)
                // Ayırıcı panelin iç genişliği boyunca uzanır (yalnız çip satırı kadar değil).
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) {
                    Rectangle().fill(Tema.Renk.ayirici).frame(height: 0.5)
                }
            }
        }
        .padding(.top, olcu.panelUst)
        .padding(.horizontal, olcu.panelYatay)
        .padding(.bottom, olcu.panelAlt)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tema.Renk.kartYuzeyi, in: RoundedRectangle(cornerRadius: Tema.Kose.kart, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Nasıl kurulmuş?"))
    }
}

/// Lego tuğlası: pastel gövde, üstte iki çıkıntı, içinde 64 pt parça simgesi, altında metin ve anlam.
private struct TuglaGorunumu: View {
    let tugla: Tugla
    let durum: CizimDurumu
    @Environment(\.colorScheme) private var renkDuzeni
    @Environment(\.kartOlcu) private var olcu
    /// nil: yükleniyor; false: simge (henüz) yok; true: simge gösteriliyor.
    @State private var yuklendi: Bool? = nil

    private var hazir: Bool {
        if case .hazir = durum { return true }
        return false
    }

    /// Simge çizilemedi: yer tutucu durağan kalır (nefes almaz).
    private var basarisiz: Bool {
        switch durum {
        case .baglantiYok, .anahtarHatali, .ayarHatali, .yogun, .yarin, .cizilemedi: true
        default: false
        }
    }

    var body: some View {
        VStack(spacing: olcu.tuglaAraligi) {
            ZStack {
                if yuklendi != true {
                    ParcaYerTutucu(nefes: !basarisiz)
                        .transition(.opacity)
                }
                SVGResmi(tugla.simge, boyut: olcu.parcaSimgesi, cerceve: false, yerTutucu: false,
                         bitti: { yuklendi = $0 })
                    // Simge sonradan çizilince aynı yol yeniden yüklensin.
                    .id("\(tugla.simge)|\(hazir)")
            }
            .frame(width: olcu.parcaSimgesi, height: olcu.parcaSimgesi)
            .animation(.easeOut(duration: 0.25), value: yuklendi)
            Text(tugla.metin)
                .font(Tema.Yazi.baslik(olcu.tuglaMetin, agirlik: 600))
                .foregroundStyle(Tema.Renk.murekkep)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .environment(\.locale, Locale(identifier: "nl_NL"))
            Text(tugla.anlam)
                .font(.system(size: 13))
                .foregroundStyle(Tema.Renk.soluk)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, olcu.tuglaUst)
        .padding(.horizontal, 12)
        .padding(.bottom, olcu.tuglaAlt)
        .frame(width: olcu.tuglaGenisligi)
        .background {
            ZStack {
                TuglaSekli()
                    .fill(Tema.Renk.kapak(tugla.ton))
                    .shadow(color: Color.black.opacity(renkDuzeni == .dark ? 0.30 : 0.10), radius: 9, y: 6)
                // Çıkıntıların üst ışığı (tuvaldeki inset beyaz çizgi).
                CikintiSekli()
                    .fill(LinearGradient(colors: [Color.white.opacity(renkDuzeni == .dark ? 0.12 : 0.45), .clear],
                                         startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.35)))
                TuglaSekli()
                    .stroke(Tema.Renk.murekkep.opacity(renkDuzeni == .dark ? 0.10 : 0.05), lineWidth: 0.5)
            }
        }
        .padding(.top, TuglaSekli.cikintiYuksekligi)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(tugla.metin), \(tugla.anlam)"))
    }
}

/// Tuğla gövdesi (18 pt kart köşesi) ve üstteki iki çıkıntı tek şekil: dolgu ve gölge birlikte.
/// Çıkıntılar çerçevenin üstüne taşar (yer `padding(.top, cikintiYuksekligi)` ile açılır).
private struct TuglaSekli: Shape {
    static let cikintiYuksekligi: CGFloat = KartOlcu.cikinti

    func path(in r: CGRect) -> Path {
        var p = RoundedRectangle(cornerRadius: Tema.Kose.kart, style: .continuous).path(in: r)
        p.addPath(CikintiSekli().path(in: r))
        return p
    }
}

/// Tuvaldeki çıkıntılar: 18 × 8, üst köşeleri 5, kenarlardan %28 içeride, gövdeye 1 pt biner.
private struct CikintiSekli: Shape {
    func path(in r: CGRect) -> Path {
        let w: CGFloat = 18, h: CGFloat = TuglaSekli.cikintiYuksekligi + 1
        let sekil = UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 0, bottomTrailingRadius: 0,
                                           topTrailingRadius: 5, style: .continuous)
        var p = Path()
        p.addPath(sekil.path(in: CGRect(x: r.minX + r.width * 0.28,
                                        y: r.minY - TuglaSekli.cikintiYuksekligi, width: w, height: h)))
        p.addPath(sekil.path(in: CGRect(x: r.maxX - r.width * 0.28 - w,
                                        y: r.minY - TuglaSekli.cikintiYuksekligi, width: w, height: h)))
        return p
    }
}

/// "Aynı parçalar başka yerde" çipi: 12 pt köşe, parça simgesi (varsa) ve kalın Hollandaca kelime.
private struct AileCipi: View {
    let kelime: String
    let simge: String?
    @Environment(\.kartOlcu) private var olcu

    var body: some View {
        HStack(spacing: 8) {
            if let simge {
                SVGResmi(simge, boyut: 28, cerceve: false)
            }
            Text(kelime)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Tema.Renk.murekkep)
                .environment(\.locale, Locale(identifier: "nl_NL"))
        }
        .padding(.leading, simge == nil ? 14 : 6)
        .padding(.trailing, 14)
        .frame(height: olcu.cipYuksekligi)
        .background(Tema.Renk.secili, in: RoundedRectangle(cornerRadius: Tema.Kose.cip, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Tema.Kose.cip, style: .continuous)
                .strokeBorder(Tema.Renk.ayirici, lineWidth: 0.5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(kelime))
    }
}

// MARK: - Daha fazla

private struct DahaFazlaBolumu: View {
    let kart: KartIcerigi

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let cogul = kart.cogul, !cogul.trimmingCharacters(in: .whitespaces).isEmpty {
                satir("Çoğulu") {
                    Text(cogul)
                        .font(Tema.Yazi.baslik(19, agirlik: 600))
                        .foregroundStyle(Tema.Renk.murekkep)
                        .environment(\.locale, Locale(identifier: "nl_NL"))
                }
            }
            if let ornek = kart.ornek {
                satir("Örnek cümle") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ornek.nl)
                            .font(Tema.Yazi.okuma(18))
                            .foregroundStyle(Tema.Renk.murekkep)
                            .environment(\.locale, Locale(identifier: "nl_NL"))
                        Text(ornek.tr)
                            .font(.system(size: 13))
                            .foregroundStyle(Tema.Renk.ikincil)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !kart.ayrilabilir.isEmpty {
                satir("Ayrılabilir") {
                    SarmaDuzeni(yatay: 8, dikey: 8) {
                        ForEach(Array(kart.ayrilabilir.enumerated()), id: \.offset) { _, b in
                            Text(b)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Tema.Renk.murekkep)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(Tema.Renk.secili,
                                            in: RoundedRectangle(cornerRadius: Tema.Kose.cip, style: .continuous))
                                .environment(\.locale, Locale(identifier: "nl_NL"))
                        }
                    }
                }
            }
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tema.Renk.kartYuzeyi, in: RoundedRectangle(cornerRadius: Tema.Kose.kart, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private func satir<Icerik: View>(_ ad: String, @ViewBuilder _ icerik: () -> Icerik) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(ad)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Tema.Renk.soluk)
                .frame(width: 96, alignment: .leading)
            icerik()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Köy satırı

/// Tuvaldeki "Köyünde het yakasına yerleşti" satırı (metin çekirdekten, `kartYeriSatiri`): 13 pt ikincil
/// yazı, artikel Fraunces italik ve de/het renginde; simge SF Symbol, yakadaki evde artikel renginde.
private struct KoySatiri: View {
    let satir: KartYeriSatiri
    let artikel: Artikel?
    /// İsim: simge ve vurgu artikel renginde.
    let yaka: Bool

    var body: some View {
        Label {
            metin
        } icon: {
            Image(systemName: satir.simge)
                .font(.system(size: 16))
                .foregroundStyle(yaka ? artikelRengi(artikel) : Tema.Renk.soluk)
        }
        .font(.system(size: 13))
        .foregroundStyle(Tema.Renk.soluk)
        .symbolRenderingMode(.hierarchical)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: satir.onEk + (satir.vurgu ?? "") + satir.sonEk))
    }

    private var metin: Text {
        guard let vurgu = satir.vurgu else { return Text(verbatim: satir.onEk + satir.sonEk) }
        let v = Text(verbatim: vurgu)
            .font(Tema.Yazi.baslik(15, agirlik: 500, italik: true))
            .foregroundStyle(artikelRengi(artikel))
        return Text("\(Text(verbatim: satir.onEk))\(v)\(Text(verbatim: satir.sonEk))")
    }
}

// MARK: - Hata ve notlar

/// Kart içeriği gelmediğinde anlam ve aha satırlarının yerinde sakin not ve tek eylem.
private struct KartHataGorunumu: View {
    let hata: KartHatasi
    @Environment(UygulamaDurumu.self) private var durum

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text(hata.baslik(ayarlarTamam: durum.ayarlarTamam))
            } icon: {
                Image(systemName: hata.simge)
                    .foregroundStyle(Tema.Renk.soluk)
            }
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(Tema.Renk.murekkep)
            .symbolRenderingMode(.hierarchical)
            Text(hata.metin(ayarlarTamam: durum.ayarlarTamam))
                .font(.system(size: 15))
                .foregroundStyle(Tema.Renk.ikincil)
                .fixedSize(horizontal: false, vertical: true)
            Group {
                switch hata.eylem {
                case .ayarlariAc:
                    SettingsLink {
                        Label(KartEylemi.ayarlariAc.metin, systemImage: "gearshape")
                            .font(.system(size: 13, weight: .semibold))
                    }
                case .yenidenDene:
                    Button {
                        Task { await durum.kartYenidenDene() }
                    } label: {
                        Label(KartEylemi.yenidenDene.metin, systemImage: "arrow.clockwise")
                            .font(.system(size: 13, weight: .semibold))
                    }
                }
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .padding(.top, 6)
        }
        .accessibilityElement(children: .contain)
    }
}

/// Resim dairesindeki not eylemi: Ayarlar'ı açan bağlantı ya da yeniden çizim.
private struct EylemDugmesi: View {
    let eylem: KartEylemi
    let anahtar: KelimeAnahtari
    @Environment(UygulamaDurumu.self) private var durum

    var body: some View {
        Group {
            switch eylem {
            case .ayarlariAc:
                SettingsLink {
                    Label(eylem.metin, systemImage: "gearshape")
                        .font(.system(size: 13, weight: .semibold))
                }
            case .yenidenDene:
                Button {
                    Task { await durum.yenidenCiz(anahtar) }
                } label: {
                    Label(eylem.metin, systemImage: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                }
            }
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    }
}

/// Eski resim dururken yeni çizim başarısızsa düğme satırındaki küçük not (ve varsa eylemi).
private struct NotSatiri: View {
    let not: KartNotu
    let anahtar: KelimeAnahtari
    @Environment(UygulamaDurumu.self) private var durum

    var body: some View {
        HStack(spacing: 8) {
            Label(not.metin, systemImage: not.simge)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Tema.Renk.soluk)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            switch not.eylem {
            case .ayarlariAc:
                SettingsLink { Text(KartEylemi.ayarlariAc.metin) }
                    .buttonStyle(.link)
                    .foregroundStyle(Tema.Renk.de)
                    .font(.system(size: 12.5, weight: .semibold))
            case .yenidenDene:
                Button(KartEylemi.yenidenDene.metin) {
                    Task { await durum.yenidenCiz(anahtar) }
                }
                .buttonStyle(.link)
                .foregroundStyle(Tema.Renk.de)
                .font(.system(size: 12.5, weight: .semibold))
            case nil:
                EmptyView()
            }
        }
        .symbolRenderingMode(.hierarchical)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Küçük denetimler

/// Sağ üstteki kapatma düğmesi: 40 pt etkileşimli cam daire (tuval).
private struct KapatDugmesi: View {
    let kapat: () -> Void

    var body: some View {
        Button(action: kapat) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Tema.Renk.murekkep)
                .frame(width: 40, height: 40)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .help("Kapat (Esc)")
        .accessibilityLabel(Text("Kapat"))
    }
}

/// Tuvaldeki saydam "Resmi yeniden çiz": zeminsiz kapsül; fareyle üstüne gelince ve basılınca
/// sistemdeki gibi hafif mürekkep zemini. Kapalıyken soluk.
private struct SadeDugme: ButtonStyle {
    @Environment(\.isEnabled) private var etkin

    func makeBody(configuration: Configuration) -> some View {
        SadeDugmeGovdesi(configuration: configuration, etkin: etkin)
    }

    private struct SadeDugmeGovdesi: View {
        let configuration: ButtonStyleConfiguration
        let etkin: Bool
        @State private var ustunde = false

        var body: some View {
            configuration.label
                .foregroundStyle(Tema.Renk.ikincil.opacity(etkin ? 1 : 0.45))
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background {
                    Capsule().fill(Tema.Renk.murekkep.opacity(
                        !etkin ? 0 : configuration.isPressed ? 0.10 : ustunde ? 0.05 : 0))
                }
                .contentShape(Capsule())
                .onHover { ustunde = $0 }
                .animation(Tema.Hareket.dokunus, value: ustunde)
                .animation(Tema.Hareket.dokunus, value: configuration.isPressed)
        }
    }
}

// MARK: - Sarma düzeni

/// Soldan sağa dizer, sığmayınca alt satıra geçer (tuvaldeki flex-wrap); satırdaki öğeler dikeyde
/// ortalanır.
struct SarmaDuzeni: Layout {
    var yatay: CGFloat
    var dikey: CGFloat

    private struct Satir {
        var ogeler: [Int] = []
        var genislik: CGFloat = 0
        var yukseklik: CGFloat = 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let (satirlar, _) = diz(proposal.width ?? .infinity, subviews)
        let w = satirlar.map(\.genislik).max() ?? 0
        let h = satirlar.map(\.yukseklik).reduce(0, +) + dikey * CGFloat(max(satirlar.count - 1, 0))
        return CGSize(width: w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (satirlar, boyutlar) = diz(bounds.width, subviews)
        var y = bounds.minY
        for s in satirlar {
            var x = bounds.minX
            for i in s.ogeler {
                let b = boyutlar[i]
                subviews[i].place(at: CGPoint(x: x, y: y + (s.yukseklik - b.height) / 2),
                                  proposal: ProposedViewSize(b))
                x += b.width + yatay
            }
            y += s.yukseklik + dikey
        }
    }

    private func diz(_ enGenis: CGFloat, _ subviews: Subviews) -> ([Satir], [CGSize]) {
        var boyutlar: [CGSize] = []
        var satirlar: [Satir] = []
        var s = Satir()
        for (i, alt) in subviews.enumerated() {
            var b = alt.sizeThatFits(.unspecified)
            if b.width > enGenis { b = alt.sizeThatFits(ProposedViewSize(width: enGenis, height: nil)) }
            boyutlar.append(b)
            let gerek = s.ogeler.isEmpty ? b.width : s.genislik + yatay + b.width
            if !s.ogeler.isEmpty && gerek > enGenis {
                satirlar.append(s)
                s = Satir()
            }
            s.genislik = s.ogeler.isEmpty ? b.width : s.genislik + yatay + b.width
            s.yukseklik = max(s.yukseklik, b.height)
            s.ogeler.append(i)
        }
        if !s.ogeler.isEmpty { satirlar.append(s) }
        return (satirlar, boyutlar)
    }
}
#endif
