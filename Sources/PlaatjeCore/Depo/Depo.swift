import Foundation

/// Yol göreli verilir; dosya içeriği asla hata iletisine girmez.
public enum DepoHatasi: Error, Sendable {
    case yazilamadi(String)
    case okunamadi(String)
    /// `svgYaz(klasorOlustur: false)`: hedef klasör yok; hiçbir şey yazılmadı (R4-27).
    case klasorYok(String)
}

/// Öğrenme verisinin düz dosyaları (K10) ve hikâye defteri (Plan 4, K4).
public enum DepoDosyasi: String, Sendable {
    case ogrenme = "ogrenme.json", tarama = "tarama.json", aksam = "aksam.json", ceviriler = "ceviriler.json"
    case hikaye = "hikaye.json"
}

public actor Depo {
    private let kok: URL
    private let fm = FileManager.default

    public init(kok: URL) throws {
        self.kok = kok
        for alt in ["", "metinler", "cozumler", "resimler", "parcalar", "kolay"] {
            try FileManager.default.createDirectory(
                at: alt.isEmpty ? kok : kok.appendingPathComponent(alt, isDirectory: true),
                withIntermediateDirectories: true)
        }
    }

    // MARK: Kodlayıcılar

    /// `.iso8601` tarih, `.sortedKeys`: Depo'nun yazdığı her JSON dosyası bu biçimdedir.
    static func kodlayici() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }

    static func cozucu() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    // MARK: Düşük düzey

    private func goreli(_ url: URL) -> String {
        let k = kok.standardizedFileURL.path, p = url.standardizedFileURL.path
        return p.hasPrefix(k + "/") ? String(p.dropFirst(k.count + 1)) : url.lastPathComponent
    }

    private func yaz(_ veri: Data, _ url: URL) throws {
        do { try veri.write(to: url, options: .atomic) }
        catch { throw DepoHatasi.yazilamadi(goreli(url)) }
    }

    /// Boş bir `<ad>.bozuk-<zaman>` yolu. Aynı saniyedeki önceki yedeğin üstüne yazılmaz:
    /// ad `-2`, `-3` … ile ayrılır.
    private func yedekYolu(_ url: URL) -> URL {
        let temel = "\(url.lastPathComponent).bozuk-\(Int(Date().timeIntervalSince1970))"
        let klasor = url.deletingLastPathComponent()
        var hedef = klasor.appendingPathComponent(temel)
        var n = 2
        while fm.fileExists(atPath: hedef.path) {
            hedef = klasor.appendingPathComponent("\(temel)-\(n)")
            n += 1
        }
        return hedef
    }

    /// Bozuk dosyayı `<ad>.bozuk-<zaman>` olarak kenara alır. Dosya yoksa bir şey yapmaz.
    /// Taşınamazsa fırlatır: çağıran, yedeği alınmamış dosyanın üstüne yazmasın.
    private func kenaraAl(_ url: URL) throws {
        guard fm.fileExists(atPath: url.path) else { return }
        do { try fm.moveItem(at: url, to: yedekYolu(url)) }
        catch { throw DepoHatasi.yazilamadi(goreli(url)) }
    }

    /// Yok -> nil; var ama okunamıyor -> fırlatır; bozuk -> kenara alır, nil.
    private func hamOkuAtar(_ url: URL) throws -> Data? {
        guard fm.fileExists(atPath: url.path) else { return nil }
        do { return try Data(contentsOf: url) }
        catch { throw DepoHatasi.okunamadi(goreli(url)) }
    }

    private func okuAtar<T: Decodable>(_ tur: T.Type, _ url: URL) throws -> T? {
        guard let veri = try hamOkuAtar(url) else { return nil }
        do {
            return try Self.cozucu().decode(T.self, from: veri)
        } catch {
            try kenaraAl(url)
            return nil
        }
    }

    private func oku<T: Decodable>(_ tur: T.Type, _ url: URL) -> T? {
        (try? okuAtar(tur, url)) ?? nil
    }

    private func yaz<T: Encodable>(_ deger: T, _ url: URL) throws {
        let veri: Data
        do { veri = try Self.kodlayici().encode(deger) }
        catch { throw DepoHatasi.yazilamadi(goreli(url)) }
        try yaz(veri, url)
    }

    // MARK: Metinler

    private func metinURL(_ id: UUID) -> URL {
        kok.appendingPathComponent("metinler/\(id.uuidString).json")
    }

    private func konumURL(_ id: UUID) -> URL {
        kok.appendingPathComponent("konumlar/\(id.uuidString).json")
    }

    /// Metinler, en yeni önce. Konum kaydı olan metne kaydın `sonSayfa`'sı (sayfa aralığına kırpılmış)
    /// ve `kolayGorunum`'u uygulanır (R4-19).
    public func metinler() -> [Metin] {
        let klasor = kok.appendingPathComponent("metinler")
        let adlar = (try? fm.contentsOfDirectory(atPath: klasor.path)) ?? []
        return adlar.filter { $0.hasSuffix(".json") }
            .compactMap { oku(Metin.self, klasor.appendingPathComponent($0)) }
            .map { m in
                guard let k = oku(MetinKonumu.self, konumURL(m.id)) else { return m }
                var m = m
                m.sonSayfa = min(max(k.sonSayfa, 0), max(m.sayfalar.count - 1, 0))
                m.kolayGorunum = k.kolayGorunum
                return m
            }
            .sorted { $0.eklenme > $1.eklenme }
    }

    public func kaydet(_ metin: Metin) throws { try yaz(metin, metinURL(metin.id)) }

    /// Okuma konumunu atomik olarak `konumlar/<UUID>.json`'a yazar; metnin dosyasına dokunmaz (R4-19).
    public func konumKaydet(_ k: MetinKonumu, metin: UUID) throws {
        let url = konumURL(metin)
        do {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        } catch {
            throw DepoHatasi.yazilamadi(goreli(url))
        }
        try yaz(k, url)
    }

    /// Metni, konum kaydını, sayfa çözümlerini ve kolay sayfalarını siler.
    public func sil(metin: UUID) throws {
        var hedefler = [metinURL(metin), konumURL(metin)]
        for alt in ["cozumler", "kolay"] {
            let klasor = kok.appendingPathComponent(alt)
            for ad in (try? fm.contentsOfDirectory(atPath: klasor.path)) ?? []
            where ad.hasPrefix("\(metin.uuidString)-") {
                hedefler.append(klasor.appendingPathComponent(ad))
            }
        }
        for url in hedefler where fm.fileExists(atPath: url.path) {
            do { try fm.removeItem(at: url) }
            catch { throw DepoHatasi.yazilamadi(goreli(url)) }
        }
    }

    // MARK: Kelimeler

    private var kelimelerURL: URL { kok.appendingPathComponent("kelimeler.json") }

    public func kelimeler() -> [KelimeAnahtari: KelimeKaydi] {
        let dizi = oku([KelimeKaydi].self, kelimelerURL) ?? []
        return Dictionary(dizi.map { ($0.id, $0) }, uniquingKeysWith: { _, son in son })
    }

    public func kelime(_ anahtar: KelimeAnahtari) -> KelimeKaydi? { kelimeler()[anahtar] }

    /// `kelimeler()` gibi; ama var olup okunamayan, geçersiz ya da biçimi yanlış dosyada fırlatır ve
    /// dosyaya dokunmaz (kenara almaz). Açılış bunu kullanır: eksik bir listeyle kalıcı bir şey (ör.
    /// Plan 1 geçişi) yazılmasın (R2-31). Dosya yoksa boş.
    public func kelimelerAtar() throws -> [KelimeAnahtari: KelimeKaydi] {
        guard let veri = try hamOkuAtar(kelimelerURL) else { return [:] }
        let dizi: [KelimeKaydi]
        do { dizi = try Self.cozucu().decode([KelimeKaydi].self, from: veri) }
        catch { throw DepoHatasi.okunamadi(goreli(kelimelerURL)) }
        return Dictionary(dizi.map { ($0.id, $0) }, uniquingKeysWith: { _, son in son })
    }

    public func kaydet(_ kayit: KelimeKaydi) throws {
        // Okunamayan var olan dosyanın üstüne asla yazılmaz.
        let dizi0 = try okuAtar([KelimeKaydi].self, kelimelerURL) ?? []
        var tum = Dictionary(dizi0.map { ($0.id, $0) }, uniquingKeysWith: { _, son in son })
        tum[kayit.id] = kayit
        let dizi = tum.values.sorted { $0.id.description < $1.id.description }
        try yaz(dizi, kelimelerURL)
    }

    /// Aktör içinde atomik oku-değiştir-yaz. Kapanış kaydı nil yaparsa silinir;
    /// değiştirmezse hiçbir şey yazılmaz. Okunamayan var olan dosyaya yazılmaz.
    @discardableResult
    public func guncelle(_ anahtar: KelimeAnahtari,
                         _ degistir: @Sendable (inout KelimeKaydi?) throws -> Void) throws -> KelimeKaydi? {
        let dizi0 = try okuAtar([KelimeKaydi].self, kelimelerURL) ?? []
        var tum = Dictionary(dizi0.map { ($0.id, $0) }, uniquingKeysWith: { _, son in son })
        let once = tum[anahtar]
        var kayit = once
        try degistir(&kayit)
        guard kayit != once else { return once }
        if let kayit, kayit.id != anahtar { throw DepoHatasi.yazilamadi("kelimeler.json") }
        tum[anahtar] = kayit
        try yaz(tum.values.sorted { $0.id.description < $1.id.description }, kelimelerURL)
        return kayit
    }

    /// Tek aktör çağrısında: henüz var olmayan bir dosya adı seçer, SVG'yi yazar,
    /// çizimi kayda ekler (kayıt yoksa `yeni()` ile başlar), kaydeder ve yolu döndürür.
    /// Kayıt yazılamazsa SVG geri alınır.
    public func cizimEkle(_ anahtar: KelimeAnahtari, svg: String, klasor: String = "resimler",
                          olustur: @Sendable (String) -> CizimKaydi,
                          yeni: @Sendable () -> KelimeKaydi) throws -> String {
        let dizi0 = try okuAtar([KelimeKaydi].self, kelimelerURL) ?? []
        var tum = Dictionary(dizi0.map { ($0.id, $0) }, uniquingKeysWith: { _, son in son })
        let temel = "\(guvenliDosyaAdi(anahtar.lemma))-\(anahtar.anlamNo)"
        let kullanilan = Set(tum[anahtar]?.cizimler.map(\.dosya) ?? [])
        var n = 1
        var yol: String
        repeat {
            yol = "\(klasor)/\(temel)-\(n).svg"
            n += 1
        } while kullanilan.contains(yol) || fm.fileExists(atPath: kok.appendingPathComponent(yol).path)
        let ad = String(yol.dropFirst(klasor.count + 1).dropLast(4))
        var kayit = tum[anahtar] ?? yeni()
        guard kayit.id == anahtar else { throw DepoHatasi.yazilamadi("kelimeler.json") }
        let yazilan = try svgYaz(svg, ad: ad, klasor: klasor)
        kayit.cizimler.append(olustur(yazilan))
        tum[anahtar] = kayit
        do {
            try yaz(tum.values.sorted { $0.id.description < $1.id.description }, kelimelerURL)
        } catch {
            try? fm.removeItem(at: kok.appendingPathComponent(yazilan))
            throw error
        }
        return yazilan
    }

    // MARK: Çözümler ve kuyruk (ham veri)

    private func cozumURL(_ metin: UUID, _ sayfa: Int) -> URL {
        kok.appendingPathComponent("cozumler/\(metin.uuidString)-\(sayfa).json")
    }

    /// Yok -> nil; var ama okunamıyor -> fırlatır; geçersiz JSON -> kenara alır, nil.
    private func hamJSONAtar(_ url: URL) throws -> Data? {
        guard let veri = try hamOkuAtar(url) else { return nil }
        if (try? JSONSerialization.jsonObject(with: veri, options: [.fragmentsAllowed])) == nil {
            try kenaraAl(url)
            return nil
        }
        return veri
    }

    private func hamOku(_ url: URL) -> Data? { (try? hamJSONAtar(url)) ?? nil }

    public func cozum(metin: UUID, sayfa: Int) -> Data? { hamOku(cozumURL(metin, sayfa)) }

    public func cozumKaydet(_ veri: Data, metin: UUID, sayfa: Int) throws {
        try yaz(veri, cozumURL(metin, sayfa))
    }

    // MARK: Kolay sayfalar (ham veri)

    private func kolayURL(_ metin: UUID, _ sayfa: Int) -> URL {
        kok.appendingPathComponent("kolay/\(metin.uuidString)-\(sayfa).json")
    }

    /// Yok ya da okunamıyor -> nil; geçersiz JSON -> kenara alınır, nil.
    public func kolay(metin: UUID, sayfa: Int) -> Data? { hamOku(kolayURL(metin, sayfa)) }

    public func kolayKaydet(_ veri: Data, metin: UUID, sayfa: Int) throws {
        try yaz(veri, kolayURL(metin, sayfa))
    }

    public func kuyruk() -> Data? { hamOku(kok.appendingPathComponent("kuyruk.json")) }

    public func kuyrukKaydet(_ veri: Data) throws { try yaz(veri, kok.appendingPathComponent("kuyruk.json")) }

    // MARK: Öğrenme dosyaları (ham veri)

    private func url(_ d: DepoDosyasi) -> URL { kok.appendingPathComponent(d.rawValue) }

    /// Yok ya da okunamıyor -> nil; geçersiz JSON -> kenara alınır, nil.
    public func dosya(_ d: DepoDosyasi) -> Data? { hamOku(url(d)) }

    /// `dosya(_:)` gibi; ama var olup okunamayan dosyada fırlatır (çağıran üstüne yazmasın).
    func dosyaOkuAtar(_ d: DepoDosyasi) throws -> Data? { try hamJSONAtar(url(d)) }

    /// Atomik yazma.
    public func dosyaKaydet(_ veri: Data, _ d: DepoDosyasi) throws { try yaz(veri, url(d)) }

    /// Geçerli JSON ama biçimi yanlış dosyayı `.bozuk-<zaman>` olarak kenara alır (R2-25).
    /// Dosya yoksa bir şey yapmaz; taşınamazsa fırlatır.
    public func kenaraAl(_ d: DepoDosyasi) throws { try kenaraAl(url(d)) }

    /// Dosyanın `.bozuk-<zaman>` **kopyasını** alır; asıl dosya yerinde kalır. Aynı içerikli bir
    /// yedek zaten varsa yenisi alınmaz (her açılışta yedek birikmesin). Dosya yoksa bir şey
    /// yapmaz; kopya alınamazsa fırlatır.
    public func yedekle(_ d: DepoDosyasi) throws {
        let kaynak = url(d)
        guard let veri = try hamOkuAtar(kaynak) else { return }
        let onek = "\(d.rawValue).bozuk-"
        for ad in (try? fm.contentsOfDirectory(atPath: kok.path)) ?? [] where ad.hasPrefix(onek) {
            if (try? Data(contentsOf: kok.appendingPathComponent(ad))) == veri { return }
        }
        try yaz(veri, yedekYolu(kaynak))
    }

    // MARK: Yedek

    /// `klasorDosyalari(kok)`, aktörün içinde: Depo yazmalarıyla tutarlı bir anlık görüntü (R3-3).
    public func yedekDosyalari() throws -> [YedekDosyasi] { try klasorDosyalari(kok) }

    // MARK: SVG

    /// `klasorOlustur: false` (hikâye kareleri, R4-27): klasör yaratılmaz; yoksa `klasorYok` fırlatılır ve
    /// hiçbir şey yazılmaz. Denetim ve yazım aynı aktör adımındadır: araya bir `klasorSil` giremez, böylece
    /// silinmiş bir hikâye klasörü geç gelen bir kareyle yeniden doğmaz.
    public func svgYaz(_ svg: String, ad: String, klasor: String = "resimler", klasorOlustur: Bool = true) throws -> String {
        let yol = "\(klasor)/\(ad).svg"
        let url = kok.appendingPathComponent(yol)
        let dizin = url.deletingLastPathComponent()
        if klasorOlustur {
            do { try fm.createDirectory(at: dizin, withIntermediateDirectories: true) }
            catch { throw DepoHatasi.yazilamadi(klasor) }
        } else {
            var dizinMi: ObjCBool = false
            guard fm.fileExists(atPath: dizin.path, isDirectory: &dizinMi), dizinMi.boolValue
            else { throw DepoHatasi.klasorYok(klasor) }
        }
        try yaz(Data(svg.utf8), url)
        return yol
    }

    /// `hikayeler/` altındaki bir klasörün URL'si. Başka yol, `hikayeler`'in kendisi, `..` ya da `.` bileşeni
    /// `yazilamadi` fırlatır.
    private func hikayeAltKlasoru(_ goreli: String) throws -> URL {
        let bilesenler = goreli.split(separator: "/", omittingEmptySubsequences: false)
        guard goreli.hasPrefix("hikayeler/"), bilesenler.count >= 2,
              bilesenler.dropFirst().allSatisfy({ !$0.isEmpty && $0 != ".." && $0 != "." })
        else { throw DepoHatasi.yazilamadi(goreli) }
        return kok.appendingPathComponent(goreli, isDirectory: true)
    }

    /// Bir hikâyenin kare klasörünü (`hikayeler/<id>`) yaratır; varsa bir şey yapmaz. Yalnız `hikayeler/`
    /// altındaki bir klasör yaratılabilir (`klasorSil` ile aynı kural).
    public func klasorYarat(_ goreli: String) throws {
        let url = try hikayeAltKlasoru(goreli)
        do { try fm.createDirectory(at: url, withIntermediateDirectories: true) }
        catch { throw DepoHatasi.yazilamadi(goreli) }
    }

    /// Bir hikâyenin kare klasörünü (`hikayeler/<id>`) siler. Yalnız `hikayeler/` altındaki bir klasör
    /// silinebilir: başka yol, `hikayeler`'in kendisi, `..` ya da `.` bileşeni `yazilamadi` fırlatır.
    /// Klasör yoksa bir şey yapmaz.
    public func klasorSil(_ goreli: String) throws {
        let url = try hikayeAltKlasoru(goreli)
        guard fm.fileExists(atPath: url.path) else { return }
        do { try fm.removeItem(at: url) }
        catch { throw DepoHatasi.yazilamadi(goreli) }
    }

    public func svgOku(_ goreliYol: String) -> String? {
        guard !goreliYol.split(separator: "/").contains(".."),
              let veri = try? Data(contentsOf: kok.appendingPathComponent(goreliYol)) else { return nil }
        return String(data: veri, encoding: .utf8)
    }
}
