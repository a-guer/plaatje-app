#if os(macOS)
import PlaatjeCore
import SwiftUI

/// Günün hikâyesi (tuvaldeki `Hikaye.dc.html`): Ayşe'nin dört karelik hikâyesi, resimli altyazılar ve sağda
/// "Bu hikâye senin kelimelerinle" cam kartı. Bütün metinler ve kararlar çekirdektendir; görünüm yalnız çizer.
///
/// - Türkçe varsayılan olarak görünmez: "Türkçesini göster" başlığın ve altyazıların Türkçesini yay ile açar. Seçim
///   yalnız bu görünümde durur, her açılışta kapalı başlar ve diske yazılmaz.
/// - Dinle dört altyazıyı okur (`hikayeDinle`, K10); okunan sözcük vurgulanır, okunan karenin çevresinde amber halka.
///   Boşluk yalnız görünüm odaktayken çalışır (R3-23). Esc önce ses rehberini kapatır, yoksa okumayı durdurur.
/// - Hollandaca ses yoksa ses rehberi Dinle'nin altında pencere içi katmandır (R4-2, R3-7: açılır pencere değil).
/// - Görünüm açılınca hikâye sürdürülür ve bir denetim yapılır. "Hikâyeler şu an açılamıyor" yalnız bu ilk denetim
///   bittikten sonra görünür (karar o ana dek "yüklenmedi"dir); öbür durumlar, "hazırlanıyor" dahil, hemen görünür.
struct HikayeGorunumu: View {
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    /// "Türkçesini göster" açık mı (yalnız bellekte).
    @State private var turkce: Bool
    /// Görünümün ilk `hikayeyiSurdur` + `hikayeyiDenetle` turu bitti.
    @State private var ilkDenetimBitti = false
    @FocusState private var odakta: Bool

    /// `turkceBaslangic`: ekran görüntüsü `hikaye-turkce` Türkçe açık başlar.
    init(turkceBaslangic: Bool = false) {
        _turkce = State(initialValue: turkceBaslangic)
    }

    /// Geçişin anahtarı: durumun türü (hikâyenin kendisi değil; kareler kendi geçişleriyle gelir).
    private var ekranTuru: String {
        if case .hikaye(let h) = durum.hikayeEkranDurumu { return "hikaye:\(h.id)" }
        return hikayeEkranAdi(durum.hikayeEkranDurumu)
    }

    private var gecikti: Bool { durum.hikayeEkranDurumu == .bos(.gecikti) }

    /// Dört karenin durumu: değişince (bir kare çizildi ya da çizilemedi) "okundu" yeniden denetlenir (K7).
    private var okunmaAnahtari: OkunmaAnahtari {
        OkunmaAnahtari(hikaye: durum.hikayeDosyasi.gecerli?.id,
                       kareler: (1...HikayeKurali.kareSayisi).map { durum.kareDurumu($0) })
    }

