import Foundation

// MARK: Akşam lambaları (K6)

extension OgrenmeDefteri {
    /// Bir akşamın en çok lamba sayısı: birikmiş sayı yoktur.
    public static let aksamSiniri = 12

    /// Bu akşamın sönük lambaları, seçim sırasıyla. `aksam.json`'daki gün bugün değilse seçim
    /// yeniden kurulur ve yazılır: köyde evi olan (`koydekiler`), sırası gelmiş, bugün notlanmamış
    /// kelimelerden hatırlama olasılığı en düşük `aksamSiniri` tanesi (eşitlikte `description`).
    /// Seçim gün boyu değişmez.
    public func aksamLambalari(koydekiler: Set<KelimeAnahtari>) async throws -> [KelimeAnahtari] {
        let simdi = saat()
        let takvim = takvim
        let bugun = Zamanlayici.gun(simdi, takvim: takvim)
        return try await degistir { veri in
            if veri.aksam?.gun != bugun {
                var adaylar: [(anahtar: KelimeAnahtari, olasilik: Double)] = []
                for kayit in veri.kayitlar.values where koydekiler.contains(kayit.anahtar) {
                    guard let fsrs = kayit.fsrs,
                          Zamanlayici.siradaMi(fsrs, simdi: simdi, takvim: takvim),
                          !kayit.bugunNotlandi(simdi: simdi, takvim: takvim) else { continue }
                    adaylar.append((kayit.anahtar, Zamanlayici.hatirlama(fsrs, simdi: simdi, takvim: takvim)))
                }
                adaylar.sort {
                    $0.olasilik != $1.olasilik ? $0.olasilik < $1.olasilik
                        : $0.anahtar.description < $1.anahtar.description
                }
                veri.aksam = AksamOzeti(gun: bugun,
                                        secilenler: adaylar.prefix(Self.aksamSiniri).map(\.anahtar),
                                        yakilanlar: [])
            }
            let yanan = Set(veri.aksam?.yakilanlar ?? [])
            return (veri.aksam?.secilenler ?? []).filter { !yanan.contains($0) }
        }
    }

    /// Yürüyüşte verilen bir cevap. Bugün notlanmadıysa `iyi` ya da `unuttu` (`yuruyus`);
    /// notlandıysa not yok. `hatirladi` ise ve kelime bugünün seçimindeyse lamba yanar: kelime
    /// bugün zaten notlanmış olsa da (R2-4). Önce `ogrenme.json`, sonra `aksam.json` yazılır.
    public func yuruyusCevabi(_ c: YuruyusCevabi) async throws {
        let simdi = saat()
        let takvim = takvim
        let bugun = Zamanlayici.gun(simdi, takvim: takvim)
        try await degistir { veri in
            if var kayit = veri.kayitlar[c.anahtar], let fsrs = kayit.fsrs,
               !kayit.bugunNotlandi(simdi: simdi, takvim: takvim) {
                let not: Not = c.hatirladi ? .iyi : .unuttu
                kayit.fsrs = Zamanlayici.sonraki(fsrs, not: not, simdi: simdi, takvim: takvim)
                kayit.ardisikBasari = c.hatirladi ? kayit.ardisikBasari + 1 : 0
                kayit.tekrarEkle(Tekrar(tarih: simdi, not: not, kaynak: .yuruyus))
                veri.kayitlar[c.anahtar] = kayit
            }
            if c.hatirladi { Self.yak(&veri.aksam, c.anahtar, bugun: bugun) }
        }
    }
}

// MARK: Yürüyüş kartları ve durum makinesi

public enum YuruyusYonu: String, Sendable { case resimden, kelimeden }

extension YuruyusYonu {
    /// K6: `kararliOzet("anahtar|gün") % 3 == 0` ise kelimeden resme, değilse resimden kelimeye.
    public static func yon(_ a: KelimeAnahtari, gun: String) -> YuruyusYonu {
        kararliOzet("\(a)|\(gun)") % 3 == 0 ? .kelimeden : .resimden
    }
}

public struct YuruyusKarti: Equatable, Sendable, Identifiable {
    public let id: KelimeAnahtari
    public let lemma: String
    public let artikel: Artikel?
    public let anlam: String
    public let resim: String
    public let yer: KoyYeri
    public let yon: YuruyusYonu

