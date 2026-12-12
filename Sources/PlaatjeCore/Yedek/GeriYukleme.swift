import Foundation

/// Geri yüklemenin dosya sistemine dokunan her adımı buradan geçer. `once` adımdan hemen önce
/// çağrılır: testler bir adımı düşürür (disk dolu) ya da o anın kopyasını alır (çökme benzetimi).
/// Uygulama varsayılanı kullanır: hiçbir şey yapmaz.
struct DosyaAdimlari {
    enum Adim: Equatable {
        case klasorKur(URL), yaz(URL), oku(URL), tasi(URL, URL), sil(URL)

        /// Disk dolunca düşen adımlar.
        var yazmaMi: Bool {
            switch self {
            case .klasorKur, .yaz: true
            case .oku, .tasi, .sil: false
            }
        }
    }

    var once: (Adim) throws -> Void

    init(once: @escaping (Adim) throws -> Void = { _ in }) { self.once = once }

    func klasorKur(_ url: URL) throws {
        try once(.klasorKur(url))
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func yaz(_ veri: Data, _ url: URL) throws {
        try once(.yaz(url))
        try veri.write(to: url, options: .atomic)
    }

    func oku(_ url: URL) throws -> Data {
        try once(.oku(url))
        return try Data(contentsOf: url)
    }

    /// Kök ve kardeşleri aynı birimdedir: taşıma, atomik bir yeniden adlandırmadır.
    func tasi(_ kaynak: URL, _ hedef: URL) throws {
        try once(.tasi(kaynak, hedef))
        try FileManager.default.moveItem(at: kaynak, to: hedef)
    }

    func sil(_ url: URL) throws {
        try once(.sil(url))
        try FileManager.default.removeItem(at: url)
    }

    /// Klasörü güvenle siler (N3): önce aynı birimde benzersiz bir çöp adına atomik olarak taşınır, sonra
    /// silinir. `removeItem` özyinelemeli ve atomik değildir; yarıda kalırsa damga çoktan gitmiş olabilir. Ad ise
    /// taşımayla bir anda boşalır: yarım kalan yalnız çöp klasörüdür ve sonraki açılış onu süpürür
    /// (`GeriYukleme.copleriSupur`). Taşımadan sonraki silme düşerse hata fırlatılmaz: klasör adı boşaldı.
    func klasorSil(_ url: URL) throws {
        try once(.sil(url))
        let cop = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent)\(GeriYukleme.copEki)\(UUID().uuidString)",
                                    isDirectory: true)
        try FileManager.default.moveItem(at: url, to: cop)
        try? sil(cop)
    }
}