    var body: some View {
        let ekran = durum.hikayeEkranDurumu
        ZStack {
            if hikayeEkraniGosterilir(ekran, ilkDenetimBitti: ilkDenetimBitti) {
                icerik(ekran)
                    .id(ekranTuru)
                    .transition(hareketiAzalt ? .opacity : .opacity.combined(with: .scale(scale: 0.985)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: ekranTuru)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: ilkDenetimBitti)
        // Ses rehberi (Hollandaca ses yok): pencere içi cam katman, Dinle'nin altında.
        .overlayPreferenceValue(SesRehberiCapasi.self) { capalar in
            if durum.sesRehberiYeri == .hikaye, durum.seslendirici.rehber == .sesYok {
                SesRehberiKatmani(yer: .hikaye, rehber: .sesYok, capalar: capalar, kapat: rehberiKapat)
                    .transition(.opacity)
            }
        }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.sesRehberiYeri)
        .focusable()
        .focusEffectDisabled()
        .focused($odakta)
        // Boşluk Dinle'yi başlatır, duraklatır, sürdürür: yalnız görünüm odaktayken ve çıplak Boşluk'ta.
        .onKeyPress(.space, phases: .down) { tus in
            guard tus.modifiers.isDisjoint(with: [.shift, .option, .command, .control]) else { return .ignored }
            durum.hikayeDinle()
            return .handled
        }
        .onKeyPress(.escape) {
            if durum.sesRehberiYeri != nil {
                rehberiKapat()
                return .handled
            }
            guard durum.seslendirici.dinleme.durum != .durgun else { return .ignored }
            durum.seslendirici.durdur()
            return .handled
        }
        .onAppear { odakta = true }
        // Açılış: diskteki hikâye ve kareleri, sonra bir denetim (K1). Denetim Sonnet'i beklese de görünüm gizli
        // kalmaz (`hikayeEkraniGosterilir`); yalnız kapalı defterin notu bu turun sonunu bekler.
        .task {
            await durum.hikayeyiSurdur()
            await durum.hikayeyiDenetle()
            ilkDenetimBitti = true
        }
        // Gecikti (R4-14): son başarısızlık + 15 dk'da bir kez yeniden denenir. Deneme yeniden başarısız olursa
        // ekran "hazırlanıyor"dan geçip yeniden "gecikti" olur ve bu görev yeni zamanla yeniden kurulur.
        .task(id: gecikti) {
            guard gecikti else { return }
            let basarisizlar = await durum.hikaye.basarisizlar()
            guard let zaman = hikayeYenidenDenemeZamani(basarisizlar: basarisizlar, simdi: Date(),
                                                        takvim: .current) else { return }
            let kalan = zaman.timeIntervalSinceNow
            if kalan > 0 { try? await Task.sleep(for: .seconds(kalan)) }
            guard !Task.isCancelled else { return }
            await durum.hikayeyiDenetle()
        }
        // Hikâye görünürken dört karenin her biri çizilmiş ya da çizilemediyse "okundu" (K7; ekran modunda yok,
        // örnek modunda yalnız bellekte).
        .task(id: okunmaAnahtari) {
            guard case .hikaye = durum.hikayeEkranDurumu else { return }
            durum.hikayeOkundu()
        }
        // Ses indi: açık rehber kapanır.
        .onChange(of: durum.seslendirici.rehber) { _, yeni in
            if yeni != .sesYok, durum.sesRehberiYeri == .hikaye { durum.sesRehberiYeri = nil }
        }
        // Bölümden çıkınca okuma durur ve rehber kapanır.
        .onDisappear {
            durum.seslendirici.durdur()
            if durum.sesRehberiYeri != nil { durum.sesRehberiYeri = nil }
        }
    }

    // MARK: Durumlar

    @ViewBuilder
    private func icerik(_ ekran: HikayeEkrani) -> some View {
        switch ekran {
        case .hikaye(let h):
            HikayeSayfasi(hikaye: h, turkce: $turkce)
        case .hazirlaniyor:
            BosDurum(simge: HikayeMetni.hazirlaniyorSimge, baslik: HikayeMetni.hazirlaniyorBaslik,
                     aciklama: HikayeMetni.hazirlaniyorAciklama) {
                KalemCizgisi()
                    .frame(width: 120, height: 44)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .bos(let b):
            let m = hikayeBosMetni(b)
            BosDurum(simge: m.simge, baslik: m.baslik, aciklama: m.aciklama) {
                if m.okumayaGit {
                    Button(action: okumayaGit) {
                        Label(HikayeMetni.okumayaGit, systemImage: "book.pages")
                    }
                    .buttonStyle(HikayeKapsulBicimi(tur: .murekkep))
                }
                if m.ayarlariAc {
                    SettingsLink {
                        Label(HikayeMetni.ayarlariAc, systemImage: "gearshape")
                    }
                    .buttonStyle(HikayeKapsulBicimi(tur: .murekkep))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func okumayaGit() {
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { durum.okuyaGit() }
    }

    private func rehberiKapat() {
        durum.sesRehberiYeri = nil
        Task { @MainActor in odakta = true }
    }
}

/// `okunmaAnahtari`: hikâye ve dört karenin durumu.
private struct OkunmaAnahtari: Equatable {
    let hikaye: UUID?
    let kareler: [CizimDurumu]
}

// MARK: - Hikâye sayfası

/// Kaydırmalı içerik (iç boşluk 26/28/28): başlık bloğu, kareler ızgarası ve kelime kartı. Yerleşim çekirdekten
/// (`HikayeDuzeni`, R4-29): içerik alanı ≥ 1000 pt ise ızgara ve kart yan yana, değilse kart ızgaranın altında.
private struct HikayeSayfasi: View {
    let hikaye: Hikaye
    @Binding var turkce: Bool
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        GeometryReader { g in
            let duzen = HikayeDuzeni(icerikGenisligi: Double(g.size.width))
            ScrollViewReader { kaydirma in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        HikayeBasligi(hikaye: hikaye, turkce: $turkce)
                        if duzen.yanYana {
                            HStack(alignment: .top, spacing: CGFloat(HikayeDuzeni.ara)) {
                                KareIzgarasi(hikaye: hikaye, turkce: turkce)
                                    .frame(width: CGFloat(duzen.izgara))
                                HikayeKelimeKarti(hikaye: hikaye)
                                    .frame(width: CGFloat(duzen.kart))
                            }
                        } else {
                            KareIzgarasi(hikaye: hikaye, turkce: turkce)
                                .frame(width: CGFloat(duzen.izgara))
                            HikayeKelimeKarti(hikaye: hikaye)
                                .frame(width: CGFloat(duzen.kart))
                        }
                    }
                    .padding(.top, 26)
                    .padding(.horizontal, CGFloat(HikayeDuzeni.yanPay))
                    .padding(.bottom, 28)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.automatic)
                .background { OkunanKareTakibi(hikaye: hikaye, kaydirma: kaydirma) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(hikaye.baslik))
    }
}

/// Kare hücresinin kaydırma kimliği. Dize: altyazı resimlerinin `Int` kimlikleriyle karışmaz.
private func kareKimligi(_ no: Int) -> String { "hikaye-kare-\(no)" }

/// Dinle okurken sayfa okunan kareyi izler (I2): okunan kare değişince o kare en az kaydırmayla tümüyle görünür
/// olur (`anchor: nil`; ilk sıradaki kare okunurken başlık yerinde kalır). Yay; "Hareketi azalt"ta animasyonsuz,
/// sessiz bir atlama (Oku'daki otomatik kaydırma gibi). Okunan sözcüğü yalnız bu küçük görünüm okur; böylece
/// sayfanın kendisi her sözcükte yeniden çizilmez.
private struct OkunanKareTakibi: View {
    let hikaye: Hikaye
    let kaydirma: ScrollViewProxy
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        let okunanKare = durum.seslendirici.dinleme.okunan.flatMap { altyaziKaresi(hikaye, belirtec: $0) }
        Color.clear
            .accessibilityHidden(true)
            .onChange(of: okunanKare) { _, yeni in
                guard let yeni else { return }
                withAnimation(hareketiAzalt ? nil : Tema.Hareket.yay) {
                    kaydirma.scrollTo(kareKimligi(yeni), anchor: nil)
                }
            }
    }
}

/// Üst satır (13 pt yarı kalın, soluk), Hollandaca başlık (Fraunces 40), açıkken Türkçesi (15 pt italik) ve sağda
/// Dinle ile "Türkçesini göster". Başlık ve düğmeler bir satıra sığmazsa düğmeler başlığın altına iner (tuvaldeki
/// `flex-wrap`).
private struct HikayeBasligi: View {
    let hikaye: Hikaye
    @Binding var turkce: Bool
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: 14) {
                basliklar(sar: false)
                Spacer(minLength: 0)
                dugmeler
            }
            VStack(alignment: .leading, spacing: 14) {
                basliklar(sar: true)
                dugmeler
            }
        }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: turkce)
    }

