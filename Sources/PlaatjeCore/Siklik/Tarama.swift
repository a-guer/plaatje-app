import Foundation

public struct SiklikBandi: Equatable, Sendable {
    public let alt: Int
    public let ust: Int
    public var buyukluk: Int { ust - alt + 1 }
}

public struct TaramaKelimesi: Codable, Equatable, Sendable, Identifiable {
    public var id: String { kelime }
    public let kelime: String
    public let sira: Int
    public let bant: Int
}

/// İlk açılış taraması ve kelime tahmini (K8).
public enum Tarama {
    public static let bantlar: [SiklikBandi] = [
        (1, 500), (501, 1000), (1001, 2000), (2001, 3000), (3001, 4000),
        (4001, 6000), (6001, 8000), (8001, 11000), (11001, 15000), (15001, 20000),
    ].map { SiklikBandi(alt: $0.0, ust: $0.1) }

    public static let bantBasina = 4
    static let esikOrani = 0.75

    /// Her banttan en az 4 harfli, kesme ve tire içermeyen 4 kelime; sıraya göre artan. Liste bir
    /// bandı dolduramıyorsa o bant atlanır.
    public static func kelimeler<R: RandomNumberGenerator>(liste: SiklikListesi,
                                                           uretec: inout R) -> [TaramaKelimesi] {
        var sonuc: [TaramaKelimesi] = []
        for (i, bant) in bantlar.enumerated() where bant.alt <= liste.sayi {
            var adaylar: [TaramaKelimesi] = []
            for sira in bant.alt...min(bant.ust, liste.sayi) {
                guard let k = liste.kelime(sira: sira), uygun(k) else { continue }
                adaylar.append(TaramaKelimesi(kelime: k, sira: sira, bant: i))
            }
            guard adaylar.count >= bantBasina else { continue }
            sonuc += adaylar.shuffled(using: &uretec).prefix(bantBasina).sorted { $0.sira < $1.sira }
        }
        return sonuc
    }

    /// Liste en az bir bandı doldurabiliyor mu. Boş ya da bozuk liste (ör. ikili dosya) tarama kuramaz:
    /// "yok" sayılır, İlk açılış gösterilmez.
    public static func listeYeterli(_ liste: SiklikListesi) -> Bool {
        var u = SabitUretec(tohum: 0)
        return !kelimeler(liste: liste, uretec: &u).isEmpty
    }

    private static func uygun(_ k: String) -> Bool {
        k.count >= 4 && !k.contains("'") && !k.contains("’") && !k.contains("-")
    }

    /// Tahmin = Σ (banttaki bilinen oranı × bant büyüklüğü). Eşik: en sık banttan başlayarak bilinen
    /// oranı ≥ 0,75 olan kesintisiz bantların üst sınırı, en çok tahmin kadar.
    public static func sonuc(kelimeler: [TaramaKelimesi], bilinenler: Set<String>, tarih: Date) -> TaramaSonucu {
        var tahmin = 0
        var kesintisiz = true
        var ustSinir = 0
        for (i, bant) in bantlar.enumerated() {
            let band = kelimeler.filter { $0.bant == i }
            guard !band.isEmpty else { kesintisiz = false; continue }
            let bilinen = band.filter { bilinenler.contains($0.kelime) }.count
            tahmin += (bant.buyukluk * bilinen + band.count / 2) / band.count
            if kesintisiz, Double(bilinen) / Double(band.count) >= esikOrani {
                ustSinir = bant.ust
            } else {
                kesintisiz = false
            }
        }
        let isaretli = kelimeler.map(\.kelime).filter(bilinenler.contains).sorted()
        return TaramaSonucu(tarih: tarih, tahmin: tahmin, esik: min(tahmin, ustSinir),
                            bilinenler: isaretli, atlandi: false)
    }

    public static func atlandi(tarih: Date) -> TaramaSonucu {
        TaramaSonucu(tarih: tarih, tahmin: 0, esik: 0, bilinenler: [], atlandi: true)
    }

