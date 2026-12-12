import Foundation

/// Bir sayfanın ya da metnin anlayışı: bilinen sözcük sayısı ve sayılan sözcük sayısı.
public struct Anlayis: Equatable, Sendable {
    public var bilinen: Int
    public var toplam: Int

    public init(bilinen: Int, toplam: Int) {
        self.bilinen = bilinen; self.toplam = toplam
    }

    /// `toplam == 0` → nil; hepsi bilinen → 100; aksi hâlde yuvarlanır ama en çok 99.
    public var yuzde: Int? {
        if toplam == 0 { return nil }
        if bilinen == toplam { return 100 }
        return min(99, Int((100.0 * Double(bilinen) / Double(toplam)).rounded()))
    }

    public static func + (a: Anlayis, b: Anlayis) -> Anlayis {
        Anlayis(bilinen: a.bilinen + b.bilinen, toplam: a.toplam + b.toplam)
    }
}

/// Bir sayfanın yüzdeye giren sözcükleri, çözümden bir kez çıkarılır: işlev sözcüğü sayısı ve içerik
/// anahtarlarının geçiş sayısı. Özel ad, sayı ve ayrık parçacık hiç girmez (K13). Yüzde, durumlar her
/// değiştiğinde çözüm dosyası yeniden okunmadan bundan hesaplanır (`AnlayisOnbellegi`).
public struct SayfaSayimi: Equatable, Sendable {
    public var islev: Int
    public var icerik: [KelimeAnahtari: Int]

    public init(islev: Int = 0, icerik: [KelimeAnahtari: Int] = [:]) {
        self.islev = islev; self.icerik = icerik
    }

    public init(_ cozum: SayfaCozumu) {
        self.init()
        let parcaciklar = Set(cozum.sozcukler.compactMap(\.bagli))
        for s in cozum.sozcukler {
            if s.tur == .ozelAd || s.tur == .sayi || parcaciklar.contains(s.i) { continue }
            if s.tur == .islev { islev += 1; continue }
            icerik[KelimeAnahtari(lemma: s.lemma, anlamNo: s.anlamNo), default: 0] += 1
        }
    }

    public static func + (a: SayfaSayimi, b: SayfaSayimi) -> SayfaSayimi {
        SayfaSayimi(islev: a.islev + b.islev, icerik: a.icerik.merging(b.icerik, uniquingKeysWith: +))
    }
}

/// Sayımdan anlayış: işlev sözcükleri bilinen; içerik anahtarı durumu tanıdık, oturdu ya da bilinense
/// geçtiği kadar bilinen. Liste yoksa (`siklik == nil`) yalnız kayıtlar ve işlev sözcükleri bilinen olur.
public func anlayis(_ sayim: SayfaSayimi, anlik: OgrenmeAnligi, siklik: SiklikListesi?) -> Anlayis {
    var sonuc = Anlayis(bilinen: sayim.islev, toplam: sayim.islev)
    for (anahtar, sayi) in sayim.icerik {
        sonuc.toplam += sayi
        switch anlik.durum(anahtar, siklik: siklik) {
        case .tanidik?, .oturdu?, .bilinen?: sonuc.bilinen += sayi
        default: break
        }
    }
    return sonuc
}

/// Sayfa çözümünden anlayış. Özel ad, sayı ve ayrık parçacık sayılmaz; işlev sözcükleri bilinen sayılır (K13).
/// Liste yoksa (`siklik == nil`) yalnız kayıtlar ve işlev sözcükleri bilinen olur.
public func anlayis(_ cozum: SayfaCozumu, anlik: OgrenmeAnligi, siklik: SiklikListesi?) -> Anlayis {
    anlayis(SayfaSayimi(cozum), anlik: anlik, siklik: siklik)
}

public struct MetinAnlayisi: Equatable, Sendable {
    public var anlayis: Anlayis
    public var cozulenSayfa: Int
    public var toplamSayfa: Int

    public init(anlayis: Anlayis, cozulenSayfa: Int, toplamSayfa: Int) {
        self.anlayis = anlayis; self.cozulenSayfa = cozulenSayfa; self.toplamSayfa = toplamSayfa
    }
}

/// Metnin anlayışı, yalnız önbellekteki sayfa çözümleriyle (ağa gitmez).
public func metinAnlayisi(_ metin: Metin, depo: Depo, anlik: OgrenmeAnligi,
                          siklik: SiklikListesi?) async -> MetinAnlayisi {
    var toplam = Anlayis(bilinen: 0, toplam: 0)
    var cozulen = 0
    for sayfa in metin.sayfalar.indices {
        guard let veri = await depo.cozum(metin: metin.id, sayfa: sayfa),
              let c = try? JSONDecoder().decode(SayfaCozumu.self, from: veri) else { continue }
        cozulen += 1
        toplam = toplam + anlayis(c, anlik: anlik, siklik: siklik)
    }
    return MetinAnlayisi(anlayis: toplam, cozulenSayfa: cozulen, toplamSayfa: metin.sayfalar.count)
}

