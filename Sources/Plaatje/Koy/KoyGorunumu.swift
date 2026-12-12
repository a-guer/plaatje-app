#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI

/// Köy (tuvaldeki `Koy.dc.html`): akşam ışığında perspektif kanal. de sol yakada, het sağ yakada
/// evler; fiiller kanalda tekne; sıfat ve zarflar pazarda tezgâh. Gök, uzak şehir ve kanal
/// `KoySahnesi` olarak pencerenin zemininde (`AnaGorunum`) bir kez çizilir; burada yalnız görünen
/// öğeler (`KoyDuzeni.gorunenler`) kurulur ve çekirdeğin verdiği sırayla (uzaktan yakına) çizilir.
///
/// Yürüme (K9): görünmez yükseklikte bir `ScrollView` sistemin kaydırma ivmesini verir;
/// `contentOffset.y / 140` yürüyüştür. ↑ ileri, ↓ geri bir adım. Fare konumu çekirdeğin isabet
/// testiyle üstündeki öğeyi bulur (evler tıklanmaz, yalnız adları görünür).
struct KoyGorunumu: View {
    /// Köydeki kelimeler (`durum.koy`, en yeni önce).
    let koy: [KoyKelimesi]

    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @State private var duzen: KoyDuzeni
    @State private var yuruyus: Double
    @State private var konum: ScrollPosition
    @State private var fare: CGPoint? = nil
    /// Yay ile yerleşmeyi bekleyen yeni evler (ilk görünüşte).
    @State private var bekleyenler: Set<KelimeAnahtari> = []
    /// Akşam yürüyüşünde yakılıp köye dönünce amber parıltıyla yanan evler (0,8 sn).
    @State private var parlayanlar: Set<KelimeAnahtari> = []
    /// Ekran görüntüsü günlüğü için kurulumun başlangıcı.
    @State private var kurulum = ContinuousClock.now
    @FocusState private var odakta: Bool

    /// Son ziyaretin tarihi (`UserDefaults`): sonra eklenen evler köy açılınca yerleşir.
    static let sonZiyaretAnahtari = "koySonZiyaret"

    init(koy: [KoyKelimesi]) {
        self.koy = koy
        let b = Baslatma.simdiki
        let duzen = KoyDuzeni(kelimeler: koy)
        // Ekran görüntüsü: `--yuruyus <adım>` kanal boyunca o kadar ilerlemiş açılır.
        let y = b.ekranModu ? min(b.koyYuruyus ?? 0, duzen.yuruyusSiniri) : 0
        _duzen = State(initialValue: duzen)
        _yuruyus = State(initialValue: y)
        _konum = State(initialValue: ScrollPosition(idType: Int.self, y: CGFloat(y * KoyDuzeni.adimYuksekligi)))
    }

