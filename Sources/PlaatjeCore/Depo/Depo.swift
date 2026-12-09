import Foundation

/// Yol göreli verilir; dosya içeriği asla hata iletisine girmez.
public enum DepoHatasi: Error, Sendable {
    case yazilamadi(String)
    case okunamadi(String)
}

public actor Depo {
    private let kok: URL
    private let fm = FileManager.default

    public init(kok: URL) throws {
        self.kok = kok
        for alt in ["", "metinler", "cozumler", "resimler", "parcalar"] {
            try FileManager.default.createDirectory(
                at: alt.isEmpty ? kok : kok.appendingPathComponent(alt, isDirectory: true),
                withIntermediateDirectories: true)
        }
    }

    // MARK: Kodlayıcılar

    private static func kodlayici() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }

    private static func cozucu() -> JSONDecoder {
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

    /// Bozuk dosyayı `<ad>.bozuk-<zaman>` olarak kenara alır.
    private func kenaraAl(_ url: URL) {
        let hedef = url.deletingLastPathComponent()
            .appendingPathComponent("\(url.lastPathComponent).bozuk-\(Int(Date().timeIntervalSince1970))")
        try? fm.removeItem(at: hedef)
        try? fm.moveItem(at: url, to: hedef)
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
            kenaraAl(url)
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

    public func metinler() -> [Metin] {
        let klasor = kok.appendingPathComponent("metinler")
        let adlar = (try? fm.contentsOfDirectory(atPath: klasor.path)) ?? []
        return adlar.filter { $0.hasSuffix(".json") }
            .compactMap { oku(Metin.self, klasor.appendingPathComponent($0)) }
            .sorted { $0.eklenme > $1.eklenme }
    }

    public func kaydet(_ metin: Metin) throws { try yaz(metin, metinURL(metin.id)) }

    public func sil(metin: UUID) throws {
        let klasor = kok.appendingPathComponent("cozumler")
        var hedefler = [metinURL(metin)]
        for ad in (try? fm.contentsOfDirectory(atPath: klasor.path)) ?? []
        where ad.hasPrefix("\(metin.uuidString)-") {
            hedefler.append(klasor.appendingPathComponent(ad))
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

    private func hamOku(_ url: URL) -> Data? {
        guard let veri = try? hamOkuAtar(url) else { return nil }
        if (try? JSONSerialization.jsonObject(with: veri, options: [.fragmentsAllowed])) == nil {
            kenaraAl(url)
            return nil
        }
        return veri
    }

    public func cozum(metin: UUID, sayfa: Int) -> Data? { hamOku(cozumURL(metin, sayfa)) }

    public func cozumKaydet(_ veri: Data, metin: UUID, sayfa: Int) throws {
        try yaz(veri, cozumURL(metin, sayfa))
    }

    public func kuyruk() -> Data? { hamOku(kok.appendingPathComponent("kuyruk.json")) }

    public func kuyrukKaydet(_ veri: Data) throws { try yaz(veri, kok.appendingPathComponent("kuyruk.json")) }

    // MARK: SVG

    public func svgYaz(_ svg: String, ad: String, klasor: String = "resimler") throws -> String {
        let yol = "\(klasor)/\(ad).svg"
        let url = kok.appendingPathComponent(yol)
        do { try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true) }
        catch { throw DepoHatasi.yazilamadi(klasor) }
        try yaz(Data(svg.utf8), url)
        return yol
    }

    public func svgOku(_ goreliYol: String) -> String? {
        guard !goreliYol.split(separator: "/").contains(".."),
              let veri = try? Data(contentsOf: kok.appendingPathComponent(goreliYol)) else { return nil }
        return String(data: veri, encoding: .utf8)
    }
}