private func varMi(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

/// R3-2: önce işaret, sonra hazırlık; hazırlık **yalnız işaret gerçekten silindiyse** silinir. İşaret
/// silinemezse ikisi de yerinde kalır (`false`): yaşayan, okunabilen bir işaret hep eksiksiz bir hazırlığı gösterir,
/// sonraki açılış yeniden dener ya da temizler. İşaret hiç yoksa hazırlığa dokunulmaz (I2): onu gösteren
/// bir işaret yoksa klasör Plaatje'nin sayılmaz.
@discardableResult
private func isaretVeHazirligiSil(_ m: URL, _ h: URL, _ a: DosyaAdimlari) -> Bool {
    guard varMi(m) else { return true }
    try? a.sil(m)
    guard !varMi(m) else { return false }
    if varMi(h) { try? a.klasorSil(h) }
    return true
}

/// Hazırlık klasörünün içerik özeti: sıralı `yol`, `boyut`, `ozet` üçlülerinin FNV-1a 64'ü. İşarete
/// yazılır; takastan önce hazırlık klasörü buna karşı denetlenir (eksik ya da değişmiş hazırlık köke
/// asla taşınmaz).
func hazirlikOzeti(_ dosyalar: [YedekDosyasi]) -> String {
    let satirlar = dosyalar.sorted { $0.yol < $1.yol }.map { "\($0.yol)\u{0}\($0.boyut)\u{0}\($0.ozet)\n" }
    return "\(dosyalar.count)-" + ozetMetni(kararliOzet(satirlar.joined()))
}

/// İki aşamalı geri yükleme (K2): `hazirla` yedeği kökün kardeşine açar; bir sonraki açılışta,
/// eski süreç çıktıktan ve Depo açılmadan önce `bekleyeniUygula` takası yapar.
///
/// Değişmezler:
/// - Kök, ancak `.bozuk-*` dahil doğrulanmış bir güvenlik yedeği yazıldıktan sonra yerinden
///   kalkar. Eski klasör (E) yalnız bu adımdan sonra var olur; bu yüzden E'nin içeriği her zaman
///   doğrulanmış bir güvenlik yedeğindedir ve E silinebilir.
/// - Her temizlikte önce işaret (M), sonra hazırlık klasörü (H) silinir (R3-2): H'siz kalan alındısız M,
///   sonraki açılışta zararsızca silinir.
/// - E ve H yalnız onları gösteren bir işaret varken silinir (I2). Her işaret H'yi gösterir; E'yi yalnız
///   `guvenlikAlindi`, `takasBitti` ve `eskiSilinecek` gösterir (E ancak a'dan sonra doğar). İşaret E'den
///   önce silinmez. İşaretsiz bir `<kök>-eski` ya da `<kök>-geri-yukleme` (kullanıcının elle aldığı kopya
///   olabilir) hiç silinmez; yükleme onun yerine `klasorAdiDolu` ile durur.
/// - Damgalar (R3-44, N2): H kurulur kurulmaz `.plaatje-hazirlik`, E doğar doğmaz `.plaatje-eski` taşır. İşaretsiz
///   ama damgalı H ya da E Plaatje'nindir ve güvenle silinir; damgasız E hiçbir zaman silinmez (işaret onu
///   gösterse bile: bizim E'miz çoktan silinmiş, aynı adla kullanıcının klasörü durabilir).
/// - Klasörler önce atomik olarak gizli bir çöp adına taşınır, sonra silinir (N3); yarım kalan çöp açılışta
///   süpürülür. Böylece damga, klasör adı boşalmadan asla kaybolmaz.
/// - "Yedek yüklendi" yalnız takas gerçekten olduysa döner (alındı: `takasBitti`, ya da
///   `guvenlikAlindi` iken H'nin köke taşındığı görülürse).
/// - Hiçbir adım güvenlik yedeğini silmez.
public enum GeriYukleme {
    // MARK: Yollar

    private static func kardes(_ kok: URL, _ ek: String, klasor: Bool) -> URL {
        let k = kok.standardizedFileURL
        return k.deletingLastPathComponent().appendingPathComponent(k.lastPathComponent + ek, isDirectory: klasor)
    }

    /// `<kökün üstü>/<kök adı>-geri-yukleme/`
    public static func hazirlik(kok: URL) -> URL { kardes(kok, "-geri-yukleme", klasor: true) }

    /// `<kökün üstü>/<kök adı>-geri-yukleme.json`
    public static func isaret(kok: URL) -> URL { kardes(kok, "-geri-yukleme.json", klasor: false) }

    /// `<kökün üstü>/<kök adı>-eski/`
    public static func eski(kok: URL) -> URL { kardes(kok, "-eski", klasor: true) }

    /// Hazırlık klasörünün damgası (R3-44): işaretsiz kalmış damgalı H Plaatje'nindir ve güvenle silinir.
    static let hazirlikDamgasi = ".plaatje-hazirlik"
    /// Eski klasörün damgası (N2): K → E'den hemen sonra yazılır; E yalnız damgalıysa silinir.
    static let eskiDamgasi = ".plaatje-eski"

    /// Çöp klasörü adının eki: `.<klasör adı>.silinecek-<UUID>`.
    static let copEki = ".silinecek-"

    /// `ad`, bu kökün H, E ya da kurtarma klasörünün çöp adı mı (`.<ad>.silinecek-<UUID>`, N3).
    static func copMu(_ ad: String, kok: URL) -> Bool {
        [hazirlik(kok: kok), eski(kok: kok), kurtarmaKlasoru(kok: kok)].contains {
            ad.hasPrefix(".\($0.lastPathComponent)\(copEki)")
        }
    }

    /// Yarım silinmiş çöp klasörlerini siler (N3). Adları yalnız `klasorSil` verir: Plaatje'nindir.
    static func copleriSupur(kok: URL, _ a: DosyaAdimlari) {
        let ust = kok.standardizedFileURL.deletingLastPathComponent()
        for ad in (try? FileManager.default.contentsOfDirectory(atPath: ust.path)) ?? [] where copMu(ad, kok: kok) {
            try? a.sil(ust.appendingPathComponent(ad, isDirectory: true))
        }
    }

    private static func damgaliMi(_ klasor: URL, _ damga: String) -> Bool {
        varMi(klasor.appendingPathComponent(damga))
    }

    /// Köke geri taşınan klasörün damgası silinir (yedeğe girmez; yalnız düzen için). Hata sessizdir.
    private static func damgayiKaldir(_ kok: URL, _ damga: String, _ a: DosyaAdimlari) {
        let url = kok.appendingPathComponent(damga)
        if varMi(url) { try? a.sil(url) }
    }

    /// `<kökün üstü>/Plaatje-guvenlik-yedekleri/`
    public static func guvenlikKlasoru(kok: URL) -> URL {
        kok.standardizedFileURL.deletingLastPathComponent()
            .appendingPathComponent("Plaatje-guvenlik-yedekleri", isDirectory: true)
    }

    // MARK: İşaret

    public struct Isaret: Codable, Equatable, Sendable {
        /// Aşama, takasın alındısıdır (R3-2). `eskiSilinecek`: takas bitti ve bildirildi, yalnız E'nin silinmesi
        /// kaldı (I2: işaret E'den önce silinmez); sonraki açılış not göstermeden E'yi, sonra işareti siler.
        public enum Asama: String, Codable, Sendable { case hazir, guvenlikAlindi, takasBitti, eskiSilinecek }

        public var asama: Asama
        public var tarih: Date
        /// Yüklenecek yedeğin ayarları; yükleme bitince uygulanır.
        public var ayarlar: YedekAyarlari
        /// Doğrulanmış güvenlik yedeğinin tam yolu.
        public var guvenlikYedegi: String?
        /// Hazırlık klasörünün `hazirlikOzeti`: takastan önce klasör buna karşı denetlenir. `nil` ise
        /// hazırlık doğrulanamaz ve takas yapılmaz.
        public var hazirlikOzeti: String?

        public init(asama: Asama, tarih: Date, ayarlar: YedekAyarlari, guvenlikYedegi: String? = nil,
                    hazirlikOzeti: String? = nil) {
            self.asama = asama; self.tarih = tarih; self.ayarlar = ayarlar; self.guvenlikYedegi = guvenlikYedegi
            self.hazirlikOzeti = hazirlikOzeti
        }
    }

    private static func isaretOku(_ url: URL) -> Isaret? {
        guard let veri = try? Data(contentsOf: url) else { return nil }
        return try? YedekBicimi.cozucu().decode(Isaret.self, from: veri)
    }

    private static func isaretYaz(_ m: Isaret, _ url: URL, _ a: DosyaAdimlari) throws {
        try a.yaz(try YedekBicimi.kodlayici().encode(m), url)
    }

    /// İşaret E'yi gösteriyor mu (I2): E yalnız güvenlik yedeği doğrulandıktan sonra doğar.
    private static func eskiyiGosterir(_ m: Isaret?) -> Bool {
        switch m?.asama {
        case .guvenlikAlindi?, .takasBitti?, .eskiSilinecek?: true
        case .hazir?, nil: false
        }
    }

    /// I2: önce E, sonra işaret (ve hazırlık). E silinemezse işaret `eskiSilinecek` olarak kalır. N2: E yalnız
    /// damgalıysa Plaatje'nindir; damgasız bir `<kök>-eski` (bizim E'miz çoktan silinmiş, kullanıcı aynı adla bir
    /// klasör kurmuş) silinmez, yalnız bayat işaret gider.
    private static func eskiyiSil(_ m: Isaret, mURL: URL, hURL: URL, eURL: URL, _ a: DosyaAdimlari) {
        let bizim = { varMi(eURL) && damgaliMi(eURL, eskiDamgasi) }
        if bizim() { try? a.klasorSil(eURL) }
        if bizim() {
            yalnizEskiKalsin(m, mURL: mURL, hURL: hURL, a)
        } else {
            isaretVeHazirligiSil(mURL, hURL, a)
        }
    }

    /// E duruyor ve işaret onu gösteriyor: işaret `eskiSilinecek` olur (sonraki açılış E'yi siler, "yüklendi"
    /// demez). Hazırlık ancak işaret bekleyen olmaktan çıkınca silinir (R3-2): yazılamazsa ikisi de kalır.
    private static func yalnizEskiKalsin(_ m: Isaret, mURL: URL, hURL: URL, _ a: DosyaAdimlari) {
        var temizlik = m
        temizlik.asama = .eskiSilinecek
        guard m.asama == .eskiSilinecek || (try? isaretYaz(temizlik, mURL, a)) != nil else { return }
        if varMi(hURL) { try? a.klasorSil(hURL) }
    }

    // MARK: Hazırlama

    /// Doğrulanmış yedeği `hazirlik(kok:)` klasörüne açar. Önce boş (bekleyen olmayan) bir işaret yazar,
    /// böylece yarıda kalan hazırlık da bir işaretin gösterdiği klasördür ve sonraki açılışta silinir;
    /// `.hazir` işareti en son yazılır. Kök hiç değişmez. Var olan bir işaretin gösterdiği hazırlık ve eski
    /// klasör silinir; işaretsiz olanlar kullanıcınındır: hiçbir şeye dokunulmadan `klasorAdiDolu` (I2).
    public static func hazirla(_ y: Yedek, kok: URL, simdi: Date = Date()) throws(YedekHatasi) {
        try hazirla(y, kok: kok, simdi: simdi, adimlar: DosyaAdimlari())
    }

    static func hazirla(_ y: Yedek, kok: URL, simdi: Date, adimlar a: DosyaAdimlari) throws(YedekHatasi) {
        try YedekBicimi.dogrula(y.dosyalar)
        let m = isaret(kok: kok), h = hazirlik(kok: kok), e = eski(kok: kok)
        let isaretVar = varMi(m)
        if varMi(e) {
            // Damgalı E önceki bir takasındır (N2): içeriği o takasın doğrulanmış güvenlik yedeğinde. Damgasız E
            // kullanıcınındır.
            guard damgaliMi(e, eskiDamgasi) else { throw .klasorAdiDolu(e.lastPathComponent) }
            do { try a.klasorSil(e) } catch { throw .yazilamadi }
        }
        if varMi(h) && !isaretVar {
            // R3-44: işareti silinmiş ama kendisi silinememiş damgalı hazırlık Plaatje'nindir.
            guard damgaliMi(h, hazirlikDamgasi) else { throw .klasorAdiDolu(h.lastPathComponent) }
            do { try a.klasorSil(h) } catch { throw .yazilamadi }
        }
        // Yazılamazsa hiçbir şey değişmedi: önceki bekleyen yükleme sürer (N6).
        do { try a.yaz(Data(), m) } catch { throw .yazilamadi }
        do {
            if varMi(h) { try a.klasorSil(h) }
            try agaciYaz(y.dosyalar, h, a, damga: hazirlikDamgasi)
            try isaretYaz(Isaret(asama: .hazir, tarih: simdi, ayarlar: y.ayarlar,
                                 hazirlikOzeti: hazirlikOzeti(y.dosyalar)), m, a)
        } catch {
            isaretVeHazirligiSil(m, h, a)
            throw .yazilamadi
        }
    }

    /// Dosyaları yeni `klasor`'e yazar; her dosya geri okunup yedekteki baytla karşılaştırılır. `damga`
    /// verildiyse klasör kurulur kurulmaz, ilk dosyadan önce yazılır (nokta dosyası: yedeğe ve özete girmez).
    private static func agaciYaz(_ dosyalar: [YedekDosyasi], _ klasor: URL, _ a: DosyaAdimlari,
                                 damga: String? = nil) throws {
        try a.klasorKur(klasor)
        if let damga { try a.yaz(Data(), klasor.appendingPathComponent(damga)) }
        var kurulan: Set<String> = [klasor.path]
        for d in dosyalar {
            let url = klasor.appendingPathComponent(d.yol)
            let ust = url.deletingLastPathComponent()
            if kurulan.insert(ust.path).inserted { try a.klasorKur(ust) }
            try a.yaz(d.veri, url)
            // Diskteki bayt, yedekteki baytla aynı mı?
            guard try a.oku(url) == d.veri else { throw YedekHatasi.yazilamadi }
        }
    }

    /// Bekleyen (hazırlanmış, henüz takas edilmemiş) bir geri yükleme var mı: işaret `hazir` ya da
    /// `guvenlikAlindi`. Okunamayan (yarıda kalmış hazırlığın boş işareti dahil), takası bitmiş ya da yalnız
    /// temizlik bekleyen işaret bekleyen yükleme değildir. Yeni bir `hazirla` düştüğünde önceki yükleme bir
    /// sonraki açılışta yine yapılabilir (N6).
    public static func bekleyenVar(kok: URL) -> Bool {
        switch isaretOku(isaret(kok: kok))?.asama {
        case .hazir?, .guvenlikAlindi?: true
        case .takasBitti?, .eskiSilinecek?, nil: false
        }
    }

    /// "Yüklemeden vazgeç" (R3-41): bekleyen yükleme kaldırılır; önce işaret, sonra hazırlık (R3-2). Köke,
    /// eski klasöre ve güvenlik yedeklerine dokunulmaz. İşaret silinemezse ikisi de yerinde kalır (`false`).
    public static func bekleyeniBirak(kok: URL) -> Bool {
        bekleyeniBirak(kok: kok, adimlar: DosyaAdimlari())
    }

    static func bekleyeniBirak(kok: URL, adimlar a: DosyaAdimlari) -> Bool {
        isaretVeHazirligiSil(isaret(kok: kok), hazirlik(kok: kok), a)
    }

    // MARK: Eski süreci bekleme (R3-1)

    /// 100 ms aralıkla `yasiyor` sorulur; süreç çıkınca `true`. `enFazla` dolarsa `false`: çağıran
    /// takası bu açılışta yapmaz, işaret bir sonraki açılışı bekler. Uygulamada
    /// `yasiyor` = `kill(pid, 0) == 0`.
    public static func eskiSureciBekle(pid: Int32, yasiyor: (Int32) -> Bool, uyu: (Duration) -> Void,
                                       enFazla: Duration = .seconds(10)) -> Bool {
        let aralik = Duration.milliseconds(100)
        var gecen = Duration.zero
        while yasiyor(pid) {
            guard gecen < enFazla else { return false }
            uyu(aralik)
            gecen += aralik
        }
        return true
    }

    // MARK: Kurtarma (R3-39)

    /// Kök yok ve bir geri yükleme sürüyordu (işaret, hazırlık ya da eski klasör var): çağıran **boş
    /// kitaplık kurmaz** (Depo açmaz); güvenlik yedeğine döner ya da sakin bir kurtarma notu gösterir.
    /// `bekleyeniUygula`'dan sonra sorulur. Kök varsa ya da hiç iz yoksa (ilk açılış) `false`.
    ///
    /// R3-42: yalnız güvenlik yedekleri bir yüklemenin sürdüğünü göstermez: kitaplığını bilerek silen
    /// kullanıcıya (ya da yeni kurulumda, aynı üst klasördeki başka bir köke) eski bir yedek kendiliğinden
    /// geri konmaz. Güvenlik yedekleri silinmez; elle geri yüklenebilir.
    public static func kurtarmaGerekli(kok: URL) -> Bool {
        guard !varMi(kok) else { return false }
        return varMi(isaret(kok: kok)) || varMi(hazirlik(kok: kok)) || varMi(eski(kok: kok))
    }

    /// Güvenlik klasöründeki en yeni `Plaatje-once-<yyyy-MM-dd-HHmmss>[-n].plaatje` (ad sırasıyla;
    /// aynı saniyede `-n` büyük olan daha yenidir). Yoksa `nil`.
    public static func sonGuvenlikYedegi(kok: URL) -> URL? {
        let klasor = guvenlikKlasoru(kok: kok)
        let onek = "Plaatje-once-", sonek = ".\(YedekBicimi.uzanti)"
        let adaylar: [(zaman: String, n: Int, ad: String)] = ((try? FileManager.default
            .contentsOfDirectory(atPath: klasor.path)) ?? []).compactMap { ad in
            guard ad.hasPrefix(onek), ad.hasSuffix(sonek) else { return nil }
            let govde = ad.dropFirst(onek.count).dropLast(sonek.count)
            let parcalar = govde.split(separator: "-", omittingEmptySubsequences: false)
            guard parcalar.count == 4 || parcalar.count == 5 else { return nil }
            let n = parcalar.count == 5 ? Int(parcalar[4]) : 1
            guard let n else { return nil }
            return (parcalar.prefix(4).joined(separator: "-"), n, ad)
        }
        guard let son = adaylar.max(by: { ($0.zaman, $0.n) < ($1.zaman, $1.n) }) else { return nil }
        return klasor.appendingPathComponent(son.ad)
    }

    // MARK: Güvenlik yedeğine dönüş (R3-39)

    public enum KurtarmaHatasi: Equatable, Sendable {
        /// Dönülecek güvenlik yedeği yok.
        case yedekYok
        /// Seçilen güvenlik yedeği okunamadı ya da çözülüp doğrulanamadı (daha eskisine düşülmez).
        case dogrulanamadi
        /// Doğrulanmış yedek köke yazılamadı.
        case yazilamadi
    }

    public enum Kurtarma: Equatable, Sendable {
        /// Güvenlik yedeği doğrulandı, geri okunarak yazıldı ve kök oldu.
        case donuldu(guvenlikYedegi: URL)
        /// Kök kurulmadı; hiçbir iz (eski klasör, hazırlık, işaret, güvenlik yedekleri) silinmedi.
        case donulemedi(KurtarmaHatasi)
    }

    /// `<kökün üstü>/<kök adı>-kurtarma/`: güvenlik yedeği önce buraya yazılır, doğrulanınca kök olur.
    public static func kurtarmaKlasoru(kok: URL) -> URL { kardes(kok, "-kurtarma", klasor: true) }

    /// R3-39: kök yok ama bir geri yüklemenin izi var (`kurtarmaGerekli`). Çağıran Depo açmaz ve boş
    /// kitaplık kurmaz; bunun yerine bunu çağırır. Kurtarma gerekmiyorsa `nil` (hiçbir şeye dokunulmaz).
    ///
    /// - Yedek seçimi: işaret okunabiliyor ve bir güvenlik yedeği gösteriyorsa **o** (N2, N3); yoksa
    ///   `sonGuvenlikYedegi`. Seçilen yedek doğrulanamazsa daha eski bir yedeğe sessizce düşülmez.
    /// - Yedek `YedekBicimi.coz` ile çözülür (boyut, özet, yol), `kurtarmaKlasoru`'na yazılır, her dosya
    ///   geri okunup karşılaştırılır, klasör bütünüyle yedekle karşılaştırılır; ancak sonra kök olur.
    /// - Başarıda yalnız işaret ve hazırlık silinir (önce işaret; R3-2): bekleyen yükleme kalmaz ve
    ///   sonraki açılış "yüklendi" demez. Eski klasöre ve güvenlik yedeklerine hiç dokunulmaz. İşaret E'yi
    ///   gösteriyorsa silinmez, `eskiSilinecek` olur (I2): E sonraki açılışta, not gösterilmeden silinir.
    public static func guvenlikYedegineDon(kok: URL) -> Kurtarma? {
        guvenlikYedegineDon(kok: kok, adimlar: DosyaAdimlari())
    }

    static func guvenlikYedegineDon(kok: URL, adimlar a: DosyaAdimlari) -> Kurtarma? {
        guard kurtarmaGerekli(kok: kok) else { return nil }
        let mURL = isaret(kok: kok), hURL = hazirlik(kok: kok)
        let secilen: URL
        if let yol = isaretOku(mURL)?.guvenlikYedegi {
            secilen = URL(fileURLWithPath: yol)
        } else if let son = sonGuvenlikYedegi(kok: kok) {
            secilen = son
        } else {
            return .donulemedi(.yedekYok)
        }

        let yedek: Yedek
        do { yedek = try YedekBicimi.coz(try a.oku(secilen)) } catch { return .donulemedi(.dogrulanamadi) }

        let gecici = kurtarmaKlasoru(kok: kok)
        do {
            // Önceki yarım bir dönüşün kalıntısı: yalnız bu işlev yazar, kök olmadan önce silinebilir.
            if varMi(gecici) { try a.klasorSil(gecici) }
            try agaciYaz(yedek.dosyalar, gecici, a)
            // Fazla ya da eksik dosya yok: klasör, yedeğin kendisi.
            guard try klasorDosyalari(gecici) == yedek.dosyalar.sorted(by: { $0.yol < $1.yol }) else {
                throw YedekHatasi.yazilamadi
            }
            try a.tasi(gecici, kok)
        } catch {
            if varMi(gecici) { try? a.klasorSil(gecici) }
            return .donulemedi(.yazilamadi)
        }
        let eURL = eski(kok: kok)
        if varMi(eURL), let m = isaretOku(mURL), eskiyiGosterir(m) {
            yalnizEskiKalsin(m, mURL: mURL, hURL: hURL, a)
        } else {
            isaretVeHazirligiSil(mURL, hURL, a)
        }
        return .donuldu(guvenlikYedegi: secilen)
    }

    // MARK: Açılış kararı (R3-41)

    /// Açılışın Depo'dan önceki kararı.
    public enum Acilis: Equatable, Sendable {
        /// Kitaplık açılır. `geriYukleme`: `bekleyeniUygula`'nın sonucu; `kurtarilan`: dönülen güvenlik yedeği.
        case ac(geriYukleme: Sonuc?, kurtarilan: URL?)
        /// Eski süreç beklenen sürede çıkmadı ve bir yükleme bekliyor: Depo açılmaz (iki süreç aynı köke
        /// yazmasın, onaylanan yükleme sessizce ertelenmesin); "Önceki Plaatje kapanıyor…" ekranı.
        case eskiSurecBekleniyor
        /// Kök yok, yükleme sürüyordu ve güvenlik yedeğine dönülemedi: Depo açılmaz (R3-39).
        case kurtarilamadi(KurtarmaHatasi)
    }

    /// Açılışta, Depo açılmadan önce:
    /// 1. `eskiSurec` verildiyse süreç çıkana dek beklenir (R3-1). Çıkmazsa: bekleyen yükleme varsa
    ///    `.eskiSurecBekleniyor` (hiçbir şeye dokunulmaz); yoksa takas atlanır.
    /// 2. `bekleyeniUygula`; yüklendiyse `ayarlariUygula` (R3-26) ve `onbellegiSil` (R3-4).
    /// 3. `kurtarmaGerekli` ise güvenlik yedeğine dönülür; dönüldüyse `onbellegiSil`, dönülemezse
    ///    `.kurtarilamadi`.
    public static func acilis(kok: URL, eskiSurec pid: Int32?, yasiyor: (Int32) -> Bool, uyu: (Duration) -> Void,
                              uygulamaSurumu: String, simdikiAyarlar: YedekAyarlari,
                              ayarlariUygula: (YedekAyarlari) -> Void, onbellegiSil: () -> Void) -> Acilis {
        acilis(kok: kok, eskiSurec: pid, yasiyor: yasiyor, uyu: uyu, uygulamaSurumu: uygulamaSurumu,
               simdikiAyarlar: simdikiAyarlar, ayarlariUygula: ayarlariUygula, onbellegiSil: onbellegiSil,
               adimlar: DosyaAdimlari())
    }

    static func acilis(kok: URL, eskiSurec pid: Int32?, yasiyor: (Int32) -> Bool, uyu: (Duration) -> Void,
                       uygulamaSurumu: String, simdikiAyarlar: YedekAyarlari,
                       ayarlariUygula: (YedekAyarlari) -> Void, onbellegiSil: () -> Void,
                       adimlar a: DosyaAdimlari) -> Acilis {
        var sonuc: Sonuc?
        if let pid, !eskiSureciBekle(pid: pid, yasiyor: yasiyor, uyu: uyu) {
            if bekleyenVar(kok: kok) { return .eskiSurecBekleniyor }
        } else {
            sonuc = bekleyeniUygula(kok: kok, uygulamaSurumu: uygulamaSurumu, simdikiAyarlar: simdikiAyarlar,
                                    simdi: Date(), takvim: .current, adimlar: a)
            if case .yuklendi(_, let ayarlar)? = sonuc {
                ayarlariUygula(ayarlar)
                onbellegiSil()
            }
        }
        switch guvenlikYedegineDon(kok: kok, adimlar: a) {
        case nil:
            return .ac(geriYukleme: sonuc, kurtarilan: nil)
        case .donuldu(let g)?:
            onbellegiSil()
            return .ac(geriYukleme: sonuc, kurtarilan: g)
        case .donulemedi(let h)?:
            return .kurtarilamadi(h)
        }
    }

    // MARK: Açılışta takas

    public enum Sonuc: Equatable, Sendable {
        case yuklendi(guvenlikYedegi: URL?, ayarlar: YedekAyarlari)
        case vazgecildi(YedekHatasi)
    }

    /// Bekleyen bir geri yükleme varsa uygular, yarıda kalmış olanı onarır. Depo açılmadan ve eski
    /// süreç çıktıktan sonra çağrılır. Bekleyen yoksa ya da işaret alındısızsa `nil`: çağıran hiçbir
    /// şey göstermez ve hiçbir ayar yazmaz.
    ///
    /// - Parameter simdikiAyarlar: Şimdiki gizli olmayan ayarlar; güvenlik yedeğine girer, böylece
    ///   güvenlik yedeğine dönen kullanıcı ayarlarını da geri alır.
    public static func bekleyeniUygula(kok: URL, uygulamaSurumu: String,
                                       simdikiAyarlar: YedekAyarlari = YedekAyarlari(),
                                       simdi: Date = Date(), takvim: Calendar = .current) -> Sonuc? {
        bekleyeniUygula(kok: kok, uygulamaSurumu: uygulamaSurumu, simdikiAyarlar: simdikiAyarlar,
                        simdi: simdi, takvim: takvim, adimlar: DosyaAdimlari())
    }

    static func bekleyeniUygula(kok: URL, uygulamaSurumu: String, simdikiAyarlar: YedekAyarlari,
                                simdi: Date, takvim: Calendar, adimlar a: DosyaAdimlari) -> Sonuc? {
        let mURL = isaret(kok: kok), hURL = hazirlik(kok: kok), eURL = eski(kok: kok)

        // 0. Yarım silinmiş çöp klasörleri (N3) ve kökte kalmış damgalar (köke geri taşınan E'nin ya da köke
        //    dönüşen H'nin damgası silinemeden kalmış olabilir; kökte anlamı yoktur, yedeğe de girmez).
        copleriSupur(kok: kok, a)
        damgayiKaldir(kok, hazirlikDamgasi, a)
        damgayiKaldir(kok, eskiDamgasi, a)

        // 1. E var, K yok: yarıda kalan takası geri al.
        if varMi(eURL) && !varMi(kok) {
            do { try a.tasi(eURL, kok) } catch { return .vazgecildi(.yazilamadi) }
            damgayiKaldir(kok, eskiDamgasi, a)
        }

        // 2. İşaret yok. İşaretsiz H ve E yalnız damgalıysa Plaatje'nindir (R3-44, N2): damgalı H işareti silinmiş
        //    bir hazırlıktır, damgalı E'nin içeriği doğrulanmış bir güvenlik yedeğindedir; ikisi de güvenle
        //    silinir. Damgasızlara hiç dokunulmaz (I2).
        guard varMi(mURL) else {
            if varMi(hURL) && damgaliMi(hURL, hazirlikDamgasi) { try? a.klasorSil(hURL) }
            if varMi(eURL) && damgaliMi(eURL, eskiDamgasi) { try? a.klasorSil(eURL) }
            return nil
        }
        // Okunamayan işaret (yarıda kalmış hazırlığın boş işareti dahil) alındı değildir ve E'yi göstermez:
        // yalnız işaret ve gösterdiği hazırlık silinir.
        guard let m = isaretOku(mURL) else {
            isaretVeHazirligiSil(mURL, hURL, a)
            return nil
        }

        let h = varMi(hURL), e = varMi(eURL)

        // 3a. Takas önceki bir açılışta bildirildi, E silinememişti: yalnız temizlik, not yok.
        if m.asama == .eskiSilinecek {
            eskiyiSil(m, mURL: mURL, hURL: hURL, eURL: eURL, a)
            return nil
        }

        // 3. Takas olmuş: alındı var ya da H köke taşınmış ama alındı yazılamamış.
        if m.asama == .takasBitti || (m.asama == .guvenlikAlindi && !h && e) {
            // Alındı, E silinmeden önce yazılır: E silindikten sonra çökülürse `guvenlikAlindi` + H yok +
            // E yok, bayat işaretten ayırt edilemezdi.
            var bitti = m
            if m.asama != .takasBitti {
                bitti.asama = .takasBitti
                try? isaretYaz(bitti, mURL, a)
            }
            eskiyiSil(bitti, mURL: mURL, hURL: hURL, eURL: eURL, a)
            return .yuklendi(guvenlikYedegi: m.guvenlikYedegi.map { URL(fileURLWithPath: $0) }, ayarlar: m.ayarlar)
        }

        // 4. Alındısız ve hazırlıksız: bayat işaret, sessizce silinir; ayar uygulanmaz. E'yi göstermez.
        guard h else {
            isaretVeHazirligiSil(mURL, hURL, a)
            return nil
        }

        // 5. Takas.
        return takas(m, kok: kok, mURL: mURL, hURL: hURL, eURL: eURL, uygulamaSurumu: uygulamaSurumu,
                     simdikiAyarlar: simdikiAyarlar, simdi: simdi, takvim: takvim, a: a)
    }

    private static func takas(_ m: Isaret, kok: URL, mURL: URL, hURL: URL, eURL: URL, uygulamaSurumu: String,
                              simdikiAyarlar: YedekAyarlari, simdi: Date, takvim: Calendar,
                              a: DosyaAdimlari) -> Sonuc {
        // Önce işaret, sonra hazırlık (R3-2). Kök bu yoldan hiç geçmez.
        func vazgec(_ h: YedekHatasi) -> Sonuc {
            isaretVeHazirligiSil(mURL, hURL, a)
            return .vazgecildi(h)
        }

        // Hazırlık, işaretin anlattığı klasör mü? Eksik, fazla ya da değişmiş hazırlık köke taşınmaz.
        let hazirlikTutuyor: Bool = {
            guard let beklenen = m.hazirlikOzeti, let dosyalar = try? klasorDosyalari(hURL) else { return false }
            return hazirlikOzeti(dosyalar) == beklenen
        }()
        guard hazirlikTutuyor else { return vazgec(.hazirlikTutmuyor) }

        var guvenlik: URL?
        var kokTasindi = false
        if varMi(kok) {
            // I2: işaretin göstermediği E kullanıcınındır (elle alınmış bir kopya olabilir): silinmez, yükleme
            // yapılmaz; güvenlik yedeği de gereksizdir.
            // N2: damgasız E de öyledir.
            if varMi(eURL) && !(eskiyiGosterir(m) && damgaliMi(eURL, eskiDamgasi)) {
                return vazgec(.klasorAdiDolu(eURL.lastPathComponent))
            }

            // a. Güvenlik yedeği: yazılır, geri okunur, doğrulanır; işaret `guvenlikAlindi` olur.
            let g: URL
            do throws(YedekHatasi) {
                g = try guvenlikYedegiYaz(kok: kok, uygulamaSurumu: uygulamaSurumu, ayarlar: simdikiAyarlar,
                                          simdi: simdi, takvim: takvim, a: a)
            } catch {
                return vazgec(error == .cokBuyuk ? .cokBuyuk : .yazilamadi)
            }
            guvenlik = g
            var alindi = m
            alindi.asama = .guvenlikAlindi
            alindi.guvenlikYedegi = g.path
            do { try isaretYaz(alindi, mURL, a) } catch { return vazgec(.yazilamadi) }

            // b. K → E. Burada var olan E'yi işaret gösterir (yukarıda denetlendi): bu yüklemenin önceki bir
            //    denemesinden kalmıştır ve içeriği doğrulanmış bir güvenlik yedeğindedir (E yalnız a'dan sonra doğar).
            if varMi(eURL) {
                do { try a.klasorSil(eURL) } catch { return vazgec(.yazilamadi) }
            }
            do { try a.tasi(kok, eURL) } catch { return vazgec(.yazilamadi) }
            kokTasindi = true
            // N2: E'nin damgası. Yazılamazsa takas yapılmaz: E köke geri döner (olmazsa işaret E'yi gösterir;
            // sonraki açılış onu geri taşır, durum 1).
            do { try a.yaz(Data(), eURL.appendingPathComponent(eskiDamgasi)) } catch {
                do { try a.tasi(eURL, kok) } catch { return .vazgecildi(.yazilamadi) }
                damgayiKaldir(kok, eskiDamgasi, a)
                return vazgec(.yazilamadi)
            }
        }

        // c. H → K; olmazsa E → K. O da olmazsa işaret E'yi göstermeyi sürdürür (I2): silinmez; açılış
        //    güvenlik yedeğine döner (R3-39) ya da sonraki açılış E'yi geri taşır (durum 1).
        do { try a.tasi(hURL, kok) } catch {
            if kokTasindi {
                do { try a.tasi(eURL, kok) } catch { return .vazgecildi(.yazilamadi) }
                damgayiKaldir(kok, eskiDamgasi, a)
            }
            return vazgec(.yazilamadi)
        }
        damgayiKaldir(kok, hazirlikDamgasi, a)

        // d. Takas alındısı. Yazılamazsa da sürülür: takas bu açılışta oldu ve E, a'da doğrulandı;
        //    burada çökülürse `guvenlikAlindi` + H yok + E var, durum 3 olarak yine tanınır.
        var bitti = m
        bitti.asama = .takasBitti
        bitti.guvenlikYedegi = guvenlik?.path
        try? isaretYaz(bitti, mURL, a)

        // e. Önce E (güvenlik yedeği a'da doğrulandı), sonra M (I2: E silinemezse M `eskiSilinecek` kalır).
        eskiyiSil(bitti, mURL: mURL, hURL: hURL, eURL: eURL, a)

        // f.
        return .yuklendi(guvenlikYedegi: guvenlik, ayarlar: m.ayarlar)
    }

    /// Kökün `.bozuk-*` dahil tam yedeği `guvenlikKlasoru/Plaatje-once-<yyyy-MM-dd-HHmmss>.plaatje`'ye
    /// atomik yazılır (aynı adda dosya varsa `-2`, `-3` …: hiçbir güvenlik yedeğinin üstüne yazılmaz),
    /// geri okunur, yazılanla bayt bayt karşılaştırılır ve `YedekBicimi.coz` ile çözülüp alınan
    /// dosyalarla karşılaştırılır.
    private static func guvenlikYedegiYaz(kok: URL, uygulamaSurumu: String, ayarlar: YedekAyarlari,
                                          simdi: Date, takvim: Calendar,
                                          a: DosyaAdimlari) throws(YedekHatasi) -> URL {
        let yedek: Yedek
        do { yedek = try YedekAlma.al(kok: kok, ayarlar: ayarlar, uygulamaSurumu: uygulamaSurumu, simdi: simdi) }
        catch { throw .yazilamadi }
        let veri = try YedekBicimi.kodla(yedek)
        let klasor = guvenlikKlasoru(kok: kok)
        do {
            try a.klasorKur(klasor)
            let temel = "Plaatje-once-\(tarihParcasi(simdi, takvim: takvim, saatli: true))"
            var hedef = klasor.appendingPathComponent("\(temel).\(YedekBicimi.uzanti)")
            var n = 2
            while varMi(hedef) {
                hedef = klasor.appendingPathComponent("\(temel)-\(n).\(YedekBicimi.uzanti)")
                n += 1
            }
            try a.yaz(veri, hedef)
            let okunan = try a.oku(hedef)
            guard okunan == veri, try YedekBicimi.coz(okunan).dosyalar == yedek.dosyalar else {
                throw YedekHatasi.yazilamadi
            }
            return hedef
        } catch {
            throw .yazilamadi
        }
    }
}

/// Açılış notu (R3-25): metin ve "Finder'da göster" bağlantısının görünüp görünmeyeceği.
public func geriYuklemeNotu(_ s: GeriYukleme.Sonuc) -> (metin: String, finderdaGoster: Bool) {
    switch s {
    case let .yuklendi(url, _):
        ("Yedek yüklendi. Önceki verin güvenlik yedeği olarak saklandı.", url != nil)
    case let .vazgecildi(h):
        ("Yedek yüklenemedi; verine dokunulmadı. " + yedekNotu(h), false)
    }
}

/// Kurtarma notu (R3-39, R3-25). `donuldu`: Kitaplık'ın üstündeki şerit (metin ve "Finder'da göster").
/// `donulemedi`: boş kitaplık yerine açılan sakin ekran; "Yeniden dene" ve "Finder'da göster" ile.
public func kurtarmaNotu(_ k: GeriYukleme.Kurtarma) -> (baslik: String, metin: String) {
    let acilamadi = "Kitaplık şimdilik açılamadı"
    switch k {
    case .donuldu:
        return ("Verin geri kondu", "Yedek yüklemesi yarıda kalmıştı; seçtiğin yedek yüklenmedi. Yüklemeden önceki "
                + "verin güvenlik yedeğinden geri kondu.")
    case .donulemedi(.yedekYok):
        return (acilamadi, "Bir yedek yüklemesi yarıda kalmış ve veri klasörün yerinde değil. Plaatje boş bir "
                + "kitaplık açmadı ve hiçbir şeyi silmedi; verin, veri klasörünün yanındaki klasörlerde duruyor.")
    case .donulemedi(.dogrulanamadi):
        return (acilamadi, "Veri klasörün yerinde değil ve güvenlik yedeği doğrulanamadı; Plaatje ona güvenmedi. "
                + "Hiçbir şey silinmedi: yedeklerin ve eski verin veri klasörünün yanında duruyor.")
    case .donulemedi(.yazilamadi):
        return (acilamadi, "Veri klasörün yerinde değil ve güvenlik yedeği geri konamadı. Diskte yer olduğundan "
                + "emin olup yeniden dene. Hiçbir şey silinmedi.")
    }
}

/// "Yükle ve yeniden aç" hazırlığı düşünce Veri sekmesindeki satır içi not. Hiçbir şey vaat etmez (N6):
/// önceki bir yükleme hâlâ bekliyorsa (`GeriYukleme.bekleyenVar`) bir sonraki açılışta o yapılır.
public func geriYuklemeHazirlikNotu(_ h: YedekHatasi, oncekiBekliyor: Bool) -> String {
    let not = h == .yazilamadi
        ? "Yedek yüklemeye hazırlanamadı. Diskte yer olduğundan emin olup yeniden dene."
        : yedekNotu(h)
    guard oncekiBekliyor else { return not }
    return not + " Daha önce onayladığın yükleme hâlâ bekliyor; Plaatje bir sonraki açılışta onu yükler."
}

/// Yedek hazırlandı ama yeni süreç açılamadı: yükleme bir sonraki açılışta yapılır.
public let geriYuklemeYenidenAcNotu =
    "Yedek yüklemeye hazır, ama Plaatje kendini yeniden açamadı. Plaatje'yi kapatıp açınca yedek yüklenir."

/// Kitaplık'ın üstündeki açılış şeridi (R3-25): metin, simge ve "Finder'da göster"in açacağı güvenlik
/// yedeği. Güvenlik yedeğine dönüldüyse (`kurtarilan`) o söylenir; yoksa `bekleyeniUygula`'nın sonucu.
/// İkisi de yoksa şerit yok (R3-2: takas alındısı olmadan "yüklendi" denmez).
public func acilisNotu(_ sonuc: GeriYukleme.Sonuc?, kurtarilan: URL?)
    -> (metin: String, simge: String, finderdaGoster: URL?)? {
    if let kurtarilan {
        return (kurtarmaNotu(.donuldu(guvenlikYedegi: kurtarilan)).metin, "arrow.uturn.backward.circle", kurtarilan)
    }
    guard let sonuc else { return nil }
    let not = geriYuklemeNotu(sonuc)
    switch sonuc {
    case let .yuklendi(guvenlik, _): return (not.metin, "checkmark.circle", guvenlik)
    case .vazgecildi: return (not.metin, "exclamationmark.circle", nil)
    }
}

/// Eski süreç beklenen sürede çıkmadı, yükleme bekliyor (R3-41): "Yeniden dene" ve "Yüklemeden vazgeç".
public let eskiSurecBekleniyorNotu = (
    baslik: "Önceki Plaatje kapanıyor…",
    metin: "Seçtiğin yedek, önceki Plaatje tamamen kapanınca yüklenecek. Biraz sonra yeniden dene. "
        + "Yüklemeden vazgeçersen şimdiki kitaplığın olduğu gibi açılır.")

/// "Yüklemeden vazgeç" işareti silemedi: hiçbir şey değişmedi, bekleme ekranı kalır.
public let yuklemedenVazgecilemediNotu = "Bekleyen yükleme kaldırılamadı. Plaatje'yi kapatıp yeniden açmayı dene."
