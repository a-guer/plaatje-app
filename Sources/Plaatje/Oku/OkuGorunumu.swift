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
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { alanYuksekligi = $0 }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: kartAcik)
        .environment(\.okumaResmi, true)
        // Kart kapanınca odak okuyucuya döner: ←/→ yeniden sayfa çevirir.
        .onChange(of: kartAcik) { _, acik in
            if !acik { odagaDon() }
        }
    }

    private var okuyucu: some View {
        ZStack(alignment: .top) {
            ZStack {
                SayfaGorunumu(metin: metin, sayfa: sayfa, yaziBoyutu: yaziBoyutu,
                              cevir: { _ = cevir($0) },
                              kitapliga: { kitapliga() })
                    .id(sayfa)
                    .transition(sayfaGecisi)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            AracCubugu(baslik: metin.baslik, sayfa: sayfa, toplam: max(metin.sayfalar.count, 1),
                       yaziBoyutu: $kayitliBoyut, odagaDon: odagaDon)
                .padding(.top, AnaGorunum.kenarPayi)
                .padding(.horizontal, OkuOlcu.yanPay)
        }
        .focusable(!kartAcik)
        .focusEffectDisabled()
        .focused($odakta)
        .onKeyPress(.rightArrow) { cevir(1) ? .handled : .ignored }
        .onKeyPress(.leftArrow) { cevir(-1) ? .handled : .ignored }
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

/// Sayfa çözümünün durumu. Çözüm yokken metin düz görünür ve okunur.
private enum CozumDurumu: Equatable {
    /// İlk 250 ms: önbellekten gelen çözüm için şerit yanıp sönmesin.
    case bekliyor
    case cozuluyor
    case hazir(SayfaCozumu)
    case hata
    /// Bağlantı ayarlanmamış ya da anahtar reddedildi.
    case ayar(yetkisiz: Bool)

    var cozum: SayfaCozumu? {
        if case .hazir(let c) = self { return c }
        return nil
    }

    var seritVar: Bool {
        switch self {
        case .cozuluyor, .hata, .ayar: return true
        case .bekliyor, .hazir: return false
        }
    }
}

private struct SayfaGorunumu: View {
    let metin: Metin
    let sayfa: Int
    let yaziBoyutu: CGFloat
    let cevir: (Int) -> Void
    let kitapliga: () -> Void

    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @State private var cozum: CozumDurumu = .bekliyor
    @State private var deneme = 0
    /// Fare mantığı (bekleme, ayrılış, tıklama); değişiklikleri aşağıdaki duruma yazar.
    @State private var fare = OkumaFaresi()
    /// Vurgulanan sözcük ve açık baloncuk: sözcüklerin ve baloncuğun okuduğu tek kaynak.
    @State private var ustunde: Int? = nil
    @State private var baloncuk: Int? = nil
    @State private var onbellek = SayfaOnbellegi()
    /// Kaydırılabilir içeriğin altında görünmeyen kısım var: altta yumuşak solma ipucu.
    @State private var asagidaVar = false
    /// Kelime kartı açık: kâğıt bulanıklaşır (kaydırma görünümünün içinde; dışarıdan `.blur` ulaşmaz).
    @Environment(\.kartAcik) private var kartAcik

    var body: some View {
        let yazi = Tema.okumaOlcusu(yaziBoyutu)
        let olcu = OkumaOlculeri(yazi: yaziBoyutu, kutu: yazi.kutu)
        let hazir = onbellek.hazirla(metin: metin, sayfa: sayfa, cozum: cozum.cozum,
                                     surum: durum.kelimelerSurumu, kelimeler: durum.kelimeler)
        let acik = baloncuk

        // Kaydırma çubuğu yer kaplamaz: kâğıt ve araç çubuğu her sayfada aynı eksende durur
        // (kaydırma tekerlek, iz dörtgeni ve klavyeyle).
        ScrollView {
            kagit(hazir, olcu: olcu, bosluk: yazi.bosluk, acik: acik)
                .blur(radius: kartAcik ? 4 : 0)
                .animation(Tema.Hareket.solma, value: kartAcik)
                .padding(.top, OkuOlcu.kagidaKadar)
                .padding(.horizontal, OkuOlcu.yanPay)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.never)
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
            BaloncukKatmani(capa: capa, baloncuk: acik, parcalar: hazir.parcalar, olcu: olcu)
        }
        .onAppear { fareyiBagla() }
        // Kart açılınca açık ya da bekleyen baloncuk kapanır (örtünün üstünde keskin kalmasın).
        .onChange(of: kartAcik) { _, acik in
            if acik { fare.kapat() }
        }
        .task(id: "\(deneme)|\(durum.ayarlarTamam)") { await coz() }
    }

    // MARK: Kâğıt

    private func kagit(_ hazir: SayfaOnbellegi.Sonuc, olcu: OkumaOlculeri, bosluk: CGFloat, acik: Int?) -> some View {
        let resimliler = hazir.ogeler.indices.compactMap { i -> (oge: Int, parca: OkumaParcasi, boyut: CGFloat)? in
            guard let p = hazir.ogeler[i].parca, hazir.parcalar.indices.contains(p),
                  let b = SozcukGorunumu.resimBoyutu(hazir.parcalar[p], olcu) else { return nil }
            return (i, hazir.parcalar[p], b)
        }
        return VStack(alignment: .leading, spacing: 0) {
            AkisDuzeni(olcu: olcu) {
                ForEach(Array(hazir.ogeler.enumerated()), id: \.offset) { i, oge in
                    ogeGorunumu(i, oge, hazir, olcu: olcu, bosluk: bosluk, acik: acik)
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
            .frame(maxWidth: OkuOlcu.metinGenisligi, alignment: .leading)
            .environment(\.locale, Locale(identifier: "nl_NL"))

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
        }
        .overlay(alignment: .top) {
            if cozum.seritVar {
                Serit(durum: cozum, tekrar: { tekrarDene() })
                    .padding(.top, 14)
                    .transition(.opacity.combined(with: .offset(y: hareketiAzalt ? 0 : -4)))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Sayfa \(sayfa + 1) / \(max(metin.sayfalar.count, 1))"))
    }

    @ViewBuilder
    private func ogeGorunumu(_ sira: Int, _ oge: AkisOgesi, _ hazir: SayfaOnbellegi.Sonuc,
                             olcu: OkumaOlculeri, bosluk: CGFloat, acik: Int?) -> some View {
        switch oge.tur {
        case .sozcuk:
            if let i = oge.parca, hazir.parcalar.indices.contains(i) {
                let parca = hazir.parcalar[i]
                SozcukGorunumu(parca: parca, olcu: olcu, etiket: hazir.etiketler[sira] ?? parca.metin,
                               etkin: ustunde == parca.id, baloncukAcik: acik == parca.id, fare: fare,
                               tikla: { kartAc(parca, belirtecler: hazir.belirtecler) })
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
                .accessibilityHidden(true)
        case .bosluk, .yapisikBosluk:
            Color.clear.frame(width: bosluk, height: 1).accessibilityHidden(true)
        case .paragraf:
            Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
        }
    }

    // MARK: Eylemler

    private func kartAc(_ parca: OkumaParcasi, belirtecler: [Belirtec]) {
        guard let anahtar = parca.anahtar else { return }
        let tur = parca.tur ?? .diger
        let c = cumle(iceren: parca.id, belirtecler: belirtecler)
        Task { await durum.kartAc(anahtar, tur: tur, cumle: c) }
    }

    private func tekrarDene() {
        withAnimation(Tema.Hareket.solma) { cozum = .cozuluyor }
        deneme += 1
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
            ekranBaloncugu()
            sonrakiniHazirla()
        } catch is CancellationError {
            return
        } catch let h as YZHatasi {
            withAnimation(Tema.Hareket.solma) {
                switch h {
                case .ayarYok: cozum = .ayar(yetkisiz: false)
                case .yetkisiz: cozum = .ayar(yetkisiz: true)
                default: cozum = .hata
                }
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
        let parcalar = resimliMetin(belirtecler: belirtecle(metin.sayfalar[sayfa]), cozum: c, kelimeler: durum.kelimeler)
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
        fare.degisti = { u, b in
            ustunde = u
            baloncuk = b
        }
    }
}

// MARK: - Önbellek

/// Sayfanın belirteçleri, resimli parçaları, akış öğeleri ve VoiceOver etiketleri; yalnız sayfa,
/// çözüm ya da kelimeler değişince yeniden hesaplanır (gövde her çizimde yeniden belirteçlemez).
@MainActor
private final class SayfaOnbellegi {
    struct Sonuc {
        var belirtecler: [Belirtec] = []
        var parcalar: [OkumaParcasi] = []
        var ogeler: [AkisOgesi] = []
        var etiketler: [Int: String] = [:]
    }

    private struct Anahtar: Equatable {
        let metin: UUID
        let sayfa: Int
        let cozum: SayfaCozumu?
        let surum: Int
    }

    private var anahtar: Anahtar?
    private var belirtecAnahtari: (UUID, Int)?
    private var sonuc = Sonuc()

    func hazirla(metin: Metin, sayfa: Int, cozum: SayfaCozumu?, surum: Int,
                 kelimeler: [KelimeAnahtari: KelimeKaydi]) -> Sonuc {
        let yeni = Anahtar(metin: metin.id, sayfa: sayfa, cozum: cozum, surum: surum)
        if yeni == anahtar { return sonuc }
        if belirtecAnahtari.map({ $0 != (metin.id, sayfa) }) ?? true {
            sonuc.belirtecler = metin.sayfalar.indices.contains(sayfa) ? belirtecle(metin.sayfalar[sayfa]) : []
            belirtecAnahtari = (metin.id, sayfa)
        }
        sonuc.parcalar = resimliMetin(belirtecler: sonuc.belirtecler, cozum: cozum, kelimeler: kelimeler)
        sonuc.ogeler = akisOgeleri(sonuc.parcalar, baslik: sayfa == 0 ? metin.baslik : nil)
        sonuc.etiketler = erisimEtiketleri(sonuc.ogeler)
        anahtar = yeni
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

/// Kâğıdın üst boşluğunda ince durum şeridi: tanınıyor, tanınamadı · tekrar dene, bağlantı kur.
/// Metni itmez; hiçbiri hata dökümü gibi görünmez.
private struct Serit: View {
    let durum: CozumDurumu
    let tekrar: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            switch durum {
            case .cozuluyor:
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.8)
                    .frame(width: 14, height: 14)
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
            case .ayar(let yetkisiz):
                Image(systemName: yetkisiz ? "key" : "paintbrush.pointed")
                    .foregroundStyle(Tema.Renk.het)
                Text(yetkisiz ? "Bağlantı anahtarı kabul edilmedi" : "Resimler için bağlantıyı kur")
                Text("·").foregroundStyle(Tema.Renk.soluk)
                SettingsLink { Text("Ayarlar'ı aç") }
                    .buttonStyle(.link)
                    .foregroundStyle(Tema.Renk.de)
                    .fontWeight(.semibold)
            case .bekliyor, .hazir:
                EmptyView()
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

/// Tuvaldeki cam araç çubuğu: başlık (Fraunces), sayfa göstergesi, Dinle ve Kolaylaştır
/// (Plan 3: soluk, "yakında"), yazı boyutu. Denetimler tuvaldeki gibi 40 pt cam kapsül/daire;
/// çubuğun 26 pt köşesiyle eş merkezli durmak için sağda 8 pt pay.
private struct AracCubugu: View {
    let baslik: String
    let sayfa: Int
    let toplam: Int
    @Binding var yaziBoyutu: Double
    /// Yazı boyutu penceresi kapanınca okuyucuya odak (←/→ yeniden çalışsın).
    let odagaDon: () -> Void
    @State private var boyutAcik = false
    @Environment(\.kartAcik) private var kartAcik

    static let denetimYuksekligi: CGFloat = 40

    var body: some View {
        HStack(spacing: 8) {
            Text(baslik)
                .font(Tema.Yazi.baslik(18, agirlik: 600))
                .foregroundStyle(Tema.Renk.murekkep)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.locale, Locale(identifier: "nl_NL"))
                .accessibilityAddTraits(.isHeader)

            Text("\(sayfa + 1) / \(toplam)")
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Tema.Renk.ikincil)
                .contentTransition(.numericText())
                .padding(.horizontal, 8)
                .accessibilityLabel(Text("Sayfa \(sayfa + 1) / \(toplam)"))

            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    yakinda("Dinle", simge: "speaker.wave.2")
                    yakinda("Kolaylaştır", simge: "line.3.horizontal.decrease")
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
    }

    /// Henüz çalışmayan denetim: soluk cam kapsül, ipucu "yakında". Düğme değil (devre dışı
    /// düğmede ipucu görünmeyebilir); VoiceOver'a "Dinle, yakında" olarak okunur.
    private func yakinda(_ ad: String, simge: String) -> some View {
        Label(ad, systemImage: simge)
            .font(.system(size: 13, weight: .medium))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(Tema.Renk.soluk.opacity(0.55))
            .padding(.horizontal, 14)
            .frame(height: Self.denetimYuksekligi)
            .glassEffect(.regular, in: Capsule())
            .help("yakında")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(ad))
            .accessibilityValue(Text("yakında"))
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
