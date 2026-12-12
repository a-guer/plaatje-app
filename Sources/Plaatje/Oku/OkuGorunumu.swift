#if os(macOS)
import PlaatjeCore
import SwiftUI

/// Oku (tuvaldeki `Main.dc.html`): sıcak zemin üstünde cam araç çubuğu ve kâğıt sayfa. Sayfadaki
/// sözcükler tanındıkça bilinen kelimelerin üstünde küçük yuvarlak resimler durur; okurken Türkçe
/// çeviri görünmez. ←/→ sayfa çevirir; okunan sayfa `Metin.sonSayfa` olarak saklanır.
struct OkuGorunumu: View {
    let metinID: UUID
    @Environment(UygulamaDurumu.self) private var durum

    var body: some View {
        if let metin = durum.metinler.first(where: { $0.id == metinID }) {
            OkuEkrani(metin: metin)
        } else {
            BosDurum(simge: "book.pages",
                     baslik: "Bu metin artık yok",
                     aciklama: "Kitaplık'tan başka bir metin seç ya da yeni bir metin yapıştır.")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Kâğıdın en çok genişliği ve araç çubuğunun yüksekliği (tuval).
@MainActor
private enum OkuOlcu {
    static let kagitGenisligi: CGFloat = 820
    static let metinGenisligi: CGFloat = 660
    static let cubukYuksekligi: CGFloat = 56
    static let yanPay: CGFloat = 24
    /// Araç çubuğunun altı ile kâğıdın üstü arası.
    static let cubukAltPayi: CGFloat = 22
    static var kagidaKadar: CGFloat { AnaGorunum.kenarPayi + cubukYuksekligi + cubukAltPayi }
}

private struct OkuEkrani: View {
    let metin: Metin
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @AppStorage("okumaYaziBoyutu") private var kayitliBoyut: Double = Double(OkumaOlculeri.varsayilan)
    /// Son sayfa çevirme yönü (+1 ileri, −1 geri): geçişin hangi yandan geleceği.
    @State private var yon = 1
    @FocusState private var odakta: Bool
    /// Okuma alanının yüksekliği: kartın üst kenarı buna göre yerleşir.
    @State private var alanYuksekligi: CGFloat = 0
    /// Gösterilen sayfanın kolay sürümü hazırlanıyor (araç çubuğundaki "Kolay" parçasında gösterge).
    @State private var kolayHazirlaniyor = false
    /// E-kitabın bölüm listesi açık mı (pencere içi katman, R4-17). Ekran görüntüsünde `oku-kitap-bolumler` açık başlar.
    @State private var bolumListesiAcik = Baslatma.simdiki.ekran == .okuKitapBolumler

    private var sayfa: Int {
        metin.sayfalar.indices.contains(metin.sonSayfa) ? metin.sonSayfa : 0
    }

    /// Ekran görüntüsü modunda `--yazi` (yoksa varsayılan); ayarlara yazılmaz.
    private var yaziBoyutu: CGFloat {
        if durum.ekranModu { return Baslatma.simdiki.yazi ?? OkumaOlculeri.varsayilan }
        let b = CGFloat(kayitliBoyut)
        return OkumaOlculeri.boyutlar.contains(b) ? b : OkumaOlculeri.varsayilan
    }

    private var kartAcik: Bool { durum.acikKart != nil }

    /// Açık sayfanın bölümü (1 tabanlı); bölümsüz metinde nil. Değişince yalnız o bölüm çözülür (K9).
    private var bolumNo: Int? { bolumBul(metin, sayfa: sayfa)?.no }

    /// Araç çubuğundaki "Bunun %x'ini anlıyorsun": kolay modda kolay yüzde (R3-5); metnin henüz kolay
    /// sayfası yoksa (ilk sayfa hazırlanırken asıl metin okunur) asıl yüzde.
    private var yuzde: Int? {
        if metin.kolayGorunum == true, let k = durum.kolayAnlayislari[metin.id] { return k.anlayis.yuzde }
        return durum.metinAnlayislari[metin.id]?.anlayis.yuzde
    }

    var body: some View {
        ZStack {
            okuyucu
                // Kart açıkken sayfa ve araç çubuğu kendi içlerinde bulanıklaşır; tıklama ve fare
                // kartın zeminine (sıcak örtü) gider.
                .environment(\.kartAcik, kartAcik)
                .allowsHitTesting(!kartAcik)
                .accessibilityHidden(kartAcik)

            if let anahtar = durum.acikKart {
                KartZemini(kapat: kartiKapat)
                    .transition(.opacity)
                KelimeKarti(anahtar: anahtar, alanYuksekligi: alanYuksekligi, kapat: kartiKapat)
                    .padding(.horizontal, 24)
                    .transition(kartGecisi)
                    .zIndex(1)
            }
        }
        // Ses rehberi (Hollandaca ses yok): pencere içi cam katman, açan düğmenin altında; kartın da üstünde.
        .overlayPreferenceValue(SesRehberiCapasi.self) { capalar in
            if let yer = durum.sesRehberiYeri, durum.seslendirici.rehber == .sesYok {
                SesRehberiKatmani(yer: yer, rehber: .sesYok, capalar: capalar, kapat: rehberiKapat)
                    .transition(.opacity)
            }
        }
        // E-kitabın bölüm listesi: pencere içi cam katman, araç çubuğundaki bölüm satırının hemen altında (R4-17).
        .overlayPreferenceValue(BolumListesiCapasi.self) { capa in
            if bolumListesiAcik, let capa, !kartAcik {
                BolumListesiKatmani(satirlar: bolumListesi(metin, acikSayfa: sayfa), capa: capa,
                                    sec: bolumeGit, kapat: bolumListesiniKapat)
                    .transition(.opacity)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { alanYuksekligi = $0 }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: kartAcik)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.sesRehberiYeri)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: bolumListesiAcik)
        .environment(\.okumaResmi, true)
        // Metin açılınca sayfaları bir kez çözülür (yüzde için, K11): bölümsüz metinde hepsi, e-kitapta açık
        // bölüm (K9); bağlantı sonradan kurulursa o zaman. E-kitapta okur başka bir bölüme geçince o bölüm.
        .task(id: durum.ayarlarTamam) { durum.butunSayfalariCozdur(metin, acikSayfa: sayfa) }
        .onChange(of: bolumNo) { durum.butunSayfalariCozdur(metin, acikSayfa: sayfa) }
        // Kart açılınca okuma duraklar; kapanınca kendiliğinden sürmez, düğme "Devam et" der (R3-30).
        // Kart kapanınca odak okuyucuya döner: ←/→ yeniden sayfa çevirir.
        .onChange(of: kartAcik) { _, acik in
            if acik { durum.seslendirici.duraklat() } else { odagaDon() }
        }
        // Sayfa çevrilince ve Oku'dan çıkınca (metin değişince görünüm `.id` ile yenilenir) okuma durur.
        .onChange(of: sayfa) { okumayiBitir() }
        .onDisappear { okumayiBitir() }
        // Ses indi (rehber artık "ses yok" değil): açık rehber kapanır, bir daha kendiliğinden açılmaz.
        .onChange(of: durum.seslendirici.rehber) { _, yeni in
            if yeni != .sesYok, durum.sesRehberiYeri != nil { durum.sesRehberiYeri = nil }
        }
        // Çeviri baloncuğu kapanınca (düğme, Esc, kâğıda tıklama) odak okuyucuya döner.
        .onChange(of: durum.acikCeviri == nil) { _, kapali in
            if kapali, !kartAcik { odagaDon() }
        }
    }

    /// Sayfa çevrilince ve Oku'dan çıkınca: okuma durur, rehber ve çeviri baloncuğu kapanır.
    private func okumayiBitir() {
        durum.seslendirici.durdur()
        if durum.sesRehberiYeri != nil { durum.sesRehberiYeri = nil }
        durum.ceviriyiKapat()
    }

    private func rehberiKapat() {
        durum.sesRehberiYeri = nil
        if !kartAcik { odagaDon() }
    }

    private func bolumListesiniAc() {
        guard !kartAcik else { return }
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { bolumListesiAcik = true }
    }

    private func bolumListesiniKapat() {
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { bolumListesiAcik = false }
        if !kartAcik { odagaDon() }
    }

    /// Listeden seçilen bölümün ilk sayfasına yay ile atlar (konum `sonSayfaKaydet` ile kaydedilir) ve listeyi kapatır.
    private func bolumeGit(_ s: BolumSatiri) {
        bolumListesiniKapat()
        let hedef = s.sayfa - 1
        guard hedef != sayfa, metin.sayfalar.indices.contains(hedef) else { return }
        yon = hedef > sayfa ? 1 : -1
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) {
            durum.sonSayfaKaydet(metin.id, sayfa: hedef)
        }
    }

    private var okuyucu: some View {
        ZStack(alignment: .top) {
            ZStack {
                SayfaGorunumu(metin: metin, sayfa: sayfa, yaziBoyutu: yaziBoyutu,
                              kolayHazirlaniyor: $kolayHazirlaniyor,
                              cevir: { _ = cevir($0) },
                              kitapliga: { kitapliga() })
                    .id(sayfa)
                    .transition(sayfaGecisi)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            AracCubugu(baslik: metin.baslik, sayfa: sayfa, toplam: max(metin.sayfalar.count, 1),
                       yuzde: yuzde, yuzdeNotu: kitapYuzdeNotu(metin, durum.metinAnlayislari[metin.id]),
                       bolumKonumu: bolumKonumu(metin, sayfa: sayfa), bolumListesiAcik: bolumListesiAcik,
                       bolumListesiniAc: bolumListesiniAc,
                       dinleme: durum.seslendirici.dinleme.durum, dinle: { durum.dinleDugmesineBasildi() },
                       kolayAcik: metin.kolayGorunum == true, kolayHazirlaniyor: kolayHazirlaniyor,
                       kolayDegistir: { durum.kolayGorunumu(metin.id, $0) },
                       yaziBoyutu: $kayitliBoyut, odagaDon: odagaDon)
                .padding(.top, AnaGorunum.kenarPayi)
                .padding(.horizontal, OkuOlcu.yanPay)
        }
        .focusable(!kartAcik)
        .focusEffectDisabled()
        .focused($odakta)
        .onKeyPress(.rightArrow) { cevir(1) ? .handled : .ignored }
        .onKeyPress(.leftArrow) { cevir(-1) ? .handled : .ignored }
        // Boşluk Dinle'yi başlatır, duraklatır, sürdürür (K8, R3-23): yalnız okuyucu odaktayken (hiçbir
        // metin alanı etkin değil). Sayfayı kaydırmaz.
        .onKeyPress(.space, phases: .down) { tus in
            // Yalnız çıplak Boşluk (⇧/⌥/⌘/⌃ ile değil; Caps Lock engel olmaz).
            guard tus.modifiers.isDisjoint(with: [.shift, .option, .command, .control]) else { return .ignored }
            durum.dinleDugmesineBasildi()
            return .handled
        }
        // Esc sırası (R3-23, K8): kart kendi "Okumaya dön"üyle kapanır (okuyucu o an odakta değildir); kart
        // yoksa açık ses rehberi, sonra bölüm listesi (R4-17), sonra çeviri baloncuğu, o da yoksa sesli okuma durur.
        .onKeyPress(.escape) {
            if durum.sesRehberiYeri != nil {
                rehberiKapat()
                return .handled
            }
            if bolumListesiAcik {
                bolumListesiniKapat()
                return .handled
            }
            if durum.acikCeviri != nil {
                durum.ceviriyiKapat()
                return .handled
            }
            guard durum.seslendirici.dinleme.durum != .durgun else { return .ignored }
            durum.seslendirici.durdur()
            return .handled
        }
        .onAppear { odakta = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(metin.baslik))
    }

    /// Kart açılışı: yay ile ölçek 0,96 → 1 ve solma; "Hareketi azalt" açıkken yalnız solma.
    private var kartGecisi: AnyTransition {
        hareketiAzalt ? .opacity : .scale(scale: 0.96).combined(with: .opacity)
    }

    private func kartiKapat() {
        durum.kartKapat()
    }

    /// Okuyucuya klavye odağı (kart kapanınca, yazı boyutu penceresi kapanınca). Görünüm
    /// güncellemesi bitince verilir: kapanan görünüm odağı bırakmış olur.
    private func odagaDon() {
        Task { @MainActor in odakta = true }
    }

    /// Gelen sayfa çevirme yönünden kayarak gelir; giden sayfa yerinde hafifçe küçülüp solar.
    /// Gidenin geçişi yöne bağlı değildir: giden görünüm geçişini önceki çizimden taşır, yöne
    /// bağlı olsaydı ilk geri dönüşte eski yöne kayardı.
    private var sayfaGecisi: AnyTransition {
        if hareketiAzalt { return .opacity }
        let kayma: CGFloat = 28
        return .asymmetric(insertion: .offset(x: kayma * CGFloat(yon)).combined(with: .opacity),
                           removal: .scale(scale: 0.985).combined(with: .opacity))
    }

    /// Sayfa çevirir; sınırdaysa false (tuş olayı başkasına geçer).
    @discardableResult
    private func cevir(_ fark: Int) -> Bool {
        guard !kartAcik else { return false }
        let yeni = sayfa + fark
        guard metin.sayfalar.indices.contains(yeni) else { return false }
        yon = fark > 0 ? 1 : -1
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) {
            durum.sonSayfaKaydet(metin.id, sayfa: yeni)
        }
        return true
    }

    private func kitapliga() {
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { durum.bolum = .kitaplik }
    }
}

// MARK: - Sayfa

/// Açık çevirinin sayfadaki izi: baloncuğun çapalandığı sözcük (belirteç sırası) ve cümle vurgusunu
/// taşıyan akış öğeleri (`cumleVurgusu`).
/// Cümle vurgusunun aralığı ve açıldığı metnin kimliği.
private struct VurguKaydi: Equatable {
    let aralik: ClosedRange<Int>
    let kaynak: UInt64
}

private struct Vurgu {
    let parca: Int?
    let ogeler: Set<Int>
    /// Vurgu görünür (solmayla değişir).
    let gorunur: Bool
}

/// Sayfa çözümünün durumu. Çözüm yokken metin düz görünür ve okunur.
private enum CozumDurumu: Equatable {
    /// İlk 250 ms: önbellekten gelen çözüm için şerit yanıp sönmesin.
    case bekliyor
    case cozuluyor
    case hazir(SayfaCozumu)
    case hata
    /// Sunucuya ulaşılamadı: bağlantı gelince (ya da geri çekilen beklemeyle) kendiliğinden yeniden denenir.
    case baglantiYok
    /// Bağlantı ayarlanmamış ya da anahtar reddedildi.
    case ayar(yetkisiz: Bool)