    private func basliklar(sar: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(hikayeUstSatiri(hikaye, bugun: Zamanlayici.gun(Date(), takvim: .current), takvim: .current))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Tema.Renk.soluk)
            Text(hikaye.baslik)
                .font(Tema.Yazi.baslik(40))
                .kerning(-0.4)
                .foregroundStyle(Tema.Renk.murekkep)
                .fixedSize(horizontal: !sar, vertical: true)
                .environment(\.locale, Locale(identifier: "nl_NL"))
                .accessibilityAddTraits(.isHeader)
            if turkce {
                Text(hikaye.baslikTr)
                    .font(.system(size: 15).italic())
                    .foregroundStyle(Tema.Renk.ikincil)
                    .fixedSize(horizontal: !sar, vertical: true)
                    .transition(hareketiAzalt ? .opacity : .offset(y: -6).combined(with: .opacity))
            }
        }
    }

    private var dugmeler: some View {
        GlassEffectContainer(spacing: 14) {
            HStack(spacing: 14) {
                dinleDugmesiGorunumu
                turkceDugmesi
            }
        }
        .fixedSize()
    }

    /// Dinle: Oku araç çubuğundaki Dinle gibi; okurken belirgin ve yanında dalgalanan hoparlör. Ad ve simge
    /// `dinleDugmesi`'nden. Ses rehberi bu düğmenin altına çapalanır (`.hikaye`).
    private var dinleDugmesiGorunumu: some View {
        let dinleme = durum.seslendirici.dinleme.durum
        let d = dinleDugmesi(dinleme)
        let okunuyor = dinleme == .okunuyor
        return Button { durum.hikayeDinle() } label: {
            HStack(spacing: 7) {
                if okunuyor {
                    Image(systemName: "speaker.wave.2")
                        .symbolEffect(.variableColor.iterative, isActive: !hareketiAzalt)
                        .transition(.opacity)
                        .accessibilityHidden(true)
                }
                Label(d.ad, systemImage: d.simge)
                    .contentTransition(.opacity)
            }
            .lineLimit(1)
            .fixedSize()
        }
        .buttonStyle(HikayeKapsulBicimi(tur: .cam(vurgulu: okunuyor)))
        .anchorPreference(key: SesRehberiCapasi.self, value: .bounds) { [.hikaye: $0] }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: dinleme)
        .help("\(d.ad) · Boşluk")
        .accessibilityLabel(Text(d.ad))
    }

    private var turkceDugmesi: some View {
        Button {
            withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { turkce.toggle() }
        } label: {
            Label(turkce ? HikayeMetni.turkceGizle : HikayeMetni.turkceGoster, systemImage: "character.bubble")
                .contentTransition(.opacity)
        }
        .buttonStyle(HikayeKapsulBicimi(tur: .cam(vurgulu: false)))
        .accessibilityAddTraits(turkce ? .isSelected : [])
    }
}

