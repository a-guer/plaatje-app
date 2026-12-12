import Foundation

/// Cümle çevirilerinin kalıcı önbelleği ve istek aktörü. Çeviri yalnız istenince yapılır.
public actor CeviriDefteri {
    public static let enFazlaKayit = 5000

    private struct Kayit: Codable {
        var cumle: String
        var ceviri: String
        var tarih: Date
    }
    private struct Dosya: Codable {
        var surum = 1
        var kayitlar: [String: Kayit] = [:]
    }

    private let depo: Depo
    private let gonderici: @Sendable () -> MesajGonderici?
    private let saat: @Sendable () -> Date
    /// Uçuştaki işler: aynı cümle için ikinci çağrı var olan işi bekler (`KolayServisi` düzeni).
    private var isler: [String: Task<String, Error>] = [:]

    public init(depo: Depo, gonderici: @escaping @Sendable () -> MesajGonderici?,
                saat: @escaping @Sendable () -> Date = Date.init) {
        self.depo = depo
        self.gonderici = gonderici
        self.saat = saat
    }

    /// Önbellekteki çeviri; ağa gitmez. Dosya okunamıyorsa nil.
    public func onbellekte(_ cumle: String) async -> String? {
        do {
            return try await oku().kayitlar[cumleAnahtari(cumle)]?.ceviri
        } catch {
            NSLog("Plaatje: çeviri önbelleği okunamadı")
            return nil
        }
    }

    /// Önbellek → istek → kayıt. Hatalar `YZHatasi` ya da `CancellationError`.
    public func cevir(_ cumle: String, baglam: String) async throws -> String {
        let anahtar = cumleAnahtari(cumle)
        if let mevcut = isler[anahtar] { return try await mevcut.value }
        let is_ = Task { [self] in
            defer { isler[anahtar] = nil }
            return try await cevirYap(cumle, baglam: baglam, anahtar: anahtar)
        }
        isler[anahtar] = is_
        return try await is_.value
    }

    private func cevirYap(_ cumle: String, baglam: String, anahtar: String) async throws -> String {
        if let c = await onbellekte(cumle) { return c }
        guard let g = gonderici() else { throw YZHatasi.ayarYok }
        let yanit = try await g.gonder(CeviriIstemi.istek(cumle: cumle, baglam: baglam))
        let ceviri = try CeviriIstemi.ayristir(yanit.metin)
        await kaydet(cumle: cumle, ceviri: ceviri, anahtar: anahtar)
        return ceviri
    }

    /// Yok → boş dosya; var ama okunamıyor ya da sürümü yeni → fırlatır; geçerli ama biçimi yanlış → kenara alınır, boş.
    private func oku() async throws -> Dosya {
        guard let veri = try await depo.dosyaOkuAtar(.ceviriler) else { return Dosya() }
        let cozucu = JSONDecoder()
        cozucu.dateDecodingStrategy = .iso8601
        if let d = try? cozucu.decode(Dosya.self, from: veri) {
            // Daha yeni sürümlü dosya okunamıyor sayılır: üstüne yazılmaz.
            guard d.surum == 1 else { throw YZHatasi.bicim }
            return d
        }
        try await depo.kenaraAl(.ceviriler)
        return Dosya()
    }

    /// Yazma hatası çeviriyi yitirmez: yalnız günlüğe düşer. Okunamayan dosyanın üstüne yazılmaz.
    private func kaydet(cumle: String, ceviri: String, anahtar: String) async {
        do {
            try await ekle(cumle: cumle, ceviri: ceviri, anahtar: anahtar)
        } catch {
            NSLog("Plaatje: çeviri kaydedilemedi")
        }
    }

    /// Bir çeviriyi önbelleğe yazar (örnek kitaplık da bununla kurulur). Okunamayan ya da daha yeni
    /// sürümlü dosyanın üstüne yazmaz: fırlatır.
    func ekle(cumle: String, ceviri: String) async throws {
        try await ekle(cumle: cumle, ceviri: ceviri, anahtar: cumleAnahtari(cumle))
    }

    private func ekle(cumle: String, ceviri: String, anahtar: String) async throws {
        var dosya = try await oku()
        dosya.kayitlar[anahtar] = Kayit(cumle: cumle, ceviri: ceviri, tarih: saat())
        let fazla = dosya.kayitlar.count - Self.enFazlaKayit
        if fazla > 0 {
            let atilacak = dosya.kayitlar.sorted { ($0.value.tarih, $0.key) < ($1.value.tarih, $1.key) }
                .prefix(fazla).map(\.key)
            for k in atilacak { dosya.kayitlar[k] = nil }
        }
        try await depo.dosyaKaydet(Depo.kodlayici().encode(dosya), .ceviriler)
    }
}