    var cozum: SayfaCozumu? {
        if case .hazir(let c) = self { return c }
        return nil
    }

    var seritVar: Bool {
        switch self {
        case .cozuluyor, .hata, .baglantiYok, .ayar: return true
        case .bekliyor, .hazir: return false
        }
    }
}

/// Sayfanın kolay sürümünün durumu (K5). Mod kapalıyken `kapali`; hazırlanırken ve notta asıl metin okunur.
private enum KolayDurumu: Equatable {
    case kapali
    case hazirlaniyor
    case hazir(KolaySayfa)
    case not(SakinNot)
}

private struct SayfaGorunumu: View {
    let metin: Metin
    let sayfa: Int
    let yaziBoyutu: CGFloat
    /// Kolay sürüm hazırlanıyor: araç çubuğuna bildirilir.
    @Binding var kolayHazirlaniyor: Bool
    let cevir: (Int) -> Void
    let kitapliga: () -> Void

    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @State private var cozum: CozumDurumu = .bekliyor
    @State private var deneme = 0
    /// Bağlantı yüzünden çözülemedi: kendiliğinden yeniden denemenin sırası (15 sn → 60 sn → 5 dk); nil: yok.
    @State private var yoklamaAdimi: Int? = nil
    /// Fare mantığı (bekleme, ayrılış, tıklama); değişiklikleri aşağıdaki duruma yazar.
    @State private var fare = OkumaFaresi()
    /// Vurgulanan sözcük ve açık baloncuk: sözcüklerin ve baloncuğun okuduğu tek kaynak.
    @State private var ustunde: Int? = nil
    @State private var baloncuk: Int? = nil
    @State private var onbellek = SayfaOnbellegi()
    /// Bu sayfanın ziyareti (görülen kısım, bakılan sözcükler): sayfadan çıkınca "geçti" sinyali.
    @State private var ziyaret = ZiyaretKaydi()
    /// Kaydırılabilir içeriğin altında görünmeyen kısım var: altta yumuşak solma ipucu.
    @State private var asagidaVar = false
    /// Otomatik kaydırma için en son denetlenen okunan sözcük (her sözcük bir kez denetlenir).
    @State private var kaydirmaDenetlenen: Int? = nil
    /// Kelime kartı açık: kâğıt bulanıklaşır (kaydırma görünümünün içinde; dışarıdan `.blur` ulaşmaz).
    @Environment(\.kartAcik) private var kartAcik
    /// Kolay sürüm (K5): mod açıksa önce önbellekten, yoksa kolaylaştırılır.
    @State private var kolay: KolayDurumu = .kapali
    /// Bu sayfanın önbellekten bilinen kolay sürümü: asıl okunurken de sessizce alınır, mod açılınca aynı
    /// karede gösterilir (geçiş anında).
    @State private var kolayKaydi: KolaySayfa? = nil
    @State private var kolayDeneme = 0
    /// Cümle vurgusunun aralığı ve görünürlüğü: baloncuk kapanınca aralık solma bitene dek tutulur (vurgu
    /// yerinde söner), sonra bırakılır.
    @State private var vurguAraligi: VurguKaydi? = nil
    @State private var vurguGorunur = false
    /// "Bu sayfa zaten kolay" notu görünüyor (4 sn).
    @State private var zatenKolayNotu = false
    /// Kolay sürümün ilk önbellek denetimi sürüyor (birkaç ms): sayfa kolay modda açılınca metin bu arada
    /// görünmez ve önbellekten gelen kolay metin solmadan yerine oturur; asıl metin bir an bile görünmez.
    /// Çapraz solma yalnız gerçek bir geçişte.
    @State private var ilkYukleme = true