// MARK: - Kareler

/// İki sütun, en çok 700 pt; dikey 18, yatay 22 boşluk. Her hücre kare ve altında 10 pt boşlukla altyazı.
private struct KareIzgarasi: View {
    let hikaye: Hikaye
    let turkce: Bool
    @Environment(UygulamaDurumu.self) private var durum

    private static var sutunlar: [GridItem] {
        [GridItem(.flexible(), spacing: 22, alignment: .top), GridItem(.flexible(), alignment: .top)]
    }

    var body: some View {
        let anlik = durum.anlik, siklik = durum.siklik
        // Bilinen kelime resim taşımaz, diğerleri tek boyda (K6).
        let gruplar = altyaziParcalari(hikaye, kelimeler: durum.kelimeler) {
            hikayeDestegi(anlik.durum($0.id, siklik: siklik))
        }
        let okunan = durum.seslendirici.dinleme.okunan
        let okunanKare = okunan.flatMap { altyaziKaresi(hikaye, belirtec: $0) }
        LazyVGrid(columns: Self.sutunlar, alignment: .leading, spacing: 18) {
            ForEach(1...HikayeKurali.kareSayisi, id: \.self) { no in
                KareHucresi(no: no,
                            kare: hikaye.kareler.indices.contains(no - 1)
                                ? hikaye.kareler[no - 1] : HikayeKaresi(nl: "", tr: "", sahne: ""),
                            parcalar: gruplar.indices.contains(no - 1) ? gruplar[no - 1] : [],
                            hal: kareHali(durum.kareDurumu(no)),
                            okunuyor: okunanKare == no, okunan: okunan, turkce: turkce)
                    .id(kareKimligi(no))
            }
        }
        // Altyazı resimleri okuyucudaki gibi (koyu görünümde halka sayfaya gömülür).
        .environment(\.okumaResmi, true)
    }
}

