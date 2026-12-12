#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI

// Akşam yürüyüşü (tuvaldeki `Tekrar.dc.html`): gece, üstte bu akşamın lambaları, ortada en çok 560 pt
// açık cam kart, altta her an "Köye dön". Gök ve renkler Köy'le ortak (`GeceRenkleri`, `YildizliGok`,
// R2-17). Bütün kararlar (sıra, yön, soru metinleri, kalan metni, VoiceOver cümlesi) çekirdekten
// gelir (`AksamYuruyusu`, `yuruyusSorusu`, `lambaErisimMetni`); görünüm yalnız çizer ve düğme
// olaylarını `UygulamaDurumu`'na iletir.
//
// Klavye: boşluk "Göster", ↩ ya da → "Hatırladım, lambayı yak" (bitince "Köye dön"), ← "Az sonra
// tekrar", Esc "Köye dön".

extension GeceRenkleri {
    /// Yürüyüşün gök durakları (tuval): gök `#1A2440 → #2B3A62` %45'e kadar, altında yer
    /// `#3A4A3E → #26362A`.
    static let yuruyusGokDuraklari: [Gradient.Stop] = [
        .init(color: renk(0x1A2440), location: 0), .init(color: renk(0x2B3A62), location: 0.45),
        .init(color: renk(0x3A4A3E), location: 0.452), .init(color: renk(0x26362A), location: 1),
    ]
    /// Bulanık ev siluetleri (tuval): iki kahve tonu.
    static let yuruyusEvi = renk(0x5E3A2C)
    static let yuruyusEviKoyu = renk(0x4A3226)
    /// Sorudaki resmin halkası (`#3A3430`); cevapta halka yanık amber olur.
    static let resimHalkasi = renk(0x3A3430)
}

/// Kartın ölçüleri. `normal` tuvaldeki değerlerdir (240 pt resim, Fraunces 28/44); `sikisik` kısa
/// pencerede aynı düzeni orantılı küçültür. Hangisinin sığdığına `ViewThatFits` karar verir.
struct YuruyusOlcu: Equatable, Sendable {
    var resim: CGFloat
    var kartUst: CGFloat
    var kartAlt: CGFloat
    var aralik: CGFloat
    var soru: CGFloat
    var artikel: CGFloat
    var kelime: CGFloat
    var anlam: CGFloat
    var dikeyPay: CGFloat
    var sutunAraligi: CGFloat

    /// Resmin halkası (her iki ölçüde).
    static let halka: CGFloat = 6
    /// Düğme yüksekliği (her iki ölçüde).
    static let dugme: CGFloat = 52
    /// Kartın en çok genişliği.
    static let enGenis: CGFloat = 560
    static let kose: CGFloat = 36

    var resimAlani: CGFloat { resim + 2 * Self.halka }

    static let normal = YuruyusOlcu(resim: 240, kartUst: 30, kartAlt: 26, aralik: 18, soru: 28, artikel: 24,
                                    kelime: 44, anlam: 19, dikeyPay: 40, sutunAraligi: 22)
    static let sikisik = YuruyusOlcu(resim: 176, kartUst: 22, kartAlt: 20, aralik: 12, soru: 24, artikel: 21,
                                     kelime: 36, anlam: 17, dikeyPay: 16, sutunAraligi: 14)
}

/// de mavi, het turuncu (açık görünümde tuvaldeki `#2F6FC6` / `#B5541F`); artikelsiz yerlerde soluk.
private func yuruyusArtikelRengi(_ a: Artikel?) -> Color {
    switch a {
    case .de: Tema.Renk.de
    case .het: Tema.Renk.het
    case nil: Tema.Renk.soluk
    }
}

