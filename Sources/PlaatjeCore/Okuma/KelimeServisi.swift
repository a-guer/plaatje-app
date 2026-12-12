import Foundation

/// Arayüzün sayfa çözümlemek ve kelime açmak için çağırdığı aktör.
public actor KelimeServisi {
    private let depo: Depo
    private let gonderici: @Sendable () -> MesajGonderici?
    private let kuyruk: CizimKuyrugu
    /// Çözülen ya da önbellekten açılan her sayfa yüzde önbelleğine de verilir (dosya yeniden okunmaz).
    private let anlayis: AnlayisOnbellegi?

    private struct SayfaAnahtari: Hashable { let metin: UUID; let sayfa: Int }
    /// Uçuştaki işler: aynı kelime/sayfa için ikinci çağrı var olan işi bekler. Bitince (başarılı ya da
    /// başarısız) kayıt silinir; başarısız deneme önbelleğe alınmaz. İşler aktörün sahip olduğu yapılandırılmamış
    /// `Task`lardır: bir çağıranın iptali ortak işi ve öteki bekleyenleri iptal etmez.
    private var acilanlar: [KelimeAnahtari: Task<KelimeKaydi, Error>] = [:]
    private var cozulenler: [SayfaAnahtari: Task<SayfaCozumu, Error>] = [:]

    public init(depo: Depo, gonderici: @escaping @Sendable () -> MesajGonderici?, kuyruk: CizimKuyrugu,
                anlayis: AnlayisOnbellegi? = nil) {
        self.depo = depo
        self.gonderici = gonderici
        self.kuyruk = kuyruk
        self.anlayis = anlayis
    }

    /// Önce önbelleğe bakar; yoksa çözümleyip kaydeder. Hatalar `YZHatasi` ya da `CancellationError`.
    public func sayfaCozumu(metin: Metin, sayfa: Int) async throws -> SayfaCozumu {
        let anahtar = SayfaAnahtari(metin: metin.id, sayfa: sayfa)
        if let mevcut = cozulenler[anahtar] { return try await mevcut.value }
        let is_ = Task { [self] in
            defer { cozulenler[anahtar] = nil }
            let cozum = try await cozumYap(metin: metin, sayfa: sayfa)
            await anlayis?.sayfaEkle(cozum, metin: metin.id, sayfa: sayfa)
            return cozum
        }
        cozulenler[anahtar] = is_
        return try await is_.value
    }

    /// Metnin bütün sayfalarını sırayla çözer (`sayfalariCoz`, tam aralıkla).
    public func butunSayfalariCoz(_ metin: Metin,
                                  ilerleme: @escaping @Sendable (_ cozulen: Int, _ toplam: Int) async -> Void) async {
        await sayfalariCoz(metin, aralik: 0..<metin.sayfalar.count, ilerleme: ilerleme)
    }

    /// `aralik`taki sayfaları (metnin sayfalarına kırpılır) sırayla çözer; önbellekte olanlar ağa gitmez.
    /// Bölümlü metinde aralık açık bölümdür (`cozulecekSayfalar`, K9). Her sayfadan sonra
    /// `ilerleme(çözülmüş sayfa sayısı, aralıktaki sayfa sayısı)` çağrılır. `.ayarYok`, `.yetkisiz`,
    /// `.baglantiYok`, `.kotaDoldu` ya da iptalde durur; öteki hatalarda o sayfa atlanır ve devam edilir.
    public func sayfalariCoz(_ metin: Metin, aralik: Range<Int>,
                             ilerleme: @escaping @Sendable (_ cozulen: Int, _ toplam: Int) async -> Void) async {
        let sayfalar = aralik.clamped(to: 0..<metin.sayfalar.count)
        let toplam = sayfalar.count
        var cozulen = 0
        for sayfa in sayfalar {
            if Task.isCancelled { return }
            do {
                _ = try await sayfaCozumu(metin: metin, sayfa: sayfa)
                cozulen += 1
            } catch is CancellationError {
                return
            } catch let h as YZHatasi {
                switch h {
                case .ayarYok, .yetkisiz, .baglantiYok, .kotaDoldu: return
                default: break
                }
            } catch {
                if Task.isCancelled { return }
            }
            await ilerleme(cozulen, toplam)
        }
    }

    private func cozumYap(metin: Metin, sayfa: Int) async throws -> SayfaCozumu {
        if let veri = await depo.cozum(metin: metin.id, sayfa: sayfa),
           let onbellek = try? JSONDecoder().decode(SayfaCozumu.self, from: veri) {
            return onbellek
        }
        guard metin.sayfalar.indices.contains(sayfa) else { throw YZHatasi.bicim }
        let belirtecler = belirtecle(metin.sayfalar[sayfa])
        if !belirtecler.contains(where: \.kelimeMi) { return SayfaCozumu(sozcukler: []) }
        guard let g = gonderici() else { throw YZHatasi.ayarYok }
        let cozum = try await Cozumleme.coz(belirtecler: belirtecler, gonderici: g)
        try Task.checkCancellation()
        // Kayıt hatası çözümü yitirmez; yalnız bir sonraki açılışta yeniden çözülür.
        if let veri = try? JSONEncoder().encode(cozum) {
            try? await depo.cozumKaydet(veri, metin: metin.id, sayfa: sayfa)
        }
        return cozum
    }

    /// Kartı (yoksa) alır, kelime ve parça çizimlerini kuyruğa ekler, kaydı döndürür.
    /// Aynı kelime için eşzamanlı çağrılar tek işi paylaşır; bir çağıranın iptali ortak işi durdurmaz.
    /// `cozumlu`: tür çözümlenmiş sayfadan geldi. Çözümsüz (yüzey biçimi) açılış kart getirir ama çizim istemez;
    /// tür sonradan çözümlü bir açılışla yazılır (K14).
    public func ac(_ anahtar: KelimeAnahtari, tur: SozcukTuru, cumle: String, cozumlu: Bool) async throws -> KelimeKaydi {
        if let mevcut = acilanlar[anahtar] { return try await mevcut.value }
        let is_ = Task { [self] in
            defer { acilanlar[anahtar] = nil }
            return try await acYap(anahtar, tur: tur, cumle: cumle, cozumlu: cozumlu)
        }
        acilanlar[anahtar] = is_
        return try await is_.value
    }

    private func acYap(_ anahtar: KelimeAnahtari, tur: SozcukTuru, cumle: String,
                        cozumlu: Bool) async throws -> KelimeKaydi {
        var kayit = await depo.kelime(anahtar)
        if kayit?.kart == nil {
            guard let g = gonderici() else { throw YZHatasi.ayarYok }
            let kart = try await KartIstemi.getir(anahtar: anahtar, tur: tur, cumle: cumle, gonderici: g)
            try Task.checkCancellation()
            let simdi = Date()
            // Kuyruk çizimleri eşzamanlı ekler: yalnız `kart` ve (çözümlüyse) `tur` yazılır. Kuyruğun
            // `cizimEkle` ile önce açtığı kayıt türü bilmez ("diger"); çözümlü açılışta gerçek tür yazılır.
            kayit = try await depo.guncelle(anahtar) { k in
                if k == nil { k = KelimeKaydi(id: anahtar, tur: tur, eklenme: simdi) }
                if k?.kart == nil { k?.kart = kart }
                if cozumlu { k?.tur = tur; k?.turBelli = true }
            }
        } else if cozumlu, kayit?.turBelli != true || kayit?.tur != tur {
            // Kart var ama tür henüz çözümlenmemişti: çözümlü açılış gerçek türü yazar.
            kayit = try await depo.guncelle(anahtar) { k in
                if cozumlu { k?.tur = tur; k?.turBelli = true }
            }
        }
        guard let kayit, let kart = kayit.kart else { throw YZHatasi.bicim }
        if kayit.turBiliniyor, kayit.tur.cizilir {
            await kuyruk.iste(.kelime(anahtar, anlam: kart.anlam))
            for p in kart.parcalar {
                let yol = parcaSimgesiYolu(p.anahtar)
                if await depo.svgOku(yol) != nil { continue }
                await kuyruk.iste(.parca(anahtar: p.anahtar, anlam: p.anlam))
            }
        }
        return kayit
    }
}
