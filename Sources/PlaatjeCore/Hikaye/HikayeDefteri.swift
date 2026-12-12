import Foundation

public enum HikayeDefteriHatasi: Error, Equatable, Sendable {
    /// `yukle` bitmeden ya da başarısız olduktan sonra değiştirme denendi; hiçbir şey yazılmadı.
    case yuklenmedi
    /// `hikaye.json` bu sürümün tanımadığı yeni bir biçimde (`surum`).
    case yeniSurum(Int)
    /// Okunmamış bir hikâye bekliyor: üstüne yenisi yazılmaz (K1 kural 2).
    case bekleyenVar
    /// Başka bir `olustur` Sonnet'i bekliyor (R4-5): ikinci bir hikâye istenmez.
    case olusturuluyor
}

/// Yalnız sürüm alanı: biçimi bilinmeyen yeni bir dosya da önce sürümüyle tanınır.
private struct HikayeSurumBasligi: Decodable { var surum: Int? }

/// Hikâye verisinin tek sahibi (K4, R4-4); `OgrenmeDefteri`'nin güvenlik düzenindedir.
/// - Yükleme kapısı: `yukle` başarıyla bitmeden hiçbir değişiklik yazılmaz (`yuklenmedi`), `karar` beklet der.
/// - Her değişiklik bir FIFO kilidi altında tek `degistir`'den geçer: aktörün askıya alınma noktalarına
///   rağmen değişiklikler birbirine karışmaz (kayıp güncelleme yok).
/// - Dosya `dosyaOkuAtar` ile okunur: var olup okunamayan dosyada defter kapalı kalır, dosyaya dokunulmaz.
/// - Başarısız denemeler yalnız bellekte durur; yeniden açılış sayacı sıfırlar (K1 kural 4).
public actor HikayeDefteri {
    let depo: Depo
    let saat: @Sendable () -> Date
    let takvim: Calendar

    private(set) var veri = HikayeDosyasi()
    private(set) var yuklendi = false
    private var basarisizlikAnlari: [Date] = []
    /// `olustur`'un bileti (R4-5): ön denetimle aynı kilit bölümünde alınır, `olustur` bitince (başarı, hata
    /// ya da iptal) bırakılır. Biri Sonnet'i beklerken ikinci bir çağrı ağa çıkmaz.
    private var olusturuluyor = false

    private var mesgul = false
    private var bekleyenler: [CheckedContinuation<Void, Never>] = []

    public init(depo: Depo, saat: @escaping @Sendable () -> Date = Date.init, takvim: Calendar = .current) {
        self.depo = depo
        self.saat = saat
        self.takvim = takvim
    }

    // MARK: Sıra

    private func kilitAl() async {
        guard mesgul else {
            mesgul = true
            return
        }
        await withCheckedContinuation { bekleyenler.append($0) }
    }

    private func kilitBirak() {
        if bekleyenler.isEmpty { mesgul = false } else { bekleyenler.removeFirst().resume() }
    }

    /// Bütün değişikliklerin tek kapısı. Kilit altında dosyanın kopyasını `govde` ile değiştirir;
    /// değiştiyse `hikaye.json`'u atomik yazar, sonra belleğe işler (bellek her an diskte olanı yansıtır).
    /// `govde` `await` etmez, `degistir`/`yukle` çağırmaz; fırlatırsa hiçbir şey yazılmaz.
    @discardableResult
    func degistir<T>(_ govde: (inout HikayeDosyasi) throws -> T) async throws -> T {
        await kilitAl()
        defer { kilitBirak() }
        guard yuklendi else { throw HikayeDefteriHatasi.yuklenmedi }
        var yeni = veri
        let sonuc = try govde(&yeni)
        if yeni != veri {
            try await yaz(yeni)
            veri = yeni
        }
        return sonuc
    }

    // MARK: Yükleme

    /// `hikaye.json`'u okur; defter açıldıysa `true`.
    /// - Yok ya da geçersiz JSON (Depo kenara alır): boş, açık.
    /// - Var olup okunamıyor: kapalı; dosyaya dokunulmaz.
    /// - Daha yeni `surum`: kopyası (`.bozuk-<zaman>`) alınır, kapalı; asıl dosyaya dokunulmaz.
    /// - Geçerli JSON ama biçimi yanlış: `.bozuk-<zaman>` olarak kenara alınır, boş, açık. Kenara
    ///   alınamazsa kapalı kalır: yedeği alınmamış dosyanın üstüne yazılmaz (`OgrenmeDefteri` gibi).
    public func yukle() async -> Bool {
        await kilitAl()
        defer { kilitBirak() }
        yuklendi = false
        veri = HikayeDosyasi()

        let ham: Data?
        do { ham = try await depo.dosyaOkuAtar(.hikaye) } catch { return false }
        if let ham {
            if let surum = (try? Depo.cozucu().decode(HikayeSurumBasligi.self, from: ham))?.surum,
               surum > HikayeDosyasi.surum {
                try? await depo.yedekle(.hikaye)
                return false
            }
            if let dosya = try? Depo.cozucu().decode(HikayeDosyasi.self, from: ham) {
                veri = dosya
            } else {
                do { try await depo.kenaraAl(.hikaye) } catch { return false }
            }
        }
        yuklendi = true
        return true
    }

    // MARK: Okuma

    public func acikMi() -> Bool { yuklendi }

    public func dosya() -> HikayeDosyasi { veri }

    /// Bu açılıştaki başarısız hikâye denemeleri (yalnız bellekte).
    public func basarisizlar() -> [Date] { basarisizlikAnlari }

    public func basarisizlikEkle() { basarisizlikAnlari.append(saat()) }

    /// K1: defter açık değilse `.bekle(.yuklenmedi)` (kural 0); açıksa `hikayeKarari` kendi dosyası,
    /// başarısızlıkları ve saatiyle. Hiçbir şey yazmaz.
    public func karar(secim: HikayeSecimi?, ayarlarTamam: Bool, kareHakki: Int, araligiAtla: Bool) -> HikayeKarari {
        guard yuklendi else { return .bekle(.yuklenmedi) }
        return hikayeKarari(dosya: veri, secim: secim, ayarlarTamam: ayarlarTamam, kareHakki: kareHakki,
                            basarisizlar: basarisizlikAnlari, araligiAtla: araligiAtla, simdi: saat(),
                            takvim: takvim)
    }

    /// Geçerli hikâyenin diskte var olan kareleri: numara → göreli yol.
    public func hazirKareler() async -> [Int: String] {
        guard let h = veri.gecerli else { return [:] }
        var sonuc: [Int: String] = [:]
        for no in 1...HikayeKurali.kareSayisi {
            let yol = hikayeKaresiYolu(hikaye: h.id, no: no)
            if await depo.svgOku(yol) != nil { sonuc[no] = yol }
        }
        return sonuc
    }

    /// Geçerli hikâyenin kendiliğinden istenecek kare işleri, `no` sırasıyla (R4-13): çizilemeyenler atlanır;
    /// onları yalnız "Yeniden dene" ister. Hikâye yoksa boş.
    public func kareIsleri() -> [CizimIsi] {
        guard let h = veri.gecerli else { return [] }
        return (1...HikayeKurali.kareSayisi)
            .filter { !h.cizilemeyenler.contains($0) }
            .map { .kare(kareIsi(h, no: $0)) }
    }

    // MARK: Değişiklikler

    /// Yeni hikâyeyi geçerli yapar. Okunmamış bir hikâye varsa `.bekleyenVar` (hiçbir şey yazılmaz).
    /// Eski geçerli iz olarak geçmişe girer (en çok `enCokIz`, en eski atılır). `hikaye.json` yazıldıktan
    /// sonra eskinin kare klasörü silinir; bu silmenin hatası yutulur (sahipsiz klasör zararsızdır, K4).
    public func yerlestir(_ h: Hikaye) async throws {
        let eski: UUID? = try await degistir { d in
            if let g = d.gecerli, g.okundu == nil { throw HikayeDefteriHatasi.bekleyenVar }
            guard let g = d.gecerli else {
                d.gecerli = h
                return nil
            }
            d.gecmis.append(HikayeIzi(gun: g.gun, kelimeler: g.kelimeler))
            if d.gecmis.count > HikayeKurali.enCokIz { d.gecmis.removeFirst(d.gecmis.count - HikayeKurali.enCokIz) }
            d.gecerli = h
            return g.id
        }
        if let eski, eski != h.id { try? await depo.klasorSil(hikayeKlasoru(eski)) }
    }

    /// Geçerli hikâye ilk kez okundu: `okundu` bir kez yazılır, sonraki çağrılar ilk tarihi korur.
    public func okunduIsaretle() async throws {
        let simdi = saat()
        try await degistir { d in
            guard d.gecerli != nil, d.gecerli?.okundu == nil else { return }
            d.gecerli?.okundu = simdi
        }
    }

    /// Kuyruk bu kareyi çizemedi (R4-13): numara kalıcı olarak işaretlenir. Kimlik geçerliyle tutmazsa etkisiz.
    public func kareCizilemedi(_ no: Int, hikaye: UUID) async throws {
        try await degistir { d in
            guard d.gecerli?.id == hikaye, (1...HikayeKurali.kareSayisi).contains(no) else { return }
            d.gecerli?.cizilemeyenler.insert(no)
        }
    }

    /// "Yeniden dene": işaret kalkar, kare yeniden istenebilir. Kimlik geçerliyle tutmazsa etkisiz.
    public func kareyiYenidenAc(_ no: Int, hikaye: UUID) async throws {
        try await degistir { d in
            guard d.gecerli?.id == hikaye else { return }
            d.gecerli?.cizilemeyenler.remove(no)
        }
    }

    // MARK: Ağ

    /// Hikâyeyi Sonnet'e yazdırır ve yerleştirir (K1, K5).
    /// 1. Kilit altında ön denetim: defter kapalıysa `.yuklenmedi`, okunmamış hikâye varsa `.bekleyenVar`,
    ///    başka bir `olustur` sürüyorsa `.olusturuluyor`. Bunlar başarısızlık sayılmaz ve ağa çıkılmaz.
    ///    Geçerse bilet aynı kilit bölümünde alınır (R4-5).
    /// 2. Sonnet kilit dışında çağrılır. Hata başarısızlık sayılır (iptal sayılmaz) ve yeniden fırlatılır;
    ///    hiçbir şey yazılmaz.
    /// 3. `yerlestir`: `.bekleyenVar` başarısızlık sayılmaz; diğer (disk) hataları sayılır (R4-4e).
    public func olustur(_ secim: HikayeSecimi, gonderici: MesajGonderici) async throws -> Hikaye {
        await kilitAl()
        let engel: HikayeDefteriHatasi?
        if !yuklendi { engel = .yuklenmedi }
        else if let g = veri.gecerli, g.okundu == nil { engel = .bekleyenVar }
        else if olusturuluyor { engel = .olusturuluyor }
        else { engel = nil; olusturuluyor = true }
        kilitBirak()
        if let engel { throw engel }
        defer { olusturuluyor = false }

        let taslak: HikayeTaslagi
        do {
            taslak = try await HikayeIstemi.getir(secim: secim, gonderici: gonderici)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            basarisizlikEkle()
            throw error
        }

        let simdi = saat()
        let hikaye = Hikaye(
            id: UUID(), gun: Zamanlayici.gun(simdi, takvim: takvim), olusturma: simdi,
            baslik: taslak.baslik, baslikTr: taslak.baslikTr, kareler: taslak.kareler,
            kelimeler: taslak.kullanilan.map { secim.kelimeler[$0 - 1].anahtar }, pencere: secim.pencere)
        do {
            try await yerlestir(hikaye)
        } catch HikayeDefteriHatasi.bekleyenVar {
            throw HikayeDefteriHatasi.bekleyenVar
        } catch {
            basarisizlikEkle()
            throw error
        }
        return hikaye
    }

    /// Geçerli hikâyenin altyazılarını tek Haiku çağrısıyla çözer (K6). Hikâye yoksa ya da çözümü varsa
    /// ağa çıkılmaz. Çözüm yalnız geçerli hikâye hâlâ aynıysa yazılır; hata yeniden fırlatılır, hikâye bozulmaz.
    public func altyazilariCoz(gonderici: MesajGonderici) async throws {
        guard let h = veri.gecerli, h.altyaziCozumu == nil else { return }
        let cozum = try await Cozumleme.coz(belirtecler: belirtecle(altyaziMetni(h)), gonderici: gonderici)
        try await degistir { d in
            guard d.gecerli?.id == h.id, d.gecerli?.altyaziCozumu == nil else { return }
            d.gecerli?.altyaziCozumu = cozum
        }
    }

    // MARK: Dosya

    private func yaz(_ dosya: HikayeDosyasi) async throws {
        let ham: Data
        do { ham = try Depo.kodlayici().encode(dosya) }
        catch { throw DepoHatasi.yazilamadi(DepoDosyasi.hikaye.rawValue) }
        try await depo.dosyaKaydet(ham, .hikaye)
    }
}