    private var kolayModu: Bool { metin.kolayGorunum == true }

    /// Bu sayfanın bilinen kolay sürümü: görünümde ya da uygulamanın belleğinde.
    private var bilinenKolay: KolaySayfa? { kolayKaydi ?? durum.kolayBellekte(metin.id, sayfa: sayfa) }

    /// Açık kolaylaştırma notu (kendiliğinden yeniden denemenin zamanlayıcısı bununla kurulur).
    private var kolayNotu: SakinNot? {
        if case .not(let n) = kolay { return n }
        return nil
    }

    /// Gösterilen kolay sayfa; nil ise asıl metin. Mod yeni açıldıysa (görev henüz çalışmadı) önbellekteki
    /// kayıt hemen gösterilir.
    private var gosterilenKolay: KolaySayfa? {
        guard kolayModu else { return nil }
        switch kolay {
        case .hazir(let k): return k
        case .kapali: return bilinenKolay
        case .hazirlaniyor, .not: return nil
        }
    }

    /// Kâğıdın üstündeki şerit: kolay modda kolaylaştırmanın durumu, öbür hâlde sayfa çözümünün durumu.
    private var serit: SeritDurumu? {
        if kolayModu {
            switch kolay {
            case .hazirlaniyor: return .kolaylastiriliyor
            case .not(let n): return .kolayNotu(n)
            case .hazir(let k): return k.ayni && zatenKolayNotu ? .zatenKolay : nil
            case .kapali: if bilinenKolay != nil { return nil }
            }
        }
        return cozum.seritVar ? .cozum(cozum) : nil
    }

