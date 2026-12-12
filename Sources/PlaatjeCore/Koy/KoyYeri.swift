import Foundation

/// Bir kelimenin köydeki yeri (K9): de yakası, het yakası, kanal (tekne) ya da pazar (tezgâh).
public enum KoyYeri: String, Codable, Sendable { case deYakasi, hetYakasi, kanal, pazar }

/// İsim + `het` -> het yakası; diğer isimler -> de yakası; fiil -> kanal; sıfat, zarf, diğer ->
/// pazar; işlev, özel ad, sayı -> yok. Türü belli olmayan kayıt buraya gelmeden süzülür (K14).
public func koyYeri(tur: SozcukTuru, artikel: Artikel?) -> KoyYeri? {
    switch tur {
    case .isim: artikel == .het ? .hetYakasi : .deYakasi
    case .fiil: .kanal
    case .sifat, .zarf, .diger: .pazar
    case .islev, .ozelAd, .sayi: nil
    }
}

// MARK: Kart satırı (R2-16)

/// Kelime kartındaki "köyde nerede" satırı: `onEk`, vurgulu `vurgu` (artikel), `sonEk`; SF Symbol `simge`.
public struct KartYeriSatiri: Equatable, Sendable {
    public let onEk: String
    public let vurgu: String?
    public let sonEk: String
    public let simge: String

    public init(onEk: String, vurgu: String?, sonEk: String, simge: String) {
        self.onEk = onEk; self.vurgu = vurgu; self.sonEk = sonEk; self.simge = simge
    }
}

/// Köyde yeri olmayan kelimede satır yok; resmi henüz yoksa "yerleşecek".
public func kartYeriSatiri(_ yer: KoyYeri?, cizimVar: Bool) -> KartYeriSatiri? {
    guard let yer else { return nil }
    guard cizimVar else {
        return KartYeriSatiri(onEk: "Resmi gelince köyüne yerleşecek", vurgu: nil, sonEk: "", simge: "house")
    }
    switch yer {
    case .deYakasi:
        return KartYeriSatiri(onEk: "Köyünde ", vurgu: "de", sonEk: " yakasına yerleşti", simge: "house.fill")
    case .hetYakasi:
        return KartYeriSatiri(onEk: "Köyünde ", vurgu: "het", sonEk: " yakasına yerleşti", simge: "house.fill")
    case .kanal:
        return KartYeriSatiri(onEk: "Köyünde kanala tekne oldu", vurgu: nil, sonEk: "", simge: "sailboat.fill")
    case .pazar:
        return KartYeriSatiri(onEk: "Köyünde pazarda tezgâh açtı", vurgu: nil, sonEk: "", simge: "storefront.fill")
    }
}

// MARK: Köydeki kelimeler (K9, K14)

/// Köyde yeri olan bir kelime: yerleşimin tek girdisi. Ayrıca saklanmaz, kayıtlardan türetilir.
public struct KoyKelimesi: Equatable, Sendable {
    public let anahtar: KelimeAnahtari
    public let lemma: String
    public let artikel: Artikel?
    public let yer: KoyYeri
    public let eklenme: Date
    /// Güncel çizimin dosya adı.
    public let resim: String
    /// Bu akşamın sönük lambalarından mı.
    public let sonuk: Bool

    public init(anahtar: KelimeAnahtari, lemma: String, artikel: Artikel?, yer: KoyYeri, eklenme: Date,
                resim: String, sonuk: Bool) {
        self.anahtar = anahtar; self.lemma = lemma; self.artikel = artikel; self.yer = yer
        self.eklenme = eklenme; self.resim = resim; self.sonuk = sonuk
    }
}

/// Kartı ve resmi olan, türü belli her içerik kelimesi bir evdir ("hiçbir ev yıkılmaz"): öğrenme
/// durumu, silinen metin ya da zaman evi kaldırmaz. Sıra: en yeni önce, eşitlikte anahtar.
public func koyKelimeleri(_ kelimeler: [KelimeAnahtari: KelimeKaydi],
                          sonukler: Set<KelimeAnahtari>) -> [KoyKelimesi] {
    kelimeler.values.compactMap { k -> KoyKelimesi? in
        guard let kart = k.kart, let cizim = k.guncelCizim, k.turBiliniyor,
              let yer = koyYeri(tur: k.tur, artikel: kart.artikel) else { return nil }
        return KoyKelimesi(anahtar: k.id, lemma: k.id.lemma, artikel: kart.artikel, yer: yer, eklenme: k.eklenme,
                           resim: cizim.dosya, sonuk: sonukler.contains(k.id))
    }
    .sorted(by: koyKelimesiSirasi)
}

/// En yeni önce; eşit eklenmede `description` artan.
func koyKelimesiSirasi(_ a: KoyKelimesi, _ b: KoyKelimesi) -> Bool {
    a.eklenme != b.eklenme ? a.eklenme > b.eklenme : a.anahtar.description < b.anahtar.description
}

/// Köy açılınca yay ile yerleşen yeni evler: son ziyaretten sonra eklenenler, en yeni önce, en çok
/// `enCok`. Hiç ziyaret yoksa en yeni `enCok` ev. `koy` en yeni önce sıralıdır (`koyKelimeleri`).
public func koyYeniEvleri(_ koy: [KoyKelimesi], sonZiyaret: Date?, enCok: Int = 12) -> [KoyKelimesi] {
    Array(koy.filter { k in sonZiyaret.map { k.eklenme > $0 } ?? true }.prefix(enCok))
}