    public init(id: KelimeAnahtari, lemma: String, artikel: Artikel?, anlam: String, resim: String,
                yer: KoyYeri, yon: YuruyusYonu) {
        self.id = id; self.lemma = lemma; self.artikel = artikel; self.anlam = anlam
        self.resim = resim; self.yer = yer; self.yon = yon
    }
}

/// Kartı, çizimi ya da (belli) türü olmayan kelime atlanır.
public func yuruyusKartlari(_ anahtarlar: [KelimeAnahtari], kelimeler: [KelimeAnahtari: KelimeKaydi],
                            gun: String) -> [YuruyusKarti] {
    anahtarlar.compactMap { a in
        guard let k = kelimeler[a], k.turBiliniyor, let kart = k.kart, let cizim = k.guncelCizim,
              let yer = koyYeri(tur: k.tur, artikel: kart.artikel) else { return nil }
        return YuruyusKarti(id: a, lemma: k.id.lemma, artikel: kart.artikel, anlam: kart.anlam,
                            resim: cizim.dosya, yer: yer, yon: YuruyusYonu.yon(a, gun: gun))
    }
}

/// Uygulamanın deftere ilettiği olay. `ilkCevap`: kartın bu yürüyüşteki ilk cevabı.
public struct YuruyusCevabi: Equatable, Sendable {
    public let anahtar: KelimeAnahtari
    public let hatirladi: Bool
    public let ilkCevap: Bool

    public init(anahtar: KelimeAnahtari, hatirladi: Bool, ilkCevap: Bool) {
        self.anahtar = anahtar; self.hatirladi = hatirladi; self.ilkCevap = ilkCevap
    }
}

public struct AksamYuruyusu: Sendable, Equatable {
    private struct Giris: Sendable, Equatable {
        let sira: Int
        var yeniden = 0
    }

    /// Bir kartın en çok kaç kez yeniden gireceği.
    private static let enCokYeniden = 2
    /// "Az sonra tekrar" kartı bu sıraya (0 tabanlı) geri koyar: 3. kart.
    private static let geriDonusSirasi = 2

    private let kartlar: [YuruyusKarti]
    private var kuyruk: [Giris]
    public private(set) var gosterildi = false
    public private(set) var lambalar: [Bool]

    public init(kartlar: [YuruyusKarti]) {
        self.kartlar = kartlar
        kuyruk = kartlar.indices.map { Giris(sira: $0) }
        lambalar = Array(repeating: false, count: kartlar.count)
    }

    public var simdiki: YuruyusKarti? { kuyruk.first.map { kartlar[$0.sira] } }
    public var bitti: Bool { kuyruk.isEmpty }

    public mutating func goster() {
        if simdiki != nil { gosterildi = true }
    }

    /// Lambayı yakar; her zaman olay döner (R2-4). Kart kalmadıysa etkisiz bir olay döner
    /// (`hatirladi == false`, `ilkCevap == false`, boş anahtar): defter onu görmezden gelir.
    @discardableResult
    public mutating func hatirladim() -> YuruyusCevabi {
        guard let giris = kuyruk.first else {
            return YuruyusCevabi(anahtar: KelimeAnahtari(lemma: "", anlamNo: 0), hatirladi: false, ilkCevap: false)
        }
        kuyruk.removeFirst()
        lambalar[giris.sira] = true
        gosterildi = false
        return YuruyusCevabi(anahtar: kartlar[giris.sira].id, hatirladi: true, ilkCevap: giris.yeniden == 0)
    }

    /// Yalnız ilk cevapsa olay döner. Kart 3 kart sonraya (yoksa sona) girer; en çok 2 kez, sonra
    /// bu yürüyüşten çıkar.
    @discardableResult
    public mutating func azSonra() -> YuruyusCevabi? {
        guard var giris = kuyruk.first else { return nil }
        kuyruk.removeFirst()
        gosterildi = false
        let ilk = giris.yeniden == 0
        if giris.yeniden < Self.enCokYeniden {
            giris.yeniden += 1
            kuyruk.insert(giris, at: min(Self.geriDonusSirasi, kuyruk.count))
        }
        return ilk ? YuruyusCevabi(anahtar: kartlar[giris.sira].id, hatirladi: false, ilkCevap: true) : nil
    }

    /// Şimdiki kart gösterildi mi: cevap ancak o zaman kabul edilir.
    public var cevaplanabilir: Bool { gosterildi && simdiki != nil }