    var body: some View {
        let yazi = Tema.okumaOlcusu(yaziBoyutu)
        let olcu = OkumaOlculeri(yazi: yaziBoyutu, kutu: yazi.kutu)
        let anlik = durum.anlik, siklik = durum.siklik
        // Resim boyutu ve saydamlığı kelimenin öğrenme durumundan (K2); bilinen kelimede resim yok.
        // Kolay sayfa hazırsa belirteçler ve çözüm ondan gelir (Plan 1'in çözüm akışı gösterilmez); resimler,
        // baloncuk, kart ve sinyaller aynı yoldan çalışır.
        let kolaySayfa = gosterilenKolay
        let hazir = onbellek.hazirla(metin: metin, sayfa: sayfa, kolay: kolaySayfa,
                                     cozum: kolaySayfa?.cozum ?? cozum.cozum,
                                     surum: durum.kelimelerSurumu, ogrenmeSurumu: durum.ogrenmeSurumu,
                                     kelimeler: durum.kelimeler) {
            ResimDestegi.durum(anlik.durum($0.id, siklik: siklik))
        }
        let acik = baloncuk
        // Sesli okunan sözcük (belirteç sırası = parça kimliği); bir kez okunur, sözcüklere değer olarak geçer.
        let okunan = durum.seslendirici.dinleme.okunan
        // Açık çeviri: baloncuğun çapalandığı sözcük ve cümle vurgusunu taşıyan öğeler. Yalnız açıldığı metinde
        // (aynı kimlik) geçerlidir: gösterilen sürüm değişince aynı karede görünmez olur, sonra kapanır.
        let kimlik = hazir.kimlik
        let ceviri = durum.acikCeviri.flatMap { $0.kaynak == kimlik ? $0 : nil }
        let vurguOgeleri = vurguAraligi.flatMap { v in
            v.kaynak == kimlik ? cumleVurgusu(hazir.ogeler, parcalar: hazir.parcalar, aralik: v.aralik) : nil
        }
        let vurgu = Vurgu(parca: ceviri?.parca, ogeler: vurguOgeleri ?? [], gorunur: vurguGorunur)

        // Kaydırma çubuğu yer kaplamaz: kâğıt ve araç çubuğu her sayfada aynı eksende durur
        // (kaydırma tekerlek, iz dörtgeni ve klavyeyle).
        ScrollViewReader { kaydirma in
            ScrollView {
                kagit(hazir, kolaySayfa: kolaySayfa, olcu: olcu, bosluk: yazi.bosluk, acik: acik, okunan: okunan,
                      vurgu: vurgu)
                    .blur(radius: kartAcik ? 4 : 0)
                    .animation(Tema.Hareket.solma, value: kartAcik)
                    .padding(.top, OkuOlcu.kagidaKadar)
                    .padding(.horizontal, OkuOlcu.yanPay)
                    .padding(.bottom, 32)
                    .frame(maxWidth: .infinity)
                    // Kaydırılmadan görünen kısım için içerik yüksekliği (kaydırmasız sayfa tamamen görülür).
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { ziyaret.icerikDegisti($0) }
            }
            .scrollIndicators(.never)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { ziyaret.kapDegisti($0) }
            // Ziyaret boyunca görülen en alt nokta: (kaydırma + görünür yükseklik) / içerik yüksekliği.
            .onScrollGeometryChange(for: Double.self) { g in
                guard g.contentSize.height > 0 else { return 0 }
                let oran = Double((g.contentOffset.y + g.containerSize.height) / g.contentSize.height)
                return (oran * 100).rounded() / 100
            } action: { _, oran in
                ziyaret.goruldu(oran)
            }
            // "Aşağıda devamı var": görünür alanın altında içerik kaldıkça altta yumuşak solma.
            .onScrollGeometryChange(for: Bool.self) { g in
                g.visibleRect.maxY < g.contentSize.height - 2
            } action: { _, yeni in
                withAnimation(Tema.Hareket.solma) { asagidaVar = yeni }
            }
            .mask {
                VStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: asagidaVar ? 64 : 0)
                }
            }
            .overlayPreferenceValue(BaloncukCapasi.self) { capa in
                // Çeviri baloncuğu açıkken resim baloncuğu açılmaz (iki cam baloncuk üst üste binmesin).
                BaloncukKatmani(capa: capa, baloncuk: ceviri == nil ? acik : nil, parcalar: hazir.parcalar, olcu: olcu)
            }
            // Çeviri baloncuğu: sağ tıklanan sözcüğün satırının altında (yer yoksa üstünde), araç çubuğunun altında.
            .overlayPreferenceValue(CeviriCapasi.self) { capa in
                CeviriKatmani(capa: capa, ceviri: ceviri,
                              ustSinir: AnaGorunum.kenarPayi + OkuOlcu.cubukYuksekligi + 8,
                              kapat: { durum.ceviriyiKapat() }, yenidenDene: { durum.ceviriyiYenidenDene() })
            }
            // Otomatik kaydırma: okunan sözcük görünür alanın alt 80 pt'sine girince sayfa onu üçte bir
            // yüksekliğe getirir (yay; "Hareketi azalt"ta animasyonsuz).
            .overlayPreferenceValue(OkunanCapasi.self) { capa in
                GeometryReader { g in
                    let alt = capa.map { g[$0].maxY }
                    // Çapa yerleşimden sonra yeni sözcüğe geçer: denetim çapanın konumu değişince yapılır,
                    // her sözcük için bir kez (elle kaydırma okunan sözcüğü geri çekmez).
                    Color.clear
                        .onChange(of: alt) { _, yeniAlt in
                            guard let okunan, okunan != kaydirmaDenetlenen, let yeniAlt else { return }
                            kaydirmaDenetlenen = okunan
                            guard yeniAlt > g.size.height - 80 else { return }
                            withAnimation(hareketiAzalt ? nil : Tema.Hareket.yay) {
                                kaydirma.scrollTo(OkunanCapasi.kimlik, anchor: UnitPoint(x: 0.5, y: 0.35))
                            }
                        }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .onAppear {
            fareyiBagla()
            ziyaret.basla()
            durum.gosterilenSurum(metin.id, sayfa: sayfa, kolay: gosterilenKolay?.metin)
        }
        // Sayfa çevrilince (görünüm `.id(sayfa)` ile yenilenir) ya da Oku'dan çıkınca.
        .onDisappear {
            if let z = ziyaret.bitir() { durum.sayfadanCikildi(z, parcalar: onbellek.parcalar) }
            durum.gosterilenSurum(metin.id, sayfa: sayfa, kolay: nil)
        }
        // Asıl ↔ Kolay: gösterilen sürüm değişince ziyaret biter (R3-24).
        .onChange(of: gosterilenKolay != nil) { eski, _ in surumDegisti(eskiKolay: eski) }
        .onChange(of: kolay == .hazirlaniyor, initial: true) { _, yeni in kolayHazirlaniyor = yeni }
        .task(id: "\(kolayModu)|\(kolayDeneme)|\(durum.ayarlarTamam)") { await kolayHazirla() }
        // Bağlantı gelince ya da 60 sn sonra (hangisi önce gelirse) kendiliğinden yeniden denenir.
        .onChange(of: durum.baglantiSurumu) {
            if case .not(let n) = kolay, n.kendiligindenYeniden { kolayTekrarDene() }
        }
        .task(id: kolayNotu) {
            guard let n = kolayNotu, n.kendiligindenYeniden else { return }
            try? await Task.sleep(for: SakinNotlar.yenidenDenemeSuresi)
            guard !Task.isCancelled, case .not(let simdiki) = kolay, simdiki.kendiligindenYeniden else { return }
            kolayTekrarDene()
        }
        // Cümle vurgusu baloncukla gelir ve solarak gider (aralık solma bitene dek tutulur).
        .onChange(of: durum.acikCeviri.map { VurguKaydi(aralik: $0.aralik, kaynak: $0.kaynak) },
                  initial: true) { _, yeni in
            if let yeni { vurguAraligi = yeni }
            withAnimation(Tema.Hareket.solma) { vurguGorunur = yeni != nil }
        }
        // Gösterilen sürüm değişti (arkadan gelen kolay sayfa, Asıl ↔ Kolay): baloncuk kapanır, vurgu solmadan
        // bırakılır (eski belirteç sıraları yeni metinde başka sözcükleri gösterir).
        .onChange(of: kimlik, initial: true) { _, yeni in
            if let a = durum.acikCeviri, a.kaynak != yeni { durum.ceviriyiKapat() }
            if let v = vurguAraligi, v.kaynak != yeni {
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) {
                    vurguAraligi = nil
                    vurguGorunur = false
                }
            }
        }
        // Çeviri kapanınca fare altındaki resimli sözcüğün baloncuğu "baktı" sinyalsiz açılmasın: fare sözcükten
        // ayrılana dek bastırılır.
        .onChange(of: ceviri == nil) { _, kapali in
            if kapali { fare.kapat() }
        }
        .task(id: vurguGorunur) {
            guard !vurguGorunur, vurguAraligi != nil else { return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, !vurguGorunur else { return }
            vurguAraligi = nil
        }
        // "Bu sayfa zaten kolay" 4 sn görünür.
        .task(id: zatenKolayNotu) {
            guard zatenKolayNotu else { return }
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(Tema.Hareket.solma) { zatenKolayNotu = false }
        }
        // Kart açılınca açık ya da bekleyen baloncuk kapanır (örtünün üstünde keskin kalmasın).
        .onChange(of: kartAcik) { _, acik in
            if acik { fare.kapat() }
        }
        .task(id: "\(deneme)|\(durum.ayarlarTamam)") { await coz() }
        // Bağlantı gelince (ağ yolu açıldı ya da kuyruk bir çizim başardı) hemen yeniden dener.
        .onChange(of: durum.baglantiSurumu) {
            if cozum == .baglantiYok { tekrarDene() }
        }
        // Bağlantı hiç "gelmiş" görünmese de (Tailscale gibi tünellerde yol açık kalır) geri çekilerek dener.
        .task(id: yoklamaAdimi) {
            guard let adim = yoklamaAdimi else { return }
            try? await Task.sleep(for: GeriCekilme.aralik(adim))
            guard !Task.isCancelled, cozum == .baglantiYok else { return }
            tekrarDene()
        }
    }

    // MARK: Kâğıt

    private func kagit(_ hazir: SayfaOnbellegi.Sonuc, kolaySayfa: KolaySayfa?, olcu: OkumaOlculeri,
                       bosluk: CGFloat, acik: Int?, okunan: Int?, vurgu: Vurgu) -> some View {
        let resimliler = hazir.ogeler.indices.compactMap { i -> (oge: Int, parca: OkumaParcasi, boyut: CGFloat)? in
            guard let p = hazir.ogeler[i].parca, hazir.parcalar.indices.contains(p),
                  let b = SozcukGorunumu.resimBoyutu(hazir.parcalar[p], olcu) else { return nil }
            return (i, hazir.parcalar[p], b)
        }
        return VStack(alignment: .leading, spacing: 0) {
            // Asıl ↔ Kolay: 0,2 sn çapraz solma; "Hareketi azalt"ta anında.
            ZStack(alignment: .topLeading) {
                akis(hazir, resimliler: resimliler, olcu: olcu, bosluk: bosluk, acik: acik, okunan: okunan,
                     vurgu: vurgu)
                    .id(kolaySayfa != nil)
                    .transition(.opacity)
            }
            .animation(hareketiAzalt ? nil : .easeInOut(duration: 0.2), value: kolaySayfa != nil)
            .opacity(kolayModu && ilkYukleme && kolaySayfa == nil ? 0 : 1)

            SayfaAyagi(sayfa: sayfa, toplam: max(metin.sayfalar.count, 1),
                       onceki: { cevir(-1) }, sonraki: { cevir(1) }, kitapliga: kitapliga)
                .padding(.top, 30)
        }
        .padding(.top, 56)
        .padding(.horizontal, 72)
        .padding(.bottom, 40)
        .frame(maxWidth: OkuOlcu.kagitGenisligi)
        .background {
            let sekil = RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous)
            sekil.fill(Tema.Renk.sayfa)
                .shadow(color: Color.black.opacity(0.10), radius: 30, y: 20)
                .overlay { sekil.strokeBorder(Tema.Renk.murekkep.opacity(0.05), lineWidth: 0.5) }
                // Kâğıtta boş yere tıklama (sözcük ve düğmeler kendi tıklamalarını alır) çeviri baloncuğunu kapatır.
                .contentShape(sekil)
                .onTapGesture {
                    if durum.acikCeviri != nil { durum.ceviriyiKapat() }
                }
        }
        // Şeridin ve çipin solmaları yalnız kendilerinde (kâğıdın içindeki resim yaylarını ezmesin).
        .overlay(alignment: .top) {
            ZStack {
                if let serit {
                    Serit(durum: serit, ayarlarTamam: durum.ayarlarTamam, tekrar: { tekrarDene() },
                          kolayTekrar: { kolayTekrarDene() })
                        .padding(.top, 14)
                        .transition(.opacity.combined(with: .offset(y: hareketiAzalt ? 0 : -4)))
                }
            }
            .animation(Tema.Hareket.solma, value: serit)
        }
        // Hazır kolay sayfa: sol üstte küçük "Kolay metin" çipi (zaten kolay sayfada asıl okunur, çip yok).
        .overlay(alignment: .topLeading) {
            ZStack {
                if let k = kolaySayfa, !k.ayni {
                    KolayCipi()
                        .padding(.top, 16)
                        .padding(.leading, 20)
                        .transition(.opacity)
                }
            }
            .animation(hareketiAzalt ? nil : Tema.Hareket.solma, value: kolaySayfa != nil)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Sayfa \(sayfa + 1) / \(max(metin.sayfalar.count, 1))"))
    }

    /// Sayfanın akışı: sözcükler ve üstlerindeki resimler (Hollandaca yerel ayarla).
    private func akis(_ hazir: SayfaOnbellegi.Sonuc,
                      resimliler: [(oge: Int, parca: OkumaParcasi, boyut: CGFloat)], olcu: OkumaOlculeri,
                      bosluk: CGFloat, acik: Int?, okunan: Int?, vurgu: Vurgu) -> some View {
        AkisDuzeni(olcu: olcu) {
            ForEach(Array(hazir.ogeler.enumerated()), id: \.offset) { i, oge in
                ogeGorunumu(i, oge, hazir, olcu: olcu, bosluk: bosluk, acik: acik, okunan: okunan, vurgu: vurgu)
                    .akisTuru(oge.tur)
            }
            // Resimler akıştan sonra: düzen onları sözcüklerin üstüne koyar, kelimeleri itmez.
            ForEach(resimliler, id: \.parca.id) { r in
                SozcukResmi(parca: r.parca, fare: fare,
                            tikla: { kartAc(r.parca, belirtecler: hazir.belirtecler) })
                    .akisResmi(oge: r.oge, boyut: r.boyut)
                    .transition(hareketiAzalt ? .opacity
                                : .scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
            }
        }
        // Açık çevirinin cümlesi: sözcük ve noktalamaların arkasında tek katmanlı %8 vurgu.
        .backgroundPreferenceValue(CumleVurgusuCapalari.self) { CumleVurgusu(capalar: $0, gorunur: vurgu.gorunur) }
        .frame(maxWidth: OkuOlcu.metinGenisligi, alignment: .leading)
        // Durum değişince (ör. bakılan kelime yeniden büyür) resim boyutu yay ile değişir; sözcükler
        // yerinde kalır. "Hareketi azalt"ta solma.
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.ogrenmeSurumu)
        .environment(\.locale, Locale(identifier: "nl_NL"))
    }

    @ViewBuilder
    private func ogeGorunumu(_ sira: Int, _ oge: AkisOgesi, _ hazir: SayfaOnbellegi.Sonuc,
                             olcu: OkumaOlculeri, bosluk: CGFloat, acik: Int?, okunan: Int?,
                             vurgu: Vurgu) -> some View {
        switch oge.tur {
        case .sozcuk:
            if let i = oge.parca, hazir.parcalar.indices.contains(i) {
                let parca = hazir.parcalar[i]
                let belirtecler = hazir.belirtecler
                SozcukGorunumu(parca: parca, olcu: olcu, etiket: hazir.etiketler[sira] ?? parca.metin,
                               etkin: ustunde == parca.id, baloncukAcik: acik == parca.id,
                               okunuyor: okunan == parca.id, fare: fare,
                               tikla: { kartAc(parca, belirtecler: belirtecler) },
                               ceviriCapasi: vurgu.parca == parca.id, cumlede: vurgu.ogeler.contains(sira),
                               menu: kartAcik ? nil : SozcukMenusu(
                                   cevir: { cumleyiCevir(parca, belirtecler: belirtecler) },
                                   dinle: { durum.buradanDinle(parca: parca.id, belirtecler: belirtecler) }))
            } else {
                // Her öğe tam bir alt görünüm olmalı (düzen öğe sırasına göre resim bağlar).
                Color.clear.frame(width: 0, height: 0)
            }
        case .noktalama:
            Text(oge.metin)
                .font(Tema.Yazi.okuma(olcu.yazi))
                .foregroundStyle(Tema.Renk.murekkep)
                .lineLimit(1)
                .fixedSize()
                .anchorPreference(key: CumleVurgusuCapalari.self, value: .bounds) {
                    vurgu.ogeler.contains(sira) ? [$0] : []
                }
                .accessibilityHidden(true)
        case .bosluk, .yapisikBosluk:
            Color.clear.frame(width: bosluk, height: 1).accessibilityHidden(true)
        case .paragraf:
            Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
        }
    }

    // MARK: Eylemler

    /// Çözülmemiş sözcük de kart açar: anahtar yüzey biçiminden (küçük harf) gelir, tür "diger".
    private func kartAc(_ parca: OkumaParcasi, belirtecler: [Belirtec]) {
        guard let anahtar = parca.kartAnahtari else { return }
        ziyaret.bakildi(parca.anahtar)
        let tur = parca.tur ?? .diger
        let c = cumle(iceren: parca.id, belirtecler: belirtecler)
        Task { await durum.kartAc(anahtar, tur: tur, cumle: c, cozumlu: parca.anahtar != nil) }
    }

    /// Sağ tık → "Cümleyi çevir": açık resim baloncuğu kapanır (çeviri baloncuğuyla üst üste binmesin).
    private func cumleyiCevir(_ parca: OkumaParcasi, belirtecler: [Belirtec]) {
        fare.kapat()
        durum.cumleyiCevir(parca: parca.id, belirtecler: belirtecler)
    }

    private func tekrarDene() {
        withAnimation(Tema.Hareket.solma) { cozum = .cozuluyor }
        deneme += 1
    }

    // MARK: Kolay sürüm

    /// Mod açıksa: önce önbellek (anında), yoksa kolaylaştırma; hazırlanırken asıl metin okunur. Mod
    /// kapalıysa kolay sürüm yalnız önbellekten sessizce alınır (geri açılınca geçiş anında olsun).
    private func kolayHazirla() async {
        let zorlama = durum.ekranModu ? Baslatma.simdiki.kolayZorlamasi : nil
        guard kolayModu else {
            kolay = .kapali
            zatenKolayNotu = false
            ilkYukleme = false
            if bilinenKolay == nil, zorlama == nil {
                kolayKaydi = await durum.kolayOnbellekte(metin, sayfa: sayfa)
            }
            return
        }
        if let zorlama {
            // Ekran görüntüsü: durum bellekte zorlanır, servise gidilmez.
            ilkYukleme = false
            switch zorlama {
            case .hazirlaniyor: kolay = .hazirlaniyor
            case .baglantisiz: kolay = .not(SakinNotlar.kolaylastirma(.baglantiYok, ayarlarTamam: durum.ayarlarTamam))
            }
            return
        }
        if let k = bilinenKolay {
            ilkYukleme = false
            kolayHazir(k)
            return
        }
        if let k = await durum.kolayOnbellekte(metin, sayfa: sayfa) {
            guard !Task.isCancelled else { return }
            if ilkYukleme {
                // Sayfa kolay modda açıldı: kolay metin solmadan gelir.
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) {
                    ilkYukleme = false
                    kolayHazir(k)
                }
            } else {
                kolayHazir(k)
            }
            return
        }
        guard !Task.isCancelled else { return }
        // Kolay sürüm yok: asıl metin hemen görünür, kolaylaştırma arkada sürer.
        ilkYukleme = false
        withAnimation(Tema.Hareket.solma) { kolay = .hazirlaniyor }
        // Kolay modda hızlı sayfa çevirmede her geçilen sayfa için Sonnet işi başlamasın (K5): istek kısa bir
        // beklemeden sonra gider; sayfa çevrilince görev iptal olur. Önbellek yolu bekletilmez.
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        do {
            let k = try await durum.kolaylastir(metin, sayfa: sayfa)
            // İş iptal edildiyse (mod kapandı, sayfa çevrildi) sonuç yine önbellekte kalır.
            guard !Task.isCancelled else { return }
            kolayHazir(k)
        } catch is CancellationError {
            return
        } catch let h as YZHatasi {
            guard !Task.isCancelled else { return }
            // Örnek kitaplıkta `ayarYok` "Örnek kitaplıkta kapalı" olur (çekirdekte seçilir).
            let not = SakinNotlar.kolaylastirma(h, ayarlarTamam: durum.ayarlarTamam, ornek: durum.ornekModu)
            withAnimation(Tema.Hareket.solma) { kolay = .not(not) }
            if h == .baglantiYok { durum.baglantiBekleniyor = true }
        } catch {
            guard !Task.isCancelled else { return }
            withAnimation(Tema.Hareket.solma) {
                kolay = .not(SakinNotlar.kolaylastirma(.bicim, ayarlarTamam: durum.ayarlarTamam))
            }
        }
    }