/// Metnin kolay anlayışı (K5), yalnız önbellekteki dosyalarla: her sayfa için geçerli kolay sayfanın
/// çözümü, yoksa asıl çözüm. Hiç geçerli kolay sayfası olmayan metinde `nil`. Başvuru işlevidir;
/// uygulama `AnlayisOnbellegi.kolayHesapla`'yı kullanır.
public func kolayMetinAnlayisi(_ metin: Metin, depo: Depo, anlik: OgrenmeAnligi,
                               siklik: SiklikListesi?) async -> MetinAnlayisi? {
    var toplam = Anlayis(bilinen: 0, toplam: 0)
    var cozulen = 0
    var kolayVar = false
    for sayfa in metin.sayfalar.indices {
        let cozum: SayfaCozumu
        if let k = await gecerliKolaySayfa(depo, metin: metin, sayfa: sayfa) {
            cozum = k.cozum
            kolayVar = true
        } else if let veri = await depo.cozum(metin: metin.id, sayfa: sayfa),
                  let c = try? JSONDecoder().decode(SayfaCozumu.self, from: veri) {
            cozum = c
        } else {
            continue
        }
        cozulen += 1
        toplam = toplam + anlayis(cozum, anlik: anlik, siklik: siklik)
    }
    guard kolayVar else { return nil }
    return MetinAnlayisi(anlayis: toplam, cozulenSayfa: cozulen, toplamSayfa: metin.sayfalar.count)
}