    /// Arayüzün tek cevap kapısı. Kart gösterilmeden gelen cevap (ör. "Göster"e çift tıklamanın
    /// ikincisi yerine gelen düğmeye düşer) ya da kart kalmadıysa yok sayılır: durum değişmez, nil.
    /// Aksi hâlde `hatirladim()` ya da `azSonra()`; dönen olay deftere iletilir. Bu kapıdan etkisiz
    /// (boş anahtarlı) olay hiç çıkmaz.
    public mutating func cevapla(hatirladi: Bool) -> YuruyusCevabi? {
        guard cevaplanabilir else { return nil }
        return hatirladi ? hatirladim() : azSonra()
    }

    /// Düğmeyle gelen cevap kabul edilir mi. "Göster"den (gösterim anı `gosterim`, sistem çalışma süresi
    /// saniyesi) sonraki çift tıklama süresi içinde gelen düğme cevabı yok sayılır: fare çift
    /// tıklamasının ikincisi, "Göster"in yerine gelen cevap düğmesine düşmüş olabilir (`cevapla` kapısının
    /// yanında ikinci emniyet). Gösterim anı yoksa ya da saat geri görünüyorsa cevap kaybolmaz.
    /// Gösterimden sonra cevabın bekletildiği en uzun süre (Plan 2 NB2): yavaş çift tıklama ayarı (erişilebilirlik)
    /// bilerek verilen cevabı yutmasın.
    public static let cevapBeklemesiSiniri: TimeInterval = 0.5

    public static func dugmeCevabiKabul(_ gosterim: TimeInterval?, _ simdi: TimeInterval,
                                        _ ciftTiklamaSuresi: TimeInterval) -> Bool {
        guard let gosterim else { return true }
        let gecen = simdi - gosterim
        return gecen < 0 || gecen >= min(ciftTiklamaSuresi, cevapBeklemesiSiniri)
    }

    public var kalanMetni: String {
        let kalan = lambalar.filter { !$0 }.count
        if kalan == 0 { return "Hepsi yandı. Köyün aydınlık." }
        return bitti ? "Kalanlar yarına kalır, sorun değil." : "\(kalan) lamba kaldı"
    }
}

// MARK: Yürüyüş metinleri (R2-16)

public func yuruyusSuresiMetni(_ lambaSayisi: Int) -> String {
    "Yaklaşık \(max(1, Int((Double(lambaSayisi) * 15 / 60).rounded(.up)))) dakika"
}

public struct YuruyusSorusu: Equatable, Sendable {
    public let yerSatiri: String
    public let yerSimgesi: String
    public let yerVurgusu: Artikel?
    public let soru: String
    public let ipucu: String
}

public func yuruyusSorusu(yer: KoyYeri, artikel: Artikel?, yon: YuruyusYonu) -> YuruyusSorusu {
    let satir: String, simge: String, vurgu: Artikel?
    let resimdenSoru: String, kelimedenSoru: String
    switch yer {
    case .deYakasi, .hetYakasi:
        let a: Artikel = yer == .hetYakasi ? .het : .de
        satir = "\(a.rawValue) yakasında bir ev"; simge = "house.fill"; vurgu = a
        resimdenSoru = "Bu evde kim oturuyor?"; kelimedenSoru = "Evini gözünün önüne getir."
    case .kanal:
        satir = "kanalda bir tekne"; simge = "sailboat.fill"; vurgu = nil
        resimdenSoru = "Bu teknede kim var?"; kelimedenSoru = "Teknesini gözünün önüne getir."
    case .pazar:
        satir = "pazarda bir tezgâh"; simge = "storefront.fill"; vurgu = nil
        resimdenSoru = "Bu tezgâhın sahibi kim?"; kelimedenSoru = "Tezgâhını gözünün önüne getir."
    }
    switch yon {
    case .resimden:
        return YuruyusSorusu(yerSatiri: satir, yerSimgesi: simge, yerVurgusu: vurgu,
                             soru: resimdenSoru, ipucu: "Kelimeyi içinden söyle, sonra bak.")
    case .kelimeden:
        return YuruyusSorusu(yerSatiri: satir, yerSimgesi: simge, yerVurgusu: vurgu,
                             soru: kelimedenSoru, ipucu: "Resmi düşün, sonra bak.")
    }
}

public func lambaErisimMetni(yanan: Int, toplam: Int) -> String {
    "Yanan lamba: \(yanan) / \(toplam)"
}