    /// Kolay sayfa hazır: gösterilir (çapraz solma `kagit`'ta), zaten kolaysa not 4 sn görünür, sonraki
    /// sayfa arkadan hazırlanır.
    private func kolayHazir(_ k: KolaySayfa) {
        kolayKaydi = k
        kolay = .hazir(k)
        if k.ayni { withAnimation(Tema.Hareket.solma) { zatenKolayNotu = true } }
        kolaySonrakiniHazirla()
    }

    private func kolayTekrarDene() {
        withAnimation(Tema.Hareket.solma) { kolay = .hazirlaniyor }
        kolayDeneme += 1
    }

    /// Mod açıkken sonraki sayfa arkadan kolaylaştırılır (yalnız ayarlar tamamsa; ekran ve örnek modunda
    /// ağa çıkılmaz). Servis eşzamanlı çağrıları birleştirir; sonuç önbelleğe ve kolay yüzdeye gider.
    private func kolaySonrakiniHazirla() {
        guard kolayModu, durum.ayarlarTamam, !durum.ekranModu, !durum.ornekModu,
              sayfa + 1 < metin.sayfalar.count else { return }
        let durum = self.durum, m = metin, s = sayfa + 1
        Task(priority: .utility) { _ = try? await durum.kolaylastir(m, sayfa: s) }
    }

    /// Gösterilen sürüm değişti (R3-24): giden sürümün ziyareti, onun parçalarıyla biter (Plan 2'nin süre
    /// kuralı geçerli); gelen sürüm için yeni ziyaret başlar. Baloncuklar (resim ve çeviri) kapanır, sesli
    /// okuma durur, Dinle yeni sürümü okur.
    private func surumDegisti(eskiKolay: Bool) {
        if let z = ziyaret.bitir() { durum.sayfadanCikildi(z, parcalar: onbellek.parcalar(kolay: eskiKolay)) }
        ziyaret.yenidenBasla()
        fare.kapat()
        durum.ceviriyiKapat()
        durum.seslendirici.durdur()
        durum.gosterilenSurum(metin.id, sayfa: sayfa, kolay: gosterilenKolay?.metin)
    }

    // MARK: Çözüm

