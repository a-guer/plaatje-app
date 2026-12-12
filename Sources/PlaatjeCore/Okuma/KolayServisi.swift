import Foundation

/// Arayüzün sayfa kolaylaştırmak için çağırdığı aktör (K4, K5).
public actor KolayServisi {
    private let depo: Depo
    private let gonderici: @Sendable () -> MesajGonderici?
    private let kelimeServisi: KelimeServisi
    /// Kolaylaştırılan ya da önbellekten açılan her sayfa kolay yüzde önbelleğine de verilir (R3-5).
    private let anlayis: AnlayisOnbellegi?

    private struct SayfaAnahtari: Hashable { let metin: UUID; let sayfa: Int }
    /// Uçuştaki işler (`KelimeServisi` düzeni): aynı sayfa için ikinci çağrı var olan işi bekler; bitince
    /// kayıt silinir. İşler aktörün sahip olduğu yapılandırılmamış `Task`lardır: bir çağıranın iptali ortak
    /// işi durdurmaz.
    private var isler: [SayfaAnahtari: Task<KolaySayfa, Error>] = [:]

    public init(depo: Depo, gonderici: @escaping @Sendable () -> MesajGonderici?, kelimeServisi: KelimeServisi,
                anlayis: AnlayisOnbellegi? = nil) {
        self.depo = depo
        self.gonderici = gonderici
        self.kelimeServisi = kelimeServisi
        self.anlayis = anlayis
    }

    /// Önbellekteki geçerli kolay sayfa: asıl sayfa metni ve istem sürümü tutmalı. Ağa gitmez.
    public func onbellekte(metin: Metin, sayfa: Int) async -> KolaySayfa? {
        guard let k = await gecerliKolaySayfa(depo, metin: metin, sayfa: sayfa) else { return nil }
        await anlayis?.kolaySayfaEkle(k.cozum, metin: metin.id, sayfa: sayfa)
        return k
    }

    /// Önbellek → asıl çözüm → kolaylaştırma → kayıt. Hatalar `YZHatasi` ya da `CancellationError`.
    /// Okurun bilgisi sonradan değişse de kayıt yeniden yazılmaz: geçiş anında olur, okunan metin oynamaz.
    public func kolaylastir(metin: Metin, sayfa: Int, anlik: OgrenmeAnligi,
                            siklik: SiklikListesi?) async throws -> KolaySayfa {
        let anahtar = SayfaAnahtari(metin: metin.id, sayfa: sayfa)
        if let mevcut = isler[anahtar] { return try await mevcut.value }
        let is_ = Task { [self] in
            defer { isler[anahtar] = nil }
            return try await kolaylastirYap(metin: metin, sayfa: sayfa, anlik: anlik, siklik: siklik)
        }
        isler[anahtar] = is_
        return try await is_.value
    }

    private func kolaylastirYap(metin: Metin, sayfa: Int, anlik: OgrenmeAnligi,
                                siklik: SiklikListesi?) async throws -> KolaySayfa {
        if let k = await onbellekte(metin: metin, sayfa: sayfa) { return k }
        guard metin.sayfalar.indices.contains(sayfa) else { throw YZHatasi.bicim }
        let asil = try await kelimeServisi.sayfaCozumu(metin: metin, sayfa: sayfa)
        // Dosyadaki ISO 8601 tarih saniye çözünürlüğündedir: bellekteki kayıt diskten okunanla aynı olsun.
        let simdi = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
        let k = try await Kolaylastirma.kolaylastir(
            sayfa: metin.sayfalar[sayfa], baslik: sayfa == 0 ? metin.baslik : nil, asilCozum: asil,
            anlik: anlik, siklik: siklik, gonderici: gonderici,
            cozumle: { m, g in try await Cozumleme.coz(belirtecler: belirtecle(m), gonderici: g) },
            simdi: simdi)
        try Task.checkCancellation()
        // Kayıt hatası sonucu yitirmez; yalnız bir sonraki açılışta yeniden kolaylaştırılır.
        if let veri = try? Depo.kodlayici().encode(k) {
            try? await depo.kolayKaydet(veri, metin: metin.id, sayfa: sayfa)
        }
        await anlayis?.kolaySayfaEkle(k.cozum, metin: metin.id, sayfa: sayfa)
        return k
    }
}