/// Kare ve altyazısı. VoiceOver için tek öğe: "Kare N. <Hollandaca>" (Türkçe açıksa Türkçesi de); resimsiz hâlde
/// değer olarak hâlin metni. Notun eylemi VoiceOver eylemi olarak da durur.
private struct KareHucresi: View {
    let no: Int
    let kare: HikayeKaresi
    let parcalar: [OkumaParcasi]
    let hal: KareHali
    let okunuyor: Bool
    let okunan: Int?
    let turkce: Bool
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.openSettings) private var ayarlariAc

    private var halMetni: String {
        switch hal {
        case .resim: ""
        case .sirada: HikayeMetni.siradaMetni
        case .ciziliyor: HikayeMetni.ciziliyorMetni
        case .not(let n): n.metin
        }
    }

    private var eylem: KartEylemi? {
        if case .not(let n) = hal { return n.eylem }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            KareGorunumu(no: no, hal: hal, okunuyor: okunuyor)
            AltyaziGorunumu(parcalar: parcalar, tr: kare.tr, turkce: turkce, okunan: okunan)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(kareErisimEtiketi(no: no, kare: kare, turkce: turkce)))
        .accessibilityValue(Text(halMetni))
        .accessibilityAddTraits(.isImage)
        .accessibilityActions {
            switch eylem {
            case .ayarlariAc:
                Button(KartEylemi.ayarlariAc.metin) { ayarlariAc() }
            case .yenidenDene:
                Button(KartEylemi.yenidenDene.metin) {
                    Task { await durum.kareyiYenidenCiz(no) }
                }
            case nil:
                EmptyView()
            }
        }
    }
}

// MARK: - Kelime kartı

/// Sağdaki cam kart (en az 260 pt, 26 köşe, iç boşluk 20): Fraunces 20 başlık, açıklama, 5 sütunlu daire resim
/// ızgarası (64 pt istek), "Bitti, köye bak" ve yarın notu.
private struct HikayeKelimeKarti: View {
    let hikaye: Hikaye
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    private static var sutunlar: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 8), count: 5) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(HikayeMetni.kenarBaslik)
                .font(Tema.Yazi.baslik(20, agirlik: 600))
                .foregroundStyle(Tema.Renk.murekkep)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(hikayeKelimeMetni(sayi: hikaye.kelimeler.count, pencere: hikaye.pencere))
                .font(.system(size: 14))
                .foregroundStyle(Tema.Renk.ikincil)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: Self.sutunlar, spacing: 8) {
                ForEach(hikaye.kelimeler, id: \.self) { a in
                    KelimeResmi(anahtar: a, yol: durum.kelimeler[a]?.guncelCizim?.dosya)
                }
            }
            .environment(\.locale, Locale(identifier: "nl_NL"))
            Button(action: koyeBak) {
                Text(HikayeMetni.bittiDugmesi)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(HikayeKapsulBicimi(tur: .murekkep))
            Text(HikayeMetni.yarinNotu)
                .font(.system(size: 12))
                .foregroundStyle(Tema.Renk.soluk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .camYuzey(RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous))
        .shadow(color: Color.black.opacity(0.08), radius: 20, y: 10)
        .accessibilityElement(children: .contain)
    }

    private func koyeBak() {
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { durum.bolum = .koy }
    }
}