    private func coz() async {
        if durum.ekranModu, let z = Baslatma.simdiki.okuZorlamasi {
            switch z {
            case .cozuluyor: cozum = .cozuluyor
            case .hata: cozum = .hata
            case .ayarYok: cozum = .ayar(yetkisiz: false)
            }
            return
        }
        if case .hata = cozum { cozum = .cozuluyor }
        if case .baglantiYok = cozum { cozum = .cozuluyor }
        if case .ayar = cozum { cozum = .cozuluyor }
        let gosterge = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, cozum == .bekliyor else { return }
            withAnimation(Tema.Hareket.solma) { cozum = .cozuluyor }
        }
        defer { gosterge.cancel() }
        do {
            let c = try await durum.servis.sayfaCozumu(metin: metin, sayfa: sayfa)
            // Resimler yay ile belirir (SVGResmi: 0,25 sn, 0,6 → 1); hareketi azaltta solma.
            withAnimation(hareketiAzalt ? Tema.Hareket.solma : .spring(response: 0.25, dampingFraction: 0.8)) {
                cozum = .hazir(c)
            }
            yoklamaAdimi = nil
            ekranBaloncugu()
            sonrakiniHazirla()
        } catch is CancellationError {
            return
        } catch let h as YZHatasi {
            withAnimation(Tema.Hareket.solma) {
                switch h {
                case .ayarYok: cozum = .ayar(yetkisiz: false)
                case .yetkisiz: cozum = .ayar(yetkisiz: true)
                case .baglantiYok: cozum = .baglantiYok
                default: cozum = .hata
                }
            }
            if h == .baglantiYok {
                durum.baglantiBekleniyor = true
                yoklamaAdimi = (yoklamaAdimi ?? -1) + 1
            } else {
                yoklamaAdimi = nil
            }
        } catch {
            withAnimation(Tema.Hareket.solma) { cozum = .hata }
        }
    }

    /// Sonraki sayfa sessizce çözülür (ayarlar tamamsa); servis önbelleğe yazar, eşzamanlı
    /// çağrıları birleştirir.
    private func sonrakiniHazirla() {
        guard durum.ayarlarTamam, !durum.ekranModu, sayfa + 1 < metin.sayfalar.count else { return }
        let servis = durum.servis, m = metin, s = sayfa + 1
        Task.detached(priority: .utility) { _ = try? await servis.sayfaCozumu(metin: m, sayfa: s) }
    }

    /// Ekran görüntüsü modunda (`oku-baloncuk`): baloncuk belirli bir resimli sözcükte açık.
    private func ekranBaloncugu() {
        guard durum.ekranModu, Baslatma.simdiki.ekran == .okuBaloncuk, let c = cozum.cozum,
              metin.sayfalar.indices.contains(sayfa) else { return }
        let anlik = durum.anlik, siklik = durum.siklik
        let parcalar = resimliMetin(belirtecler: belirtecle(metin.sayfalar[sayfa]), cozum: c,
                                    kelimeler: durum.kelimeler) {
            ResimDestegi.durum(anlik.durum($0.id, siklik: siklik))
        }
        let resimli = parcalar.filter { $0.resim != nil }
        let id = (resimli.last { $0.anahtar?.lemma == "vergelijking" } ?? resimli.first)?.id
        // Gerçek zincir: fare mantığı → `degisti` → sayfanın `@State`'i (fareyle açılan baloncukla aynı yol).
        fareyiBagla()
        fare.sabitle(id)
        FileHandle.standardError.write(Data(("ekran: baloncuk \(id.map(String.init) ?? "yok") "
            + "sayfa durumu \(baloncuk.map(String.init) ?? "yok") resimli \(resimli.count)\n").utf8))
    }

    /// Fare mantığının bildirimlerini sayfa durumuna bir kez bağlar (gövdede yan etki yok).
    private func fareyiBagla() {
        guard fare.degisti == nil else { return }
        let durum = self.durum, onbellek = self.onbellek, ziyaret = self.ziyaret
        fare.degisti = { u, b in
            let onceki = baloncuk
            ustunde = u
            baloncuk = b
            // Baloncuk açıldı: sözcüğe bakıldı (bu sayfada "geçti" almaz; defterde "baktı"). Çeviri açıkken
            // resim baloncuğu görünmez: sinyal de yok.
            guard let b, b != onceki, durum.acikCeviri == nil,
                  let parca = onbellek.parcalar.first(where: { $0.id == b && $0.resim != nil }) else { return }
            ziyaret.bakildi(parca.anahtar)
            durum.baloncukAcildi(parca)
        }
    }
}

// MARK: - Ziyaret

/// Sayfa ziyaretinin kaydı (`SayfaZiyareti`). Sınıftır: kaydırırken güncellenir ama sayfayı yeniden
/// çizdirmez. Görülen oran iki yoldan gelir: kaydırmasız görünen kısım (görünür yükseklik / içerik
/// yüksekliği; kaydırmasız sayfada 1) ve kaydırma. Ziyaret kurulmadan gelen ölçüm kurulunca işlenir.
@MainActor
private final class ZiyaretKaydi {
    private var ziyaret: SayfaZiyareti?
    private var enBuyukOran = 0.0
    private var kap: CGFloat = 0
    private var icerik: CGFloat = 0

    func basla() {
        var z = SayfaZiyareti(baslangic: Date())
        z.gorundu(enBuyukOran)
        ziyaret = z
    }

    /// Aynı sayfada yeni ziyaret (Asıl ↔ Kolay, R3-24): görülen oran sıfırdan başlar. Kaydırmadan görünen
    /// kısım yeni sürümün yerleşimi ölçüldükten sonra (bir sonraki adımda) işlenir.
    func yenidenBasla() {
        enBuyukOran = 0
        basla()
        Task { @MainActor [weak self] in self?.kaydirmadanGorunen() }
    }

    func goruldu(_ oran: Double) {
        guard oran.isFinite else { return }
        enBuyukOran = max(enBuyukOran, oran)
        ziyaret?.gorundu(oran)
    }

    func kapDegisti(_ y: CGFloat) {
        kap = y
        kaydirmadanGorunen()
    }

    func icerikDegisti(_ y: CGFloat) {
        icerik = y
        kaydirmadanGorunen()
    }

    /// Kaydırma ne olursa olsun en az görünür yükseklik kadarı görülmüştür.
    private func kaydirmadanGorunen() {
        guard kap > 0, icerik > 0 else { return }
        goruldu(Double(kap / icerik))
    }

    func bakildi(_ a: KelimeAnahtari?) {
        guard let a else { return }
        ziyaret?.bakildi(a)
    }

    /// Ziyareti bitirir (bir kez): sonraki çağrı nil döner.
    func bitir() -> SayfaZiyareti? {
        defer { ziyaret = nil }
        return ziyaret
    }
}

// MARK: - Önbellek

/// Sayfanın belirteçleri, resimli parçaları, akış öğeleri ve VoiceOver etiketleri; yalnız sayfa,
/// sürüm (asıl/kolay), çözüm ya da kelimeler değişince yeniden hesaplanır (gövde her çizimde yeniden
/// belirteçlemez). İki sürüm ayrı tutulur: geri dönüş anındadır ve giden sürümün parçaları ziyaretin
/// sonu için okunabilir.
@MainActor
private final class SayfaOnbellegi {
    struct Sonuc {
        var belirtecler: [Belirtec] = []
        /// Gösterilen metnin kimliği (`belirtecKimligi`): çeviri baloncuğu yalnız bu kimlikte geçerli.
        var kimlik: UInt64 = belirtecKimligi([])
        var parcalar: [OkumaParcasi] = []
        var ogeler: [AkisOgesi] = []
        var etiketler: [Int: String] = [:]
    }

    private struct Anahtar: Equatable {
        let metin: UUID
        let sayfa: Int
        /// Kolay sürümün metni; asılda nil.
        let kolay: String?
        let cozum: SayfaCozumu?
        let surum: Int
        let ogrenme: Int
    }

    private struct Kayit {
        var anahtar: Anahtar
        var belirtecAnahtari: BelirtecAnahtari
        var sonuc: Sonuc
    }

    private struct BelirtecAnahtari: Equatable {
        let metin: UUID
        let sayfa: Int
        let kolay: String?
    }

    /// Sürüm başına (`true` kolay) son kurulan sonuç.
    private var kayitlar: [Bool: Kayit] = [:]
    /// En son hazırlanan sürüm.
    private var sonKolay = false

    /// Gösterilen sürümün parçaları (sayfadan çıkarken ve baloncukta okunur).
    var parcalar: [OkumaParcasi] { parcalar(kolay: sonKolay) }

    /// Bir sürümün son kurulan parçaları (sürüm değişince giden sürümün ziyareti bunlarla biter).
    func parcalar(kolay: Bool) -> [OkumaParcasi] { kayitlar[kolay]?.sonuc.parcalar ?? [] }