/// Fare olayı bir çift (ya da üçlü) tıklamanın devamı mı. "Göster"e çift tıklanınca ikinci tıklama
/// yerine gelen "Hatırladım"a; son kartta "Hatırladım"a çift tıklanınca "Köye dön"e düşer. Kullanıcının
/// sistemdeki çift tıklama hızına göre ölçülür. Klavye ve VoiceOver olaylarında her zaman false
/// (`clickCount` yalnız fare olaylarında okunur; başka olayda okumak istisna fırlatır).
@MainActor
private func ciftTiklamaninDevami() -> Bool {
    guard let olay = NSApp.currentEvent, olay.type == .leftMouseUp || olay.type == .leftMouseDown else { return false }
    return olay.clickCount >= 2
}

/// Şimdiki olay bir sol fare tıklaması mı. Klavye, VoiceOver ve erişilebilirlik eylemleri çift tıklama artığı
/// olamaz: süre emniyeti yalnız fareyle gelen gösterim ve cevaba uygulanır (Plan 2 NB2).
@MainActor
private func fareTiklamasi() -> Bool {
    guard let olay = NSApp.currentEvent else { return false }
    return olay.type == .leftMouseUp || olay.type == .leftMouseDown
}

// MARK: - Zemin

/// Yürüyüşün tam pencere zemini (`AnaGorunum`): yürüyüş duraklarıyla yıldızlı gök ve ay, ufukta
/// bulanık ev siluetleri ve iki amber pencere parıltısı (tuvaldeki konumlar, 1440×900'e oranlı).
struct YuruyusSahnesi: View {
    /// Tuvaldeki ev kutusunun (sol %8, alt %18, 140×180) `box-shadow` kopyaları: kaydırma ve ton.
    private static let evler: [(dx: CGFloat, dy: CGFloat, koyu: Bool)] = [
        (0, 0, false), (220, -30, true), (440, 10, false), (820, -20, true), (1040, 20, false),
    ]
    /// Pencere parıltıları: evin solundan 50, altından 90 pt; birinci, ikinci ve dördüncü evde.
    private static let pencereler: [(dx: CGFloat, dy: CGFloat)] = [(0, 0), (220, -30), (820, -20)]