    var body: some View {
        GeometryReader { g in
            let W = Double(g.size.width), H = Double(g.size.height)
            let ogeler = duzen.gorunenler(yuruyus: yuruyus, genislik: W, yukseklik: H)
            let ustteki = usttekiOge(W, H)
            ZStack(alignment: .topLeading) {
                ogeKatmani(ogeler, ustteki: ustteki)
                Fenerler(boyut: g.size)
                // Köy karanlığı (`koyKaranligi`, en çok %25): evlerin de üstünde. Kenar çubuğunun
                // arkasındaki şeridi `KoySahnesi` örter.
                GeceRenkleri.ortu.opacity(durum.koyKaranlik)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                yurume(g.size)
                arayuz
            }
            .onAppear { ekranGunlugu(ogeler.count) }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($odakta)
        .onKeyPress(.upArrow) { adim(1) }
        .onKeyPress(.downArrow) { adim(-1) }
        .onChange(of: koy) { duzen = KoyDuzeni(kelimeler: koy) }
        .onAppear {
            odakta = true
            yeniEvleriYerlestir()
            yakilanlariParlat()
        }
        .onDisappear { ziyaretiYaz() }
        // Uygulama günlerce açık kalabilir: Köy her açılışta 04:00 sınırını denetler (I1).
        .task { await durum.gunuYenile() }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Köy"))
    }

    // MARK: Öğeler

    private func ogeKatmani(_ ogeler: [KoyOgesi], ustteki: KelimeAnahtari?) -> some View {
        ZStack(alignment: .topLeading) {
            // Dizi sırası çizim sırasıdır: çekirdek uzaktan yakına verir, sonraki öndedir.
            ForEach(ogeler) { o in
                let bekliyor = bekleyenler.contains(o.id)
                let hareketli = bekliyor && !hareketiAzalt
                KoyOgesiGorunumu(oge: o, uzerinde: o.id == ustteki)
                    .background {
                        // Yürüyüşte yakılan ev: arkasında amber hale (0,8 sn'de söner).
                        if parlayanlar.contains(o.id) {
                            Ellipse()
                                .fill(GeceRenkleri.amberIsilti(0.75))
                                .padding(-(6 + 14 * CGFloat(o.k)))
                                .blur(radius: 8 + 16 * CGFloat(o.k))
                                .transition(.opacity)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(ogeErisimMetni(o)))
                    .scaleEffect(hareketli ? 0.6 : 1, anchor: .bottom)
                    .offset(y: hareketli ? 18 : 0)
                    .opacity(bekliyor ? 0 : o.saydamlik)
                    .position(x: o.x + o.genislik / 2, y: o.y + o.yukseklik / 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityElement(children: .contain)
        .accessibilityAdjustableAction { yon in
            switch yon {
            case .increment: _ = adim(1)
            case .decrement: _ = adim(-1)
            @unknown default: break
            }
        }
    }

    /// Fare altındaki en öndeki öğe (çekirdeğin isabet testi). Ekran görüntüsünde `--koy-fare`.
    private func usttekiOge(_ W: Double, _ H: Double) -> KelimeAnahtari? {
        if durum.ekranModu, let lemma = Baslatma.simdiki.koyFare { return KelimeAnahtari(lemma: lemma, anlamNo: 1) }
        guard let fare else { return nil }
        return duzen.oge(x: Double(fare.x), y: Double(fare.y), yuruyus: yuruyus, genislik: W, yukseklik: H)?.id
    }

    // MARK: Yürüme

    /// Görünmez içerik: pencere yüksekliği + yürünebilecek derinlik × 140.
    private func yurume(_ boyut: CGSize) -> some View {
        ScrollView(.vertical) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: boyut.height + CGFloat(duzen.yuruyusSiniri * KoyDuzeni.adimYuksekligi))
                .contentShape(Rectangle())
        }
        .scrollIndicators(.never)
        .scrollPosition($konum)
        .ignoresSafeArea()
        .onScrollGeometryChange(for: Double.self) { g in
            Double(g.contentOffset.y + g.contentInsets.top) / KoyDuzeni.adimYuksekligi
        } action: { _, yeni in
            yuruyus = yeni
        }
        .onContinuousHover { faz in
            switch faz {
            case .active(let nokta): fare = nokta
            case .ended: fare = nil
            }
        }
        .accessibilityHidden(true)
    }

    /// Bir derinlik adımı ileri (+1) ya da geri (−1); yürüyüş sınırında durur.
    private func adim(_ yon: Double) -> KeyPress.Result {
        let hedef = min(max(0, yuruyus.rounded() + yon), duzen.yuruyusSiniri)
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) {
            konum.scrollTo(y: CGFloat(hedef * KoyDuzeni.adimYuksekligi))
        }
        return .handled
    }

    // MARK: Çipler ve alt kart

    private var arayuz: some View {
        VStack(spacing: 0) {
            if !koy.isEmpty {
                KoyCipleri(cipler: koyCipleri(duzen.sayilar))
                    .padding(.top, 22)
                    .padding(.horizontal, 22)
                    .transition(.opacity)
            }
            Spacer(minLength: 0)
            KoyAltKartiGorunumu(
                kart: koyAltKarti(sonuk: durum.anlik.sonukler.count, evSayisi: koy.count),
                yuruyus: yuruyuseCik,
                okumayaGit: { withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { durum.okuyaGit() } })
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// "Akşam yürüyüşü": anlık görüntü önce tazelenir (gün sınırı geçtiyse bugünün lambaları), sonra
    /// yürüyüş yay ile açılır.
    private func yuruyuseCik() {
        let hareket = Tema.Hareket.uygun(hareketiAzalt)
        Task { @MainActor in
            guard let taze = await durum.yuruyusIcinTazele() else { return }
            withAnimation(hareket) { durum.yuruyusuBaslat(taze) }
        }
    }

    // MARK: Yeni evler ve ziyaret

    /// Son ziyaretten sonra eklenen evler (en çok 12) 0,06 sn arayla yay ile yerleşir; "Hareketi
    /// azalt"ta yalnız solar. Ekran görüntüsünde yerleşme yok (görüntü kararlı olsun).
    private func yeniEvleriYerlestir() {
        guard !durum.ekranModu else { return }
        let son = UserDefaults.standard.object(forKey: Self.sonZiyaretAnahtari) as? Date
        let yeniler = koyYeniEvleri(koy, sonZiyaret: son).map(\.anahtar)
        guard !yeniler.isEmpty else { return }
        bekleyenler = Set(yeniler)
        let hareket = Tema.Hareket.uygun(hareketiAzalt)
        Task { @MainActor in
            // Bekleyen hâl bir kez çizilsin; sonra sırayla yerleşir.
            try? await Task.sleep(for: .milliseconds(80))
            for (n, a) in yeniler.enumerated() {
                withAnimation(hareket.delay(0.06 * Double(n))) { _ = bekleyenler.remove(a) }
            }
        }
    }

    /// Akşam yürüyüşünden dönüş: o yürüyüşte yakılan evler amber parıltıyla belirir ve 0,8 sn'de
    /// söner (yalnız ışık; "Hareketi azalt"ta da aynı, hareket yok).
    private func yakilanlariParlat() {
        let yananlar = durum.yuruyusteYananlariAl()
        guard !yananlar.isEmpty else { return }
        parlayanlar = yananlar
        Task { @MainActor in
            // Parlak hâl bir kez çizilsin; sonra söner.
            try? await Task.sleep(for: .milliseconds(80))
            withAnimation(.easeOut(duration: 0.8)) { parlayanlar = [] }
        }
    }

    /// Bölümden çıkınca ziyaret tarihi yazılır (ekran ve örnek modunda yazılmaz: gerçek ayara dokunulmaz).
    private func ziyaretiYaz() {
        guard !durum.ekranModu, !durum.ornekModu else { return }
        UserDefaults.standard.set(Date(), forKey: Self.sonZiyaretAnahtari)
    }

    private func ekranGunlugu(_ ogeSayisi: Int) {
        guard durum.ekranModu else { return }
        let ms = CizimOlcumu.ms(ContinuousClock.now - kurulum)
        FileHandle.standardError.write(Data(("ekran: köy öğe \(ogeSayisi) kurulum \(ms) ms "
            + "(ev \(koy.count), yürüyüş \(yuruyus))\n").utf8))
    }
}

// MARK: - Fenerler

/// Tuvaldeki altı rıhtım feneri (içerik genişliğine oranlı x, 900'lük sahnede taban, ölçek `s`).
/// "Hareketi azalt" kapalıyken ışıltı 4 sn'de bir %6 nefes alır.
private struct Fenerler: View {
    let boyut: CGSize

    static let yerler: [(x: CGFloat, taban: CGFloat, s: CGFloat)] = [
        (0.252, 860, 0.95), (0.319, 730, 0.63), (0.395, 590, 0.32),
        (0.746, 860, 0.95), (0.679, 730, 0.63), (0.603, 590, 0.32),
    ]

    var body: some View {
        let sy = boyut.height / 900
        ZStack(alignment: .topLeading) {
            ForEach(Self.yerler.indices, id: \.self) { i in
                let f = Self.yerler[i]
                let direk = 130 * f.s * sy
                let bas = (12 * f.s + 4) * sy
                let yukseklik = direk + 8 * sy
                Fener(direk: direk, bas: bas)
                    .frame(width: max(bas, 3), height: yukseklik)
                    .position(x: f.x * boyut.width + 1.5, y: f.taban * sy - yukseklik / 2)
            }
        }
        .frame(width: boyut.width, height: boyut.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct Fener: View {
    let direk: CGFloat
    let bas: CGFloat
    @State private var nefes = false
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        ZStack {
            Rectangle()
                .fill(GeceRenkleri.fenerDiregi)
                .frame(width: 3, height: direk)
                .frame(maxHeight: .infinity, alignment: .bottom)
            ZStack {
                // `0 0 22px 10px rgba(255,211,122,0.5)`
                Circle()
                    .fill(GeceRenkleri.amberIsilti(0.5))
                    .frame(width: bas + 20, height: bas + 20)
                    .blur(radius: 11)
                    .opacity(nefes ? 0.94 : 1)
                Circle()
                    .fill(GeceRenkleri.lambaIsigi)
                    .frame(width: bas, height: bas)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .onAppear {
            guard !hareketiAzalt else { return }
            withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) { nefes = true }
        }
        .onChange(of: hareketiAzalt) { _, azalt in
            if azalt { withAnimation(Tema.Hareket.solma) { nefes = false } }
        }
    }
}

// MARK: - Üst çipler

/// Tuvaldeki 40 pt gece camı kapsülleri: de yakası solda, het yakası sağda, kanal (ve pazar) ortada.
/// Sığmazsa iki sıra.
private struct KoyCipleri: View {
    let cipler: [String]

    var body: some View {
        if cipler.count >= 3 {
            let orta = [cipler[1]] + cipler.dropFirst(3)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    KoyCipi(metin: cipler[0])
                    Spacer(minLength: 12)
                    ForEach(orta, id: \.self) { KoyCipi(metin: $0) }
                    Spacer(minLength: 12)
                    KoyCipi(metin: cipler[2])
                }
                VStack(spacing: 10) {
                    HStack(spacing: 12) {
                        KoyCipi(metin: cipler[0])
                        Spacer(minLength: 12)
                        KoyCipi(metin: cipler[2])
                    }
                    HStack(spacing: 12) {
                        ForEach(orta, id: \.self) { KoyCipi(metin: $0) }
                    }
                }
            }
        } else {
            HStack(spacing: 12) { ForEach(cipler, id: \.self) { KoyCipi(metin: $0) } }
        }
    }
}

/// Bir çip: baştaki "de"/"het" italik Fraunces 20 (de mavi, het turuncu), kalanı 14 pt yarı kalın.
private struct KoyCipi: View {
    let metin: String

    var body: some View {
        let parca = Self.ayir(metin)
        HStack(spacing: 8) {
            if let artikel = parca.artikel {
                Text(verbatim: artikel)
                    .font(Tema.Yazi.baslik(20, agirlik: 600, italik: true))
                    .foregroundStyle(artikel == "het" ? GeceRenkleri.cipHet : GeceRenkleri.cipDe)
                    .environment(\.locale, Locale(identifier: "nl_NL"))
            }
            Text(verbatim: parca.kalan)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(GeceRenkleri.yazi)
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 16)
        .frame(height: 40)
        .camYuzey(Capsule(), ton: GeceRenkleri.camTonu)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(metin))
    }

    /// Çip metninin başındaki artikel ("de yakası · 9 ev" → "de", "yakası · 9 ev").
    static func ayir(_ m: String) -> (artikel: String?, kalan: String) {
        for a in ["de", "het"] where m.hasPrefix(a + " ") { return (a, String(m.dropFirst(a.count + 1))) }
        return (nil, m)
    }
}

// MARK: - Alt cam kart

/// Tuvaldeki açık cam kart: en çok 560 pt, 28 pt köşe. Başlık Fraunces 20, açıklama 13 pt; sağda
/// mürekkep kapsül düğme ("Akşam yürüyüşü" ya da "Okumaya git"). Gece sahnesinde açık görünümle
/// çizilir; "Saydamlığı azalt"ta opak kâğıt.
private struct KoyAltKartiGorunumu: View {
    let kart: KoyAltKarti
    let yuruyus: () -> Void
    let okumayaGit: () -> Void
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(kart.baslik)
                    .font(Tema.Yazi.baslik(20, agirlik: 600))
                    .foregroundStyle(Tema.Renk.murekkep)
                    .contentTransition(.opacity)
                Text(kart.aciklama)
                    .font(.system(size: 13))
                    .foregroundStyle(Tema.Renk.ikincil)
                    .contentTransition(.opacity)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            switch kart.dugme {
            case .yuruyus?:
                KoyDugmesi(baslik: "Akşam yürüyüşü", simge: "lightbulb.fill", simgeRengi: GeceRenkleri.yanik,
                           eylem: yuruyus)
                    .transition(.opacity)
            case .okumayaGit?:
                KoyDugmesi(baslik: "Okumaya git", simge: "book.pages", simgeRengi: GeceRenkleri.krem,
                           eylem: okumayaGit)
                    .transition(.opacity)
            case nil:
                EmptyView()
            }
        }
        .padding(.vertical, 14)
        .padding(.leading, 22)
        .padding(.trailing, kart.dugme == nil ? 22 : 14)
        .frame(maxWidth: 560)
        .camYuzey(RoundedRectangle(cornerRadius: 28, style: .continuous), ton: Color.white.opacity(0.55))
        .shadow(color: Color.black.opacity(0.35), radius: 30, y: 20)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: kart)
        .environment(\.colorScheme, .light)
    }
}

/// 48 pt mürekkep kapsül: fareyle üstünde hafif açılır, basılınca küçülür ("Hareketi azalt"ta yalnız ton).
private struct KoyDugmesi: View {
    let baslik: String
    let simge: String
    let simgeRengi: Color
    let eylem: () -> Void

    var body: some View {
        Button(action: eylem) {
            HStack(spacing: 10) {
                Image(systemName: simge)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(simgeRengi)
                Text(baslik)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(GeceRenkleri.krem)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 22)
            .frame(height: 48)
        }
        .buttonStyle(MurekkepKapsul())
    }
}

private struct MurekkepKapsul: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Govde(etiket: configuration.label, basili: configuration.isPressed)
    }

    private struct Govde<Etiket: View>: View {
        let etiket: Etiket
        let basili: Bool
        @State private var uzerinde = false
        @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

        var body: some View {
            etiket
                .background(GeceRenkleri.murekkep, in: Capsule())
                .overlay(Capsule().fill(Color.white.opacity(basili ? 0.1 : (uzerinde ? 0.06 : 0))))
                .contentShape(Capsule())
                .scaleEffect(basili && !hareketiAzalt ? 0.97 : 1)
                .onHover { uzerinde = $0 }
                .animation(Tema.Hareket.dokunus, value: uzerinde)
                .animation(Tema.Hareket.dokunus, value: basili)
        }
    }
}
#endif