    /// `kolay`: gösterilen kolay sayfa (nil: asıl). `surum`: kelimeler, `ogrenmeSurumu`: öğrenme durumları;
    /// `destek` durumdan resim boyutunu verir.
    func hazirla(metin: Metin, sayfa: Int, kolay: KolaySayfa?, cozum: SayfaCozumu?, surum: Int,
                 ogrenmeSurumu: Int, kelimeler: [KelimeAnahtari: KelimeKaydi],
                 destek: (KelimeKaydi) -> ResimDestegi?) -> Sonuc {
        let surumKolay = kolay != nil
        sonKolay = surumKolay
        let yeni = Anahtar(metin: metin.id, sayfa: sayfa, kolay: kolay?.metin, cozum: cozum, surum: surum,
                           ogrenme: ogrenmeSurumu)
        if let k = kayitlar[surumKolay], k.anahtar == yeni { return k.sonuc }
        let belirtecAnahtari = BelirtecAnahtari(metin: metin.id, sayfa: sayfa, kolay: kolay?.metin)
        var sonuc = Sonuc()
        if let k = kayitlar[surumKolay], k.belirtecAnahtari == belirtecAnahtari {
            sonuc.belirtecler = k.sonuc.belirtecler
            sonuc.kimlik = k.sonuc.kimlik
        } else {
            if let kolay {
                sonuc.belirtecler = belirtecle(kolay.metin)
            } else {
                sonuc.belirtecler = metin.sayfalar.indices.contains(sayfa) ? belirtecle(metin.sayfalar[sayfa]) : []
            }
            sonuc.kimlik = belirtecKimligi(sonuc.belirtecler)
        }
        sonuc.parcalar = resimliMetin(belirtecler: sonuc.belirtecler, cozum: cozum, kelimeler: kelimeler,
                                      destek: destek)
        // Başlık iki sürümde de gizli: kolay metin 0. sayfanın başlık paragrafını aynen taşır.
        sonuc.ogeler = akisOgeleri(sonuc.parcalar, baslik: sayfa == 0 ? metin.baslik : nil)
        sonuc.etiketler = erisimEtiketleri(sonuc.ogeler)
        kayitlar[surumKolay] = Kayit(anahtar: yeni, belirtecAnahtari: belirtecAnahtari, sonuc: sonuc)
        return sonuc
    }
}

// MARK: - Baloncuk

/// Açık baloncuk: sözcüğün resminin üstünde; araç çubuğuna değecekse sözcüğün altında. Tıklamayı
/// ve fareyi almaz (odak çalmaz), fare ayrılınca kapanır.
private struct BaloncukKatmani: View {
    let capa: Anchor<CGRect>?
    let baloncuk: Int?
    let parcalar: [OkumaParcasi]
    let olcu: OkumaOlculeri
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        GeometryReader { g in
            if let capa, let id = baloncuk, let parca = parcalar.first(where: { $0.id == id }), parca.resim != nil {
                let r = g[capa]
                let resim = olcu.resim(parca.resimBoyutu ?? 44)
                let gen = BaloncukGorunumu.genislik
                let x = min(max(r.midX, gen / 2 + 12), g.size.width - gen / 2 - 12)
                let ustSinir = AnaGorunum.kenarPayi + OkuOlcu.cubukYuksekligi + 8
                let alt = r.minY + olcu.resimAltKenari - resim - 8
                let ustte = alt - BaloncukGorunumu.tahminiYukseklik >= ustSinir
                BaloncukGorunumu(parca: parca)
                    .onAppear {
                        if Baslatma.simdiki.ekranModu {
                            FileHandle.standardError.write(Data("ekran: baloncuk çizildi \(id)\n".utf8))
                        }
                    }
                    .fixedSize()
                    .frame(width: g.size.width, height: ustte ? max(alt, 0) : nil,
                           alignment: ustte ? .bottom : .top)
                    .offset(x: x - g.size.width / 2, y: ustte ? 0 : r.maxY + 10)
                    .transition(hareketiAzalt ? .opacity
                                : .scale(scale: 0.92, anchor: ustte ? .bottom : .top).combined(with: .opacity))
                    .id(id)
            }
        }
        .allowsHitTesting(false)
        .animation(hareketiAzalt ? Tema.Hareket.solma : .spring(response: 0.3, dampingFraction: 0.82),
                   value: baloncuk)
    }
}

// MARK: - Şerit

/// Şeridin gösterdiği durum: sayfa çözümü (Plan 1) ya da kolay modda kolaylaştırma.
private enum SeritDurumu: Equatable {
    case cozum(CozumDurumu)
    /// Kolay sayfa hazırlanıyor (asıl metin okunur).
    case kolaylastiriliyor
    case kolayNotu(SakinNot)
    /// Asıl sayfa zaten okurun düzeyinde (4 sn).
    case zatenKolay
}

/// Kâğıdın üst boşluğunda ince durum şeridi: tanınıyor, tanınamadı · tekrar dene, bağlantı kur;
/// kolaylaştırılıyor ve kolaylaştırmanın sakin notları. Metni itmez; hiçbiri hata dökümü gibi görünmez.
private struct Serit: View {
    let durum: SeritDurumu
    /// Adres ve anahtar girilmiş: `ayarYok` artık "kurulmadı" değil, adres/ayar sorunu demektir.
    let ayarlarTamam: Bool
    let tekrar: () -> Void
    let kolayTekrar: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            switch durum {
            case .cozum(let c):
                cozumIcerigi(c)
            case .kolaylastiriliyor:
                gosterge
                Text("Sayfa kolaylaştırılıyor")
            case .kolayNotu(let n):
                // Çeviri baloncuğuyla ortak satır (renk kuralı ve eylem bağlantısı tek yerde).
                SakinNotSatiri(not: n, yenidenDene: kolayTekrar)
            case .zatenKolay:
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(Tema.Renk.de)
                Text(SakinNotlar.zatenKolay)
            }
        }
        .symbolRenderingMode(.hierarchical)
        .font(.system(size: 12.5, weight: .medium))
        .foregroundStyle(Tema.Renk.ikincil)
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(Tema.Renk.murekkep.opacity(0.045), in: Capsule())
        .accessibilityElement(children: .combine)
    }

    private var gosterge: some View {
        ProgressView()
            .controlSize(.small)
            .scaleEffect(0.8)
            .frame(width: 14, height: 14)
    }

    @ViewBuilder
    private func cozumIcerigi(_ c: CozumDurumu) -> some View {
        switch c {
        case .cozuluyor:
            gosterge
            Text("Kelimeler tanınıyor")
        case .hata:
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(Tema.Renk.het)
            Text("Kelimeler şu an tanınamadı")
            Text("·").foregroundStyle(Tema.Renk.soluk)
            Button("tekrar dene", action: tekrar)
                .buttonStyle(.link)
                .foregroundStyle(Tema.Renk.de)
                .fontWeight(.semibold)
        case .baglantiYok:
            Image(systemName: "wifi.slash")
                .foregroundStyle(Tema.Renk.soluk)
            Text("Bağlantı yok, gelince tanırım")
            Text("·").foregroundStyle(Tema.Renk.soluk)
            Button("şimdi dene", action: tekrar)
                .buttonStyle(.link)
                .foregroundStyle(Tema.Renk.de)
                .fontWeight(.semibold)
        case .ayar(let yetkisiz):
            Image(systemName: yetkisiz ? "key" : (ayarlarTamam ? "gearshape" : "paintbrush.pointed"))
                .foregroundStyle(Tema.Renk.het)
            Text(yetkisiz ? "Bağlantı anahtarı kabul edilmedi"
                 : (ayarlarTamam ? "Sunucu adresini kontrol et" : "Resimler için bağlantıyı kur"))
            Text("·").foregroundStyle(Tema.Renk.soluk)
            SettingsLink { Text("Ayarlar'ı aç") }
                .buttonStyle(.link)
                .foregroundStyle(Tema.Renk.de)
                .fontWeight(.semibold)
        case .bekliyor, .hazir:
            EmptyView()
        }
    }
}