    var body: some View {
        ZStack {
            YildizliGok(duraklar: GeceRenkleri.yuruyusGokDuraklari)
            GeometryReader { g in
                let W = g.size.width, H = g.size.height
                let sx = W / 1440, s = H / 900
                // İlk evin sol kenarı ve alt kenarı.
                let sol = 0.08 * W, alt = H - 0.18 * H
                ZStack(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        ForEach(Self.evler.indices, id: \.self) { i in
                            let e = Self.evler[i]
                            Rectangle()
                                .fill(e.koyu ? GeceRenkleri.yuruyusEviKoyu : GeceRenkleri.yuruyusEvi)
                                .frame(width: 140 * s, height: 180 * s)
                                .position(x: sol + e.dx * sx + 70 * s, y: alt + e.dy * s - 90 * s)
                        }
                    }
                    .frame(width: W, height: H, alignment: .topLeading)
                    .blur(radius: 6)
                    .opacity(0.8)
                    ZStack(alignment: .topLeading) {
                        ForEach(Self.pencereler.indices, id: \.self) { i in
                            let p = Self.pencereler[i]
                            Circle()
                                .fill(GeceRenkleri.yanik)
                                .frame(width: 40 * s, height: 40 * s)
                                .position(x: sol + p.dx * sx + (50 + 20) * s, y: alt + p.dy * s - (90 + 20) * s)
                        }
                    }
                    .frame(width: W, height: H, alignment: .topLeading)
                    .blur(radius: 8)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Yürüyüş

struct YuruyusGorunumu: View {
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @FocusState private var odakta: Bool
    /// Her cevapta artar: kartın kimliği. Aynı kart hemen yeniden gelse de (tek kart kaldıysa) giden
    /// kart kayarak çıkar, gelen sağdan girer.
    @State private var kartSirasi = 0
    /// Son "Göster"in anı (sistem çalışma süresi): hemen ardından gelen düğme cevabı yok sayılır.
    @State private var gosterimAni: TimeInterval? = nil

    /// Yürüyüş yalnız `yuruyusuBaslat` ile açılır; yine de yoksa bitmiş, boş bir yürüyüş çizilir.
    private var yuruyus: AksamYuruyusu { durum.yuruyus ?? AksamYuruyusu(kartlar: []) }

    var body: some View {
        ViewThatFits(in: .vertical) {
            sutun(.normal)
            sutun(.sikisik)
            ScrollView(.vertical) { sutun(.sikisik) }
                .scrollIndicators(.never)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusable()
        .focusEffectDisabled()
        .focused($odakta)
        .onKeyPress(.space) { gosterTusu() }
        .onKeyPress(.return) { hatirladimTusu() }
        .onKeyPress(.rightArrow) { hatirladimTusu() }
        .onKeyPress(.leftArrow) { azSonraTusu() }
        .onAppear { odakta = true }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Akşam yürüyüşü"))
        .accessibilityAction(.escape) { don() }
    }

    private func sutun(_ o: YuruyusOlcu) -> some View {
        VStack(spacing: o.sutunAraligi) {
            LambaSeridi(lambalar: yuruyus.lambalar, kalan: yuruyus.kalanMetni)
            kartAlani(o)
            KoyeDonBaglantisi(eylem: don)
        }
        .padding(.vertical, o.dikeyPay)
        .padding(.horizontal, 24)
    }

    private func kartAlani(_ o: YuruyusOlcu) -> some View {
        ZStack {
            if let kart = yuruyus.simdiki {
                YuruyusKartiGorunumu(kart: kart, gosterildi: yuruyus.gosterildi, olcu: o,
                                     goster: goster, cevapla: dugmeyleCevapla)
                    .id(kartSirasi)
                    .transition(kartGecisi)
            } else {
                BittiKarti(metin: yuruyus.kalanMetni, olcu: o, don: don)
                    .transition(hareketiAzalt ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .frame(maxWidth: YuruyusOlcu.enGenis)
    }

    /// Giden kart sola kayıp solar, gelen sağdan gelir (yay); "Hareketi azalt"ta yalnız solma.
    private var kartGecisi: AnyTransition {
        hareketiAzalt ? .opacity : .asymmetric(insertion: .offset(x: 72).combined(with: .opacity),
                                               removal: .offset(x: -72).combined(with: .opacity))
    }

    // MARK: Olaylar

    private func goster() {
        // Yalnız fareyle gösterim bir çift tıklamanın ilki olabilir (klavye ya da VoiceOver gösterimi değil).
        gosterimAni = fareTiklamasi() ? ProcessInfo.processInfo.systemUptime : nil
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { durum.yuruyusGoster() }
    }

    /// Cevap düğmeleri: çift tıklamanın ikincisi (`clickCount`) ve fareyle "Göster"den sonraki çift tıklama
    /// süresi (en çok 0,5 sn) içindeki fare basışı yok sayılır (`AksamYuruyusu.dugmeCevabiKabul`, ikinci
    /// emniyet). VoiceOver ve klavyeyle düğme etkinleştirmesi hiç yutulmaz (Plan 2 NB2). Klavye kısayolları
    /// buradan geçmez.
    private func dugmeyleCevapla(_ hatirladi: Bool) {
        guard !ciftTiklamaninDevami(),
              !fareTiklamasi() || AksamYuruyusu.dugmeCevabiKabul(gosterimAni, ProcessInfo.processInfo.systemUptime,
                                                                 NSEvent.doubleClickInterval) else { return }
        cevapla(hatirladi)
    }

    /// Yalnız kart gerçekten ilerlediyse yeni kart kimliği (yok sayılan cevapta kart kaymaz).
    private func cevapla(_ hatirladi: Bool) {
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) {
            if durum.yuruyusCevapla(hatirladi: hatirladi) { kartSirasi &+= 1 }
        }
    }

    private func don() {
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { durum.yuruyustenDon() }
    }

    private func gosterTusu() -> KeyPress.Result {
        guard yuruyus.simdiki != nil, !yuruyus.gosterildi else { return .ignored }
        goster()
        return .handled
    }

    private func hatirladimTusu() -> KeyPress.Result {
        if yuruyus.bitti {
            don()
            return .handled
        }
        guard yuruyus.gosterildi else { return .ignored }
        cevapla(true)
        return .handled
    }

    private func azSonraTusu() -> KeyPress.Result {
        guard yuruyus.gosterildi else { return .ignored }
        cevapla(false)
        return .handled
    }
}

// MARK: - Lamba şeridi

/// Tuvaldeki üst cam şerit: her kart için 22 pt lamba (yanık `#FFD37A` dolu, sönük krem %60 çizgi) ve
/// yanında 13 pt kalan metni. VoiceOver için tek öğe: "Yanan lamba: 2 / 6".
private struct LambaSeridi: View {
    let lambalar: [Bool]
    let kalan: String

    var body: some View {
        HStack(spacing: 10) {
            ForEach(lambalar.indices, id: \.self) { i in
                LambaSimgesi(yanik: lambalar[i])
            }
            Text(kalan)
                .font(.system(size: 13))
                .foregroundStyle(GeceRenkleri.yazi)
                .contentTransition(.opacity)
                .padding(.leading, 6)
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.vertical, 8)
        .padding(.horizontal, 16)
        .camYuzey(Capsule(), ton: Color.white.opacity(0.16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(lambaErisimMetni(yanan: lambalar.filter { $0 }.count, toplam: lambalar.count)))
    }
}

/// Lambanın yanış karesi: ölçek ve amber ışıltı.
private struct LambaKaresi: Sendable {
    var olcek: CGFloat = 1
    var isilti: Double = 0
}

/// Bir lamba. Yanınca yay: ölçek 0,7 → 1,15 → 1 ve 0,6 sn amber parıltı; "Hareketi azalt"ta yalnız
/// renk geçişi.
private struct LambaSimgesi: View {
    let yanik: Bool
    @State private var tetik = 0
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        // Animasyon kapanışı `@Sendable`: renk önceden alınır.
        let isik = GeceRenkleri.yanik
        let simgeGecisi: ContentTransition = hareketiAzalt ? .opacity : .symbolEffect(.replace)
        Image(systemName: yanik ? "lightbulb.fill" : "lightbulb")
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(yanik ? GeceRenkleri.yanik : GeceRenkleri.krem.opacity(0.6))
            .contentTransition(simgeGecisi)
            .frame(width: 22, height: 22)
            .keyframeAnimator(initialValue: LambaKaresi(), trigger: tetik) { icerik, kare in
                icerik
                    .scaleEffect(kare.olcek)
                    .shadow(color: isik.opacity(0.95 * kare.isilti), radius: 9)
            } keyframes: { _ in
                KeyframeTrack(\.olcek) {
                    MoveKeyframe(0.7)
                    SpringKeyframe(1.15, duration: 0.2, spring: .snappy)
                    SpringKeyframe(1, duration: 0.4, spring: .bouncy)
                }
                KeyframeTrack(\.isilti) {
                    MoveKeyframe(0)
                    LinearKeyframe(1, duration: 0.12)
                    LinearKeyframe(1, duration: 0.13)
                    CubicKeyframe(0, duration: 0.35)
                }
            }
            .animation(Tema.Hareket.solma, value: yanik)
            .onChange(of: yanik) { eski, yeni in
                if yeni && !eski && !hareketiAzalt { tetik &+= 1 }
            }
    }
}

// MARK: - Kart

/// Açık cam kart (36 pt köşe, büyük gölge): gece sahnesinde açık görünümle çizilir; "Saydamlığı
/// azalt"ta opak kâğıt.
private struct YuruyusCami: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        let sekil = RoundedRectangle(cornerRadius: YuruyusOlcu.kose, style: .continuous)
        content
            .camYuzey(sekil, ton: Color.white.opacity(0.68))
            .overlay {
                sekil.strokeBorder(Color.white.opacity(0.6), lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
            .shadow(color: Color.black.opacity(0.45), radius: 45, y: 30)
            .environment(\.colorScheme, .light)
    }
}

/// Bir kart: yer satırı, resim (ya da kelime dairesi), soru ve "Göster"; cevapta artikel + kelime,
/// anlam (Türkçe yalnız burada) ve iki cevap düğmesi.
private struct YuruyusKartiGorunumu: View {
    let kart: YuruyusKarti
    let gosterildi: Bool
    let olcu: YuruyusOlcu
    let goster: () -> Void
    let cevapla: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        let soru = yuruyusSorusu(yer: kart.yer, artikel: kart.artikel, yon: kart.yon)
        VStack(spacing: olcu.aralik) {
            YerSatiri(soru: soru)
            ResimAlani(kart: kart, gosterildi: gosterildi, olcu: olcu)
            if gosterildi {
                cevap
                    .transition(hareketiAzalt ? .opacity : .opacity.combined(with: .offset(y: 10)))
            } else {
                sorusu(soru)
                    .transition(.opacity)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.top, olcu.kartUst)
        .padding(.horizontal, 30)
        .padding(.bottom, olcu.kartAlt)
        .frame(maxWidth: .infinity)
        .modifier(YuruyusCami())
        .accessibilityElement(children: .contain)
    }

    private func sorusu(_ soru: YuruyusSorusu) -> some View {
        VStack(spacing: olcu.aralik) {
            VStack(spacing: 10) {
                Text(soru.soru)
                    .font(Tema.Yazi.baslik(olcu.soru, agirlik: 600))
                    .foregroundStyle(Tema.Renk.murekkep)
                Text(soru.ipucu)
                    .font(.system(size: 14))
                    .foregroundStyle(Tema.Renk.soluk)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            YuruyusDugmesi(baslik: "Göster", tur: .murekkep, yaziBoyutu: 16, yatayPay: 30, eylem: goster)
                .help("Göster (boşluk)")
        }
    }

    private var cevap: some View {
        VStack(spacing: olcu.aralik) {
            VStack(spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if let a = kart.artikel {
                        Text(verbatim: a.rawValue)
                            .font(Tema.Yazi.baslik(olcu.artikel, agirlik: 500, italik: true))
                            .foregroundStyle(yuruyusArtikelRengi(a))
                    }
                    Text(verbatim: kart.lemma)
                        .font(Tema.Yazi.baslik(olcu.kelime, agirlik: 650))
                        .foregroundStyle(Tema.Renk.murekkep)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .environment(\.locale, Locale(identifier: "nl_NL"))
                .accessibilityElement(children: .combine)
                Text(kart.anlam)
                    .font(.system(size: olcu.anlam))
                    .foregroundStyle(Tema.Renk.murekkep)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { dugmeler }
                VStack(spacing: 10) { dugmeler }
            }
        }
    }

    @ViewBuilder
    private var dugmeler: some View {
        // Çift tıklamanın ikincisi cevap sayılmaz: "Göster"in yerine gelen düğmeye düşmüştür
        // (süzgeç `YuruyusGorunumu.dugmeyleCevapla`'da).
        YuruyusDugmesi(baslik: "Az sonra tekrar", tur: .acik, yatayPay: 22) {
            cevapla(false)
        }
        .help("Az sonra tekrar (←)")
        YuruyusDugmesi(baslik: "Hatırladım, lambayı yak", simge: "lightbulb.fill", simgeRengi: GeceRenkleri.yanik,
                       tur: .murekkep) {
            cevapla(true)
        }
        .help("Hatırladım, lambayı yak (↩ ya da →)")
    }
}

/// Kartın üstündeki 13 pt yarı kalın yer satırı ("de yakasında bir ev"); solunda yer simgesi
/// (ev için de/het renginde).
private struct YerSatiri: View {
    let soru: YuruyusSorusu

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: soru.yerSimgesi)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(yuruyusArtikelRengi(soru.yerVurgusu))
                .accessibilityHidden(true)
            Text(soru.yerSatiri)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Tema.Renk.soluk)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 240 pt resim, 6 pt halka (`#3A3430`). Kelimeden yönünde soru sırasında resmin yerinde aynı boyutta
/// krem daire içinde artikel ve kelime durur. Cevapta resim (yay ile) belirir, halka yanık amber olur
/// ve arkasında 50 pt amber ışık yanar.
private struct ResimAlani: View {
    let kart: YuruyusKarti
    let gosterildi: Bool
    let olcu: YuruyusOlcu
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        let alan = olcu.resimAlani
        ZStack {
            // `0 0 50px 12px rgba(255,211,122,0.6)`
            Circle()
                .fill(GeceRenkleri.amberIsilti(0.6))
                .frame(width: alan + 24, height: alan + 24)
                .blur(radius: 25)
                .opacity(gosterildi ? 1 : 0)
                .accessibilityHidden(true)
            Circle()
                .fill(gosterildi ? GeceRenkleri.yanik : GeceRenkleri.resimHalkasi)
                .frame(width: alan, height: alan)
                .accessibilityHidden(true)
            ic
                .frame(width: olcu.resim, height: olcu.resim)
        }
        .frame(width: alan, height: alan)
    }

    @ViewBuilder
    private var ic: some View {
        if kart.yon == .resimden || gosterildi {
            SVGResmi(kart.resim, boyut: olcu.resim, cerceve: false)
                .accessibilityElement()
                .accessibilityLabel(Text("Bu evin resmi"))
                .accessibilityAddTraits(.isImage)
                .transition(hareketiAzalt ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
        } else {
            KelimeDairesi(kart: kart, olcu: olcu)
                .transition(.opacity)
        }
    }
}

/// Kelimeden yönünün sorusu: krem daire içinde artikel (Fraunces italik, de/het renginde) ve kelime
/// (Fraunces 44).
private struct KelimeDairesi: View {
    let kart: YuruyusKarti
    let olcu: YuruyusOlcu

    var body: some View {
        ZStack {
            Circle().fill(GeceRenkleri.krem)
            VStack(spacing: 0) {
                if let a = kart.artikel {
                    Text(verbatim: a.rawValue)
                        .font(Tema.Yazi.baslik(olcu.artikel, agirlik: 500, italik: true))
                        .foregroundStyle(yuruyusArtikelRengi(a))
                }
                Text(verbatim: kart.lemma)
                    .font(Tema.Yazi.baslik(olcu.kelime, agirlik: 650))
                    .foregroundStyle(Tema.Renk.murekkep)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .frame(width: olcu.resim * 0.82)
            .environment(\.locale, Locale(identifier: "nl_NL"))
        }
        .accessibilityElement(children: .combine)
    }
}

/// Yürüyüş bitti: kartın yerinde Fraunces 28 kalan metni ve "Köye dön" mürekkep kapsül.
private struct BittiKarti: View {
    let metin: String
    let olcu: YuruyusOlcu
    let don: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            Text(metin)
                .font(Tema.Yazi.baslik(28, agirlik: 600))
                .foregroundStyle(Tema.Renk.murekkep)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            // Son karttaki "Hatırladım"a çift tıklamanın ikincisi buraya düşer: yürüyüşten çıkarmaz.
            YuruyusDugmesi(baslik: "Köye dön", simge: "house.fill", simgeRengi: GeceRenkleri.krem, tur: .murekkep) {
                if !ciftTiklamaninDevami() { don() }
            }
            .help("Köye dön (↩)")
        }
        .padding(.vertical, 40)
        .padding(.horizontal, 30)
        .frame(maxWidth: .infinity)
        .modifier(YuruyusCami())
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Düğmeler

/// 52 pt kapsül: mürekkep (krem yazı) ya da açık (beyaz %90, mürekkep yazı). Fareyle üstünde hafif
/// açılır, basılınca küçülür ("Hareketi azalt"ta yalnız ton).
private struct YuruyusDugmesi: View {
    enum Tur { case murekkep, acik }

    let baslik: String
    var simge: String? = nil
    var simgeRengi: Color = .clear
    let tur: Tur
    var yaziBoyutu: CGFloat = 15
    var yatayPay: CGFloat = 26
    let eylem: () -> Void

    var body: some View {
        Button(action: eylem) {
            HStack(spacing: 8) {
                if let simge {
                    Image(systemName: simge)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(simgeRengi)
                        .accessibilityHidden(true)
                }
                Text(baslik)
                    .font(.system(size: yaziBoyutu, weight: tur == .murekkep ? .semibold : .medium))
                    .foregroundStyle(tur == .murekkep ? GeceRenkleri.krem : GeceRenkleri.murekkep)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, yatayPay)
            .frame(height: YuruyusOlcu.dugme)
        }
        .buttonStyle(KapsulBicimi(tur: tur))
    }
}

private struct KapsulBicimi: ButtonStyle {
    let tur: YuruyusDugmesi.Tur

    func makeBody(configuration: Configuration) -> some View {
        KapsulGovdesi(configuration: configuration, tur: tur)
    }

    private struct KapsulGovdesi: View {
        let configuration: ButtonStyleConfiguration
        let tur: YuruyusDugmesi.Tur
        @State private var ustunde = false
        @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

        var body: some View {
            let basili = configuration.isPressed
            configuration.label
                .background(tur == .murekkep ? GeceRenkleri.murekkep : Color.white.opacity(0.9), in: Capsule())
                .overlay {
                    Capsule()
                        .fill((tur == .murekkep ? Color.white : GeceRenkleri.murekkep)
                            .opacity(basili ? 0.1 : (ustunde ? 0.06 : 0)))
                        .allowsHitTesting(false)
                }
                .contentShape(Capsule())
                .scaleEffect(basili && !hareketiAzalt ? 0.97 : 1)
                .onHover { ustunde = $0 }
                .animation(Tema.Hareket.dokunus, value: ustunde)
                .animation(Tema.Hareket.dokunus, value: basili)
        }
    }
}

/// Altta her an: 14 pt amber bağlantı (üstüne gelince `#FFE7AE`); Esc aynı işi yapar.
private struct KoyeDonBaglantisi: View {
    let eylem: () -> Void

    var body: some View {
        Button(action: eylem) {
            Text("Köye dön · kalanlar yarına kalır, sorun değil")
                .font(.system(size: 14))
                .underline()
        }
        .buttonStyle(BaglantiBicimi())
        .keyboardShortcut(.cancelAction)
        .help("Köye dön (Esc)")
    }
}

private struct BaglantiBicimi: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        BaglantiGovdesi(configuration: configuration)
    }

    private struct BaglantiGovdesi: View {
        let configuration: ButtonStyleConfiguration
        @State private var ustunde = false

        var body: some View {
            configuration.label
                .foregroundStyle(ustunde || configuration.isPressed ? GeceRenkleri.lambaIsigi : GeceRenkleri.yanik)
                .opacity(configuration.isPressed ? 0.8 : 1)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
                .onHover { ustunde = $0 }
                .animation(Tema.Hareket.dokunus, value: ustunde)
                .animation(Tema.Hareket.dokunus, value: configuration.isPressed)
        }
    }
}
#endif