    /// Ekran görüntüsü (`ilk-*`) için kararlı işaretleme, gerçek bir kullanıcı gibi: sık kelimeler
    /// çoğunlukla, seyrekler arada bir işaretli. Puan = sıklık sırasındaki yer + `kararliOzet % 12`;
    /// en düşük puanlı `sayi` kelime (girdi sırasından bağımsız).
    public static func ornekIsaretliler(_ kelimeler: [TaramaKelimesi], sayi: Int) -> Set<String> {
        let puanli = kelimeler.sorted { ($0.sira, $0.kelime) < ($1.sira, $1.kelime) }.enumerated()
            .map { (puan: $0.offset + Int(kararliOzet($0.element.kelime) % 12), oge: $0.element) }
            .sorted { ($0.puan, $0.oge.sira) < ($1.puan, $1.oge.sira) }
        return Set(puanli.prefix(max(sayi, 0)).map(\.oge.kelime))
    }
}

/// Tarama durumu (R2-18); uygulama `Ayarlar`'da saklar.
public enum TaramaDurumu: String, Codable, Sendable { case bekliyor, tamamlandi, atlandi }

/// `tarama.json` yoksa durum ne olursa olsun `bekliyor` (R2-19 onarımı); kayıtlı değer yoksa
/// sonuçtan türetilir.
public func baslangicTaramaDurumu(kayitli: TaramaDurumu?, tarama: TaramaSonucu?) -> TaramaDurumu {
    guard let tarama else { return .bekliyor }
    return kayitli ?? (tarama.atlandi ? .atlandi : .tamamlandi)
}

/// Ayarlar'daki "Taramayı yeniden yap": tarama zaten bekliyorsa (İlk açılış ekranda), liste yoksa ya da
/// defter kapalıysa kapalı (kaydedilemeyecek bir tarama önerilmez).
public func taramaYenilenebilir(durum: TaramaDurumu, listeVar: Bool, defterAcik: Bool) -> Bool {
    durum != .bekliyor && listeVar && defterAcik
}

/// "Taramayı atla"nın sonucu (R2-33).
public enum TaramaAtlamasi: Equatable, Sendable {
    /// İlk tarama: atlandı sonucu kaydedilir (`taramaKaydet`), durum `atlandi`.
    case kaydet(TaramaSonucu)
    /// Yeniden tarama: `tarama.json`'a dokunulmaz, önceki durum geri gelir (yalnız ayar yazılır).
    case geriDon(TaramaDurumu)
}

/// Önceki sonuç yoksa atlandı kaydedilir; varsa korunur (eşik silinmez, sık kelimelerin resimleri geri
/// gelmez) ve önceki `tamamlandi`/`atlandi` durumuna dönülür.
public func taramaAtlamasi(onceki: TaramaSonucu?, tarih: Date) -> TaramaAtlamasi {
    guard let onceki else { return .kaydet(Tarama.atlandi(tarih: tarih)) }
    return .geriDon(onceki.atlandi ? .atlandi : .tamamlandi)
}

/// İlk açılış yalnız tarama bekliyorsa, liste varsa ve defter açıksa gösterilir (kapalı defter taramayı
/// kaydedemez).
public func taramaGosterilir(durum: TaramaDurumu, listeVar: Bool, defterAcik: Bool) -> Bool {
    durum == .bekliyor && listeVar && defterAcik
}

/// Açılıştaki tarama durumu ve ayara yazılıp yazılmayacağı.
public struct TaramaAcilisi: Equatable, Sendable {
    public let durum: TaramaDurumu
    public let ayaraYazilir: Bool

    public init(durum: TaramaDurumu, ayaraYazilir: Bool) {
        self.durum = durum; self.ayaraYazilir = ayaraYazilir
    }
}

/// Defter açıldıysa `baslangicTaramaDurumu` ve ayara yazılır. Açılamadıysa `tarama.json` bilinmez:
/// kayıtlı değer korunur (yoksa `atlandi`; kaydedilemeyecek bir tarama önerilmez) ve hiçbir şey
/// yazılmaz: kullanıcının `tamamlandi`/`atlandi`'sı başarısız bir yüklemeyle ezilmez.
public func taramaAcilisi(defterAcik: Bool, kayitli: TaramaDurumu?, tarama: TaramaSonucu?) -> TaramaAcilisi {
    guard defterAcik else { return TaramaAcilisi(durum: kayitli ?? .atlandi, ayaraYazilir: false) }
    return TaramaAcilisi(durum: baslangicTaramaDurumu(kayitli: kayitli, tarama: tarama), ayaraYazilir: true)
}