/// Hazır kolay sayfada kâğıdın sol üstündeki küçük çip: "Kolay metin" (de mavisi, %10 zemin).
private struct KolayCipi: View {
    var body: some View {
        Label("Kolay metin", systemImage: "text.badge.checkmark")
            .font(.system(size: 12, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(Tema.Renk.de)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(Tema.Renk.de.opacity(0.10), in: Capsule())
            .help("Bu sayfanın kolaylaştırılmış metnini okuyorsun · ⌘K ile asıl metne dön")
    }
}

// MARK: - Sayfa ayağı

private struct SayfaAyagi: View {
    let sayfa: Int
    let toplam: Int
    let onceki: () -> Void
    let sonraki: () -> Void
    let kitapliga: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text("Sayfa \(sayfa + 1) / \(toplam) · Tıkla: kartı açılır.")
                .font(.system(size: 13))
                .monospacedDigit()
                .foregroundStyle(Tema.Renk.soluk)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if sayfa > 0 {
                Button(action: onceki) {
                    Label("Önceki", systemImage: "chevron.left")
                        .font(.system(size: 14, weight: .medium))
                        .padding(.vertical, 3)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .controlSize(.extraLarge)
                .help("Önceki sayfa (sol ok)")
            }
            if sayfa + 1 < toplam {
                Button(action: sonraki) {
                    HStack(spacing: 7) {
                        Text("Sonraki sayfa")
                        Image(systemName: "chevron.right")
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.vertical, 3)
                }
                .buttonStyle(.glassProminent)
                .tint(Tema.Renk.dugme)
                .buttonBorderShape(.capsule)
                .controlSize(.extraLarge)
                .help("Sonraki sayfa (sağ ok)")
            } else {
                Button(action: kitapliga) {
                    Label("Kitaplık'a dön", systemImage: "books.vertical")
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.vertical, 3)
                }
                .buttonStyle(.glassProminent)
                .tint(Tema.Renk.dugme)
                .buttonBorderShape(.capsule)
                .controlSize(.extraLarge)
            }
        }
        .symbolRenderingMode(.hierarchical)
        .padding(.top, 20)
        .overlay(alignment: .top) {
            Rectangle().fill(Tema.Renk.ayirici).frame(height: 0.5)
        }
    }
}

// MARK: - Araç çubuğu

/// Tuvaldeki cam araç çubuğu: başlık (Fraunces), anlayış yüzdesi, sayfa göstergesi, Dinle, Kolaylaştır
/// (`KolayDenetimi`), yazı boyutu. Denetimler tuvaldeki gibi 40 pt cam kapsül/daire;
/// çubuğun 26 pt köşesiyle eş merkezli durmak için sağda 8 pt pay.
private struct AracCubugu: View {
    let baslik: String
    let sayfa: Int
    let toplam: Int
    /// Metnin anlayış yüzdesi; henüz hiçbir sayfası çözülmediyse nil (satır hiç görünmez).
    let yuzde: Int?
    /// E-kitabın bütün bölümleri çözülene dek yüzdenin altındaki "çözülen bölümlere göre" (R4-19).
    let yuzdeNotu: String?
    /// Başlığın altındaki "Bölüm 2 / 3 · Thuis" (`bolumKonumu`); bölümsüz ya da tek bölümlü metinde nil.
    let bolumKonumu: String?
    let bolumListesiAcik: Bool
    let bolumListesiniAc: () -> Void
    /// Sesli okumanın durumu: Dinle düğmesinin adı ve simgesi `dinleDugmesi`'nden.
    let dinleme: Dinleme.Durum
    let dinle: () -> Void
    /// Metin kolay sürümde mi; kolay sayfa hazırlanıyor mu; Asıl/Kolay seçimi.
    let kolayAcik: Bool
    let kolayHazirlaniyor: Bool
    let kolayDegistir: (Bool) -> Void
    @Binding var yaziBoyutu: Double
    /// Yazı boyutu penceresi kapanınca okuyucuya odak (←/→ yeniden çalışsın).
    let odagaDon: () -> Void
    @State private var boyutAcik = false
    @Environment(\.kartAcik) private var kartAcik
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    static let denetimYuksekligi: CGFloat = 40

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(baslik)
                    .font(Tema.Yazi.baslik(18, agirlik: 600))
                    .foregroundStyle(Tema.Renk.murekkep)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .environment(\.locale, Locale(identifier: "nl_NL"))
                    .accessibilityAddTraits(.isHeader)
                // E-kitapta açık bölüm; tıklanınca bölüm listesi satırın altında açılır (R4-17).
                if let bolumKonumu {
                    BolumSatiriDugmesi(metin: bolumKonumu, acik: bolumListesiAcik, ac: bolumListesiniAc)
                        .anchorPreference(key: BolumListesiCapasi.self, value: .bounds) { $0 }
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let yuzde {
                VStack(alignment: .trailing, spacing: 1) {
                    anlayisSatiri(yuzde)
                    if let yuzdeNotu {
                        Text(yuzdeNotu)
                            .font(.system(size: 12))
                            .foregroundStyle(Tema.Renk.ikincil)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 6)
                            .transition(.opacity)
                    }
                }
                .accessibilityElement(children: .combine)
                .transition(.opacity)
            }

            Text("\(sayfa + 1) / \(toplam)")
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Tema.Renk.ikincil)
                .contentTransition(.numericText())
                .padding(.horizontal, 8)
                .accessibilityLabel(Text("Sayfa \(sayfa + 1) / \(toplam)"))

            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    dinleDugmesiGorunumu
                    KolayDenetimi(acik: kolayAcik, hazirlaniyor: kolayHazirlaniyor, degistir: kolayDegistir)
                    boyutDugmesi
                }
            }
        }
        // Kart açıkken içerik bulanıklaşır, cam çubuk solar (örtünün altında geri çekilir).
        .blur(radius: kartAcik ? 3 : 0)
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .frame(height: OkuOlcu.cubukYuksekligi)
        .frame(maxWidth: OkuOlcu.kagitGenisligi)
        .camYuzey(RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous))
        .shadow(color: Color.black.opacity(0.08), radius: 15, y: 8)
        .opacity(kartAcik ? 0.5 : 1)
        .animation(Tema.Hareket.solma, value: kartAcik)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: yuzde)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: yuzdeNotu)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: bolumKonumu)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: dinleme)
    }

    /// Dinle: 40 pt cam kapsül; okurken belirgin (düğme renginde cam) ve yanında dalgalanan hoparlör.
    /// Etiket ve simge `dinleDugmesi`'nden. Ses rehberi bu düğmenin altına çapalanır.
    private var dinleDugmesiGorunumu: some View {
        let d = dinleDugmesi(dinleme)
        let okunuyor = dinleme == .okunuyor
        return Button(action: dinle) {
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
            .font(.system(size: 13, weight: .medium))
            // Tek satır: "Duraklat" "Dura/klat" diye kırılıyordu (tas-3). Başlık kısalır, düğme kısalmaz.
            .lineLimit(1)
            .fixedSize()
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(okunuyor ? Color.white : Tema.Renk.murekkep)
            .padding(.horizontal, 14)
            .frame(height: Self.denetimYuksekligi)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(okunuyor ? Glass.regular.tint(Tema.Renk.dugme).interactive() : Glass.regular.interactive(),
                     in: Capsule())
        .anchorPreference(key: SesRehberiCapasi.self, value: .bounds) { [.dinle: $0] }
        .help("\(d.ad) · Boşluk")
        .accessibilityLabel(Text(d.ad))
    }

    /// Tuvaldeki "Bunun %93'ünü anlıyorsun": 13 pt, yüzde kalın mürekkep, gerisi ikincil. Ek, sayının
    /// okunuşundan (`yuzdeBelirtmeEki`). Değer değişince rakamlar kayarak değişir.
    private func anlayisSatiri(_ y: Int) -> some View {
        let sayi = Text(verbatim: "%\(y)").fontWeight(.semibold).foregroundStyle(Tema.Renk.murekkep)
        return Text("Bunun \(sayi)\(Text(verbatim: yuzdeBelirtmeEki(y))) anlıyorsun")
            .font(.system(size: 13))
            .monospacedDigit()
            .foregroundStyle(Tema.Renk.ikincil)
            .lineLimit(1)
            .fixedSize()
            .contentTransition(.numericText(value: Double(y)))
            .padding(.horizontal, 6)
            .help("Bu metnin sözcüklerinin ne kadarını bildiğin (tanınan sayfalara göre)")
    }

    /// Yazı boyutu: cam daire; tıklayınca küçük bir pencerede 19/21/23/26.
    private var boyutDugmesi: some View {
        Button { boyutAcik.toggle() } label: {
            Image(systemName: "textformat.size")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Tema.Renk.murekkep)
                .frame(width: Self.denetimYuksekligi, height: Self.denetimYuksekligi)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .help("Yazı boyutu")
        .accessibilityLabel(Text("Yazı boyutu"))
        .accessibilityValue(Text("\(Int(yaziBoyutu)) punto"))
        .onChange(of: boyutAcik) { _, acik in
            if !acik { odagaDon() }
        }
        .popover(isPresented: $boyutAcik, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Yazı boyutu")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Tema.Renk.ikincil)
                Picker("Yazı boyutu", selection: $yaziBoyutu) {
                    ForEach(OkumaOlculeri.boyutlar, id: \.self) { b in
                        Text("\(Int(b))").tag(Double(b))
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200)
                Text("Varsayılan \(Int(OkumaOlculeri.varsayilan)) pt")
                    .font(.system(size: 11))
                    .foregroundStyle(Tema.Renk.soluk)
            }
            .padding(14)
        }
    }
}
#endif
