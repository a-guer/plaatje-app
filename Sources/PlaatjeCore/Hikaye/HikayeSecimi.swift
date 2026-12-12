import Foundation

// Hikâyenin kelimeleri (K2) ve hikâyenin ne zaman doğacağı (K1). İkisi de saf işlevdir.

/// Hikâyeye girebilecek bir kelime: istemin satırı ve sıralamanın anahtarları.
public struct HikayeKelimesi: Equatable, Sendable {
    public let anahtar: KelimeAnahtari
    public let tur: SozcukTuru
    public let artikel: Artikel?
    public let anlam: String
    /// Kelimeye ilk bakılan an: kaydın ilk `.ilkBakis` tekrarı, yoksa köye girdiği an.
    public let ilkBakis: Date

    public init(anahtar: KelimeAnahtari, tur: SozcukTuru, artikel: Artikel?, anlam: String, ilkBakis: Date) {
        self.anahtar = anahtar; self.tur = tur; self.artikel = artikel; self.anlam = anlam
        self.ilkBakis = ilkBakis
    }
}

/// Seçilen kelimeler (sıralı, en çok `HikayeKurali.enCokKelime`) ve kullanılan pencere (7 ya da 30 gün).
public struct HikayeSecimi: Equatable, Sendable {
    public let kelimeler: [HikayeKelimesi]
    public let pencere: Int

    public init(kelimeler: [HikayeKelimesi], pencere: Int) {
        self.kelimeler = kelimeler; self.pencere = pencere
    }
}

/// K2. Adaylar köyde evi olan kelimelerdir; ayrıca bakılmış (`fsrs != nil`) ve `.bilinen` olmayan.
/// Önce son 7 gün, 4'ten az aday varsa son 30 gün; yine azsa `nil`. Sıra: önceki hikâyelerde
/// kullanılmamışlar önce, sonra ilk bakışı en yeni olan, eşitlikte `description` artan.
/// `tur` ve `anlam` `kelimeler`'den gelir; kaydı ya da kartı olmayan kelime atlanır.
public func hikayeKelimeleri(koy: [KoyKelimesi], kelimeler: [KelimeAnahtari: KelimeKaydi], anlik: OgrenmeAnligi,
                             oncekiler: Set<KelimeAnahtari>, simdi: Date, takvim: Calendar) -> HikayeSecimi? {
    let adaylar = koy.compactMap { k -> HikayeKelimesi? in
        guard let kayit = anlik.kayitlar[k.anahtar], kayit.fsrs != nil, kayit.durum != .bilinen,
              let kelime = kelimeler[k.anahtar], let kart = kelime.kart else { return nil }
        let ilkBakis = kayit.gecmis.first { $0.kaynak == .ilkBakis }?.tarih ?? k.eklenme
        return HikayeKelimesi(anahtar: k.anahtar, tur: kelime.tur, artikel: k.artikel, anlam: kart.anlam,
                              ilkBakis: ilkBakis)
    }
    func penceredekiler(_ gun: Int) -> [HikayeKelimesi] {
        adaylar.filter { Zamanlayici.gunFarki($0.ilkBakis, simdi, takvim: takvim) < gun }
    }
    var pencere = HikayeKurali.yakinGun
    var secilen = penceredekiler(pencere)
    if secilen.count < HikayeKurali.enAzKelime {
        pencere = HikayeKurali.genisGun
        secilen = penceredekiler(pencere)
    }
    guard secilen.count >= HikayeKurali.enAzKelime else { return nil }
    let sirali = secilen.sorted { x, y in
        let xOnceki = oncekiler.contains(x.anahtar), yOnceki = oncekiler.contains(y.anahtar)
        if xOnceki != yOnceki { return !xOnceki }
        if x.ilkBakis != y.ilkBakis { return x.ilkBakis > y.ilkBakis }
        return x.anahtar.description < y.anahtar.description
    }
    return HikayeSecimi(kelimeler: Array(sirali.prefix(HikayeKurali.enCokKelime)), pencere: pencere)
}

/// Hikâyenin neden başlamadığı (K1). Hiçbiri kullanıcıya suçluluk ya da sayı göstermez.
public enum HikayeBeklemeNedeni: Equatable, Sendable {
    case yuklenmedi, ayarYok, bekleyenVar, bugunOkundu, yakinZamandaDenendi, azKelime, cizimHakkiAz
}

public enum HikayeKarari: Equatable, Sendable {
    case bekle(HikayeBeklemeNedeni)
    case baslat(HikayeSecimi)
}