/// Metin başına sayfa sayımlarının bellekteki önbelleği (I3). Bir metnin önbellekteki çözüm dosyaları
/// yalnız ilk istendiğinde bir kez okunur; sonradan çözülen ya da açılan sayfalar `KelimeServisi`'nden
/// (`sayfaEkle`) gelir. Böylece her sinyalden sonraki yeniden hesap diske hiç gitmez: yalnız metnin
/// ayrı içerik anahtarları üzerinde döner. Sonuç `metinAnlayisi` ile birebir aynıdır.
///
/// Kolay yüzde (R3-5) de buradadır: metnin geçerli kolay sayfaları yalnız ilk istendiğinde bir kez
/// okunur; sonrakiler `KolayServisi`'nden (`kolaySayfaEkle`) gelir. Sonuç `kolayMetinAnlayisi` ile aynıdır.
public actor AnlayisOnbellegi {
    private struct MetinKaydi {
        var sayfalar: [Int: SayfaSayimi] = [:]
        var toplam = SayfaSayimi()
        /// Kolay sayfaların sayımları.
        var kolaylar: [Int: SayfaSayimi] = [:]
        /// Her sayfada kolay sayım, yoksa asıl sayımın toplamı; sayfa eklenince yeniden kurulur.
        var kolayToplam: SayfaSayimi?
    }

    private let depo: Depo
    private var metinler: [UUID: MetinKaydi] = [:]
    /// Dosyaları bir kez okunmuş metinler.
    private var okunanlar: Set<UUID> = []
    /// Okunmakta olan metinler: eşzamanlı ikinci hesap aynı okumayı bekler (yarım sonuç vermez).
    private var okumalar: [UUID: Task<Void, Never>] = [:]
    /// Kolay sayfa dosyaları bir kez okunmuş metinler ve süren okumalar.
    private var kolayOkunanlar: Set<UUID> = []
    private var kolayOkumalar: [UUID: Task<Void, Never>] = [:]
    /// Bu önbelleğin `depo.cozum` ve `depo.kolay` çağrı sayısı (testler: her sinyalde yeniden okuma yok).
    public private(set) var dosyaOkumasi = 0

    public init(depo: Depo) {
        self.depo = depo
    }

    /// Metinlerin yüzdeleri. Önbellekte olmayan metnin çözüm dosyaları bir kez okunur.
    public func hesapla(_ metinler: [Metin], anlik: OgrenmeAnligi,
                        siklik: SiklikListesi?) async -> [UUID: MetinAnlayisi] {
        await asilYukle(metinler)
        var sonuc: [UUID: MetinAnlayisi] = [:]
        for m in metinler {
            let kayit = self.metinler[m.id] ?? MetinKaydi()
            sonuc[m.id] = MetinAnlayisi(anlayis: anlayis(kayit.toplam, anlik: anlik, siklik: siklik),
                                        cozulenSayfa: kayit.sayfalar.count, toplamSayfa: m.sayfalar.count)
        }
        return sonuc
    }

    /// Metinlerin kolay yüzdeleri: asıl sayımlarda kolay sayfaların yerine kolay sayımları konur.
    /// Geçerli kolay sayfası olmayan metin sonuca girmez.
    public func kolayHesapla(_ metinler: [Metin], anlik: OgrenmeAnligi,
                             siklik: SiklikListesi?) async -> [UUID: MetinAnlayisi] {
        await asilYukle(metinler)
        for m in metinler where !kolayOkunanlar.contains(m.id) {
            if let suren = kolayOkumalar[m.id] {
                await suren.value
                continue
            }
            let is_ = Task { await self.kolayDosyalariOku(m) }
            kolayOkumalar[m.id] = is_
            await is_.value
            kolayOkumalar[m.id] = nil
            kolayOkunanlar.insert(m.id)
        }
        var sonuc: [UUID: MetinAnlayisi] = [:]
        for m in metinler {
            guard var kayit = self.metinler[m.id], !kayit.kolaylar.isEmpty else { continue }
            let sayfalar = m.sayfalar.indices
            let toplam: SayfaSayimi
            if let t = kayit.kolayToplam {
                toplam = t
            } else {
                toplam = sayfalar.reduce(SayfaSayimi()) { t, i in
                    guard let s = kayit.kolaylar[i] ?? kayit.sayfalar[i] else { return t }
                    return t + s
                }
                kayit.kolayToplam = toplam
                self.metinler[m.id] = kayit
            }
            let cozulen = sayfalar.filter { kayit.kolaylar[$0] != nil || kayit.sayfalar[$0] != nil }.count
            sonuc[m.id] = MetinAnlayisi(anlayis: anlayis(toplam, anlik: anlik, siklik: siklik),
                                        cozulenSayfa: cozulen, toplamSayfa: m.sayfalar.count)
        }
        return sonuc
    }

    /// Önbellekte olmayan metinlerin asıl çözüm dosyalarını bir kez okur.
    private func asilYukle(_ metinler: [Metin]) async {
        for m in metinler where !okunanlar.contains(m.id) {
            if let suren = okumalar[m.id] {
                await suren.value
                continue
            }
            let is_ = Task { await self.dosyalariOku(m) }
            okumalar[m.id] = is_
            await is_.value
            okumalar[m.id] = nil
            okunanlar.insert(m.id)
        }
    }

    private func kolayDosyalariOku(_ m: Metin) async {
        for sayfa in m.sayfalar.indices where metinler[m.id]?.kolaylar[sayfa] == nil {
            dosyaOkumasi += 1
            guard let k = await gecerliKolaySayfa(depo, metin: m, sayfa: sayfa) else { continue }
            // Okuma sürerken servisten gelen daha yeni sayım ezilmez.
            if metinler[m.id]?.kolaylar[sayfa] == nil { kolaySayfaEkle(k.cozum, metin: m.id, sayfa: sayfa) }
        }
    }

    private func dosyalariOku(_ m: Metin) async {
        for sayfa in m.sayfalar.indices where metinler[m.id]?.sayfalar[sayfa] == nil {
            dosyaOkumasi += 1
            guard let veri = await depo.cozum(metin: m.id, sayfa: sayfa),
                  let c = try? JSONDecoder().decode(SayfaCozumu.self, from: veri) else { continue }
            sayfaEkle(c, metin: m.id, sayfa: sayfa)
        }
    }

    /// Çözülen (ya da önbellekten açılan) sayfa. Aynı sayfa ikinci kez eklenmez (çözüm dosyası değişmez).
    public func sayfaEkle(_ cozum: SayfaCozumu, metin: UUID, sayfa: Int) {
        guard metinler[metin]?.sayfalar[sayfa] == nil else { return }
        let sayim = SayfaSayimi(cozum)
        metinler[metin, default: MetinKaydi()].sayfalar[sayfa] = sayim
        metinler[metin, default: MetinKaydi()].toplam = metinler[metin, default: MetinKaydi()].toplam + sayim
        metinler[metin]?.kolayToplam = nil
    }

    /// Kolaylaştırılan (ya da önbellekten açılan) sayfanın kolay sayımı; var olanın üstüne yazar.
    public func kolaySayfaEkle(_ cozum: SayfaCozumu, metin: UUID, sayfa: Int) {
        metinler[metin, default: MetinKaydi()].kolaylar[sayfa] = SayfaSayimi(cozum)
        metinler[metin]?.kolayToplam = nil
    }

    /// Silinen metin unutulur (asıl ve kolay sayımlarıyla).
    public func unut(_ metin: UUID) {
        metinler[metin] = nil
        okunanlar.remove(metin)
        kolayOkunanlar.remove(metin)
    }
}