/// Kartın daire resmi: 64 pt bitmap istenir, hücre genişliğine ölçeklenir. VoiceOver etiketi Hollandaca lemma.
private struct KelimeResmi: View {
    let anahtar: KelimeAnahtari
    let yol: String?

    private static let istek: CGFloat = 64

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                GeometryReader { g in
                    SVGResmi(yol, boyut: Self.istek)
                        .scaleEffect(g.size.width / Self.istek)
                        .frame(width: g.size.width, height: g.size.height)
                }
            }
            .help(Text(anahtar.lemma))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(anahtar.lemma))
            .accessibilityAddTraits(.isImage)
    }
}

// MARK: - Kapsül düğme

/// 44 pt kapsül: cam (Dinle, Türkçesini göster; okurken düğme renginde cam) ya da mürekkep dolgulu (Bitti,
/// Okumaya git). Üstüne gelince hafif ton, basılınca koyulaşır ve hafifçe küçülür ("Hareketi azalt"ta yalnız ton).
/// "Saydamlığı azalt"ta cam opak yüzeydir (`camYuzey`); belirgin cam o zaman düz dolguya döner.
private struct HikayeKapsulBicimi: ButtonStyle {
    enum Tur: Equatable { case cam(vurgulu: Bool), murekkep }
    let tur: Tur

    func makeBody(configuration: Configuration) -> some View {
        Govde(etiket: configuration.label, basili: configuration.isPressed, tur: tur)
    }

    private struct Govde<Etiket: View>: View {
        let etiket: Etiket
        let basili: Bool
        let tur: Tur
        @State private var uzerinde = false
        @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
        @Environment(\.accessibilityReduceTransparency) private var saydamligiAzalt
        @Environment(\.isEnabled) private var etkin

        /// Açık yazı: mürekkep dolgu ya da belirgin cam.
        private var acikYazi: Bool {
            switch tur {
            case .murekkep: true
            case .cam(let vurgulu): vurgulu
            }
        }

        private var dolu: Bool {
            switch tur {
            case .murekkep: true
            case .cam(let vurgulu): vurgulu && saydamligiAzalt
            }
        }

        private var ton: Color {
            if acikYazi {
                return basili ? Color.black.opacity(0.14) : Color.white.opacity(uzerinde ? 0.08 : 0)
            }
            return Tema.Renk.murekkep.opacity(basili ? 0.10 : (uzerinde ? 0.05 : 0))
        }

        var body: some View {
            let govde = etiket
                .font(.system(size: 14, weight: tur == .murekkep ? .semibold : .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(acikYazi ? Tema.Renk.halka : Tema.Renk.murekkep)
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .contentShape(Capsule())
            Group {
                if dolu {
                    govde.background(Capsule().fill(Tema.Renk.dugme))
                } else {
                    govde.camYuzey(Capsule(), ton: acikYazi ? Tema.Renk.dugme : nil)
                }
            }
            .overlay { Capsule().fill(ton).allowsHitTesting(false) }
            .scaleEffect(basili && !hareketiAzalt ? 0.97 : 1)
            .opacity(etkin ? 1 : 0.5)
            .onHover { uzerinde = $0 }
            .animation(Tema.Hareket.dokunus, value: uzerinde)
            .animation(Tema.Hareket.dokunus, value: basili)
        }
    }
}
#endif