/// K1'in 1–7. kuralları, sırasıyla; ilk tutan karar verir. Kural 0 (defter kapalı) `HikayeDefteri.karar`'dadır.
public func hikayeKarari(dosya: HikayeDosyasi, secim: HikayeSecimi?, ayarlarTamam: Bool, kareHakki: Int,
                         basarisizlar: [Date], araligiAtla: Bool, simdi: Date, takvim: Calendar) -> HikayeKarari {
    // 1. Bağlantı ayarı yok.
    guard ayarlarTamam else { return .bekle(.ayarYok) }
    // 2. En çok bir hikâye bekler: okunmamış hikâye varken yenisi doğmaz.
    if let g = dosya.gecerli, g.okundu == nil { return .bekle(.bekleyenVar) }
    // 3. Bugün okunduysa yenisi yarın (saat geri alınmışsa da: okunma günü bugünden sonra olabilir).
    let bugun = Zamanlayici.gun(simdi, takvim: takvim)
    if let okundu = dosya.gecerli?.okundu, Zamanlayici.gun(okundu, takvim: takvim) >= bugun {
        return .bekle(.bugunOkundu)
    }
    // 4. Günde en çok 3 deneme; son başarısızlıktan sonra 15 dakika (bağlantı dönüşü atlar).
    if hikayeDenemeBekletiyor(basarisizlar: basarisizlar, araligiAtla: araligiAtla, simdi: simdi, takvim: takvim) {
        return .bekle(.yakinZamandaDenendi)
    }
    // 5. Yeterli kelime yok.
    guard let secim, secim.kelimeler.count >= HikayeKurali.enAzKelime else { return .bekle(.azKelime) }
    // 6. Bugün dört kare çizilecek yer yok (K3).
    guard kareHakki >= HikayeKurali.kareSayisi else { return .bekle(.cizimHakkiAz) }
    // 7.
    return .baslat(secim)
}

/// `.gecikti` gösterilirken bir kez yeniden denenecek an (R4-14): bugün 3'ten az başarısızlık var ve son
/// başarısızlık 15 dakika içindeyse `son + 900 sn`; değilse `nil`.
public func hikayeYenidenDenemeZamani(basarisizlar: [Date], simdi: Date, takvim: Calendar) -> Date? {
    guard bugunkuBasarisizlik(basarisizlar, simdi: simdi, takvim: takvim) < HikayeKurali.gundeEnCokDeneme,
          let son = basarisizlar.max(), araliktaMi(son, simdi: simdi) else { return nil }
    return son.addingTimeInterval(HikayeKurali.denemeAraligi)
}

private func hikayeDenemeBekletiyor(basarisizlar: [Date], araligiAtla: Bool, simdi: Date, takvim: Calendar) -> Bool {
    if bugunkuBasarisizlik(basarisizlar, simdi: simdi, takvim: takvim) >= HikayeKurali.gundeEnCokDeneme {
        return true
    }
    guard !araligiAtla, let son = basarisizlar.max() else { return false }
    return araliktaMi(son, simdi: simdi)
}

private func bugunkuBasarisizlik(_ basarisizlar: [Date], simdi: Date, takvim: Calendar) -> Int {
    let bugun = Zamanlayici.gun(simdi, takvim: takvim)
    return basarisizlar.filter { Zamanlayici.gun($0, takvim: takvim) == bugun }.count
}

/// `0 ≤ simdi − t < denemeAraligi`.
private func araliktaMi(_ t: Date, simdi: Date) -> Bool {
    let gecen = simdi.timeIntervalSince(t)
    return gecen >= 0 && gecen < HikayeKurali.denemeAraligi
}

/// Hikâye denetiminin sırası (R4-5, R4-14). Aynı anda tek tur çalışır; tur sürerken gelen tetikler kaybolmaz:
/// tek bir ek tur ister ve "aralığı atla" istekleri birleşir (biri atlıyorsa ek tur atlar). Böylece bağlantı
/// dönüşü, o an süren sıradan bir denetime denk gelse de 15 dakikayı atlar. Uygulama durumu `tetik`'i ilk
/// `await`'ten önce, `turBitti`'yi her turun sonunda aynı aktörde çağırır.
public struct HikayeDenetimSirasi: Equatable, Sendable {
    /// Bir tur sürüyor.
    public private(set) var suruyor = false
    /// Tur bitince istenen ek tur ve onun "aralığı atla"sı; `nil`: ek tur yok.
    public private(set) var bekleyen: Bool? = nil

    public init() {}

    /// Bir tetik geldi. Denetim yoksa tur hemen başlar (`true`). Sürüyorsa istek ek tura katılır (`false`).
    public mutating func tetik(araligiAtla: Bool) -> Bool {
        guard suruyor else {
            suruyor = true
            return true
        }
        bekleyen = (bekleyen ?? false) || araligiAtla
        return false
    }

    /// Bir tur bitti: ek tur istendiyse onun "aralığı atla"sı (tur sürmeye devam eder), değilse `nil` (denetim biter).
    public mutating func turBitti() -> Bool? {
        guard let sonraki = bekleyen else {
            suruyor = false
            return nil
        }
        bekleyen = nil
        return sonraki
    }
}