extension OgrenmeDefteri {
    /// İşaretlenen ve sırası `esik`in üstündeki kelimelere, kaydı yoksa `bilinen = .tarama` kaydı açar.
    /// Var olan kayıtlara dokunmaz. `degistir` önce `ogrenme.json`'u, sonra `tarama.json`'u yazar (R2-19).
    public func taramaKaydet(_ s: TaramaSonucu, siklik: SiklikListesi) async throws {
        let esik = s.esik
        let yeniler = s.bilinenler.compactMap { kelime -> KelimeAnahtari? in
            guard let sira = siklik.sira(kelime), sira > esik else { return nil }
            return KelimeAnahtari(lemma: kelime, anlamNo: 1)
        }
        try await degistir { veri in
            let varOlanlar = Set(veri.kayitlar.keys.map(\.lemma))
            for a in yeniler where !varOlanlar.contains(a.lemma) {
                veri.kayitlar[a] = OgrenmeKaydi(anahtar: a, bilinen: .tarama)
            }
            veri.tarama = s
        }
    }
}

// MARK: Metinler (R2-16)

public struct TaramaSonucMetni: Equatable, Sendable {
    public let ustSatir: String
    public let onEk: String
    public let sayi: String?
    /// `sayi`'nın sayısal değeri (`binlik(deger) == sayi`): görünüm 0'dan buna sayar.
    public let deger: Int?
    public let sonEk: String
    public let paragraf: String
}

public func taramaSonucMetni(tahmin t: Int) -> TaramaSonucMetni {
    let ust = t >= 1000 ? "Altı yıl boşa gitmemiş."
        : t >= 100 ? "Sağlam bir temel var." : "Birlikte başlıyoruz."
    let paragraf = t >= 1000
        ? "Gündelik bir Hollandaca metnin büyük kısmını zaten tanıyorsun. Plaatje yalnızca eksik kalanlara resim çizecek, gerisini rahat bırakacak."
        : "Plaatje bilmediğin kelimelere resim çizecek; bildiklerini rahat bırakacak."
    if t >= 20_000 {
        return TaramaSonucMetni(ustSatir: ust, onEk: "Aslında ", sayi: binlik(20_000), deger: 20_000,
                                sonEk: "'den fazla kelime biliyorsun.", paragraf: paragraf)
    }
    if t <= 0 {
        return TaramaSonucMetni(ustSatir: ust,
                                onEk: "Henüz bildiğin kelime çıkmadı; ilk evlerini okurken kuracağız.",
                                sayi: nil, deger: nil, sonEk: "", paragraf: paragraf)
    }
    let deger = tahminGosterimi(t)
    return TaramaSonucMetni(ustSatir: ust, onEk: "Aslında yaklaşık ", sayi: binlik(deger), deger: deger,
                            sonEk: " kelime biliyorsun.", paragraf: paragraf)
}

public func taramaOzetMetni(_ s: TaramaSonucu?, durum: TaramaDurumu, tarih: (Date) -> String) -> String {
    switch durum {
    case .atlandi: return "Tarama atlandı"
    case .bekliyor: return "Tarama henüz yapılmadı"
    case .tamamlandi:
        guard let s else { return "Tarama henüz yapılmadı" }
        return "Tahmin: yaklaşık \(binlik(tahminGosterimi(s.tahmin))) kelime · \(tarih(s.tarih))"
    }
}

public func taramaBasligi(isaretli: Int) -> String {
    "Kısa tarama · \(isaretli) kelime işaretli"
}

/// Tarama çipinin VoiceOver değeri.
public func taramaCipiErisimDegeri(isaretli: Bool) -> String {
    isaretli ? "seçili" : "seçili değil"
}

/// Sonuç ekranının resim sırası: kitaplıkta çizimi olan ilk (en eski) `enFazla` kelimenin güncel
/// resmi; aynı anda eklenenler anahtara göre. Çizim yoksa boş (yalnız cümle gösterilir).
public func taramaResimleri(_ kelimeler: [KelimeAnahtari: KelimeKaydi], enFazla: Int = 4) -> [String] {
    kelimeler.values
        .compactMap { k in k.guncelCizim.map { (eklenme: k.eklenme, anahtar: k.id.description, dosya: $0.dosya) } }
        .sorted { ($0.eklenme, $0.anahtar) < ($1.eklenme, $1.anahtar) }
        .prefix(max(enFazla, 0))
        .map(\.dosya)
}
