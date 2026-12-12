import Foundation

/// Bir sayfanın kolay sürümü (`kolay/<metin uuid>-<sayfa>.json`, K4).
public struct KolaySayfa: Codable, Equatable, Sendable {
    /// Asıl sayfa metninin `ozetMetni(kararliOzet(_:))`'i: asıl değişince kayıt yok sayılır.
    public var asilOzet: String
    public var istemSurumu: Int
    /// Okunan metin; 0. sayfada başlık paragrafını aynen içerir.
    public var metin: String
    /// Bütün `metin`'in çözümü; başlık sözcükleri asıl sayfadaki gibi sayılır.
    public var cozum: SayfaCozumu
    /// Asıl sayfa zaten yeterince kolaydı: `metin` asıl sayfadır, Sonnet çağrılmadı (R3-21).
    public var ayni: Bool
    public var tarih: Date

    public init(asilOzet: String, istemSurumu: Int, metin: String, cozum: SayfaCozumu, ayni: Bool, tarih: Date) {
        self.asilOzet = asilOzet; self.istemSurumu = istemSurumu; self.metin = metin
        self.cozum = cozum; self.ayni = ayni; self.tarih = tarih
    }

    /// Kayıt bu asıl sayfa metni ve şimdiki istem sürümü için mi?
    func gecerli(asilSayfa: String) -> Bool {
        asilOzet == ozetMetni(kararliOzet(asilSayfa)) && istemSurumu == KolayIstemi.surum
    }
}

/// Depodaki kolay sayfa; yoksa, çözülemiyorsa ya da geçersizse (eski asıl, eski istem) `nil`.
func gecerliKolaySayfa(_ depo: Depo, metin: Metin, sayfa: Int) async -> KolaySayfa? {
    guard metin.sayfalar.indices.contains(sayfa),
          let veri = await depo.kolay(metin: metin.id, sayfa: sayfa),
          let k = try? Depo.cozucu().decode(KolaySayfa.self, from: veri),
          k.gecerli(asilSayfa: metin.sayfalar[sayfa]) else { return nil }
    return k
}

public enum Kolaylastirma {
    private struct Deneme { let govde: String; let cozum: SayfaCozumu; let yuzde: Int }

    /// Sayfayı en çok iki Sonnet turuyla kolaylaştırır (K4). Asıl sayfa zaten hedefteyse (ya da
    /// yüzdesi yoksa) gönderici hiç çağrılmaz. Tur 1'in hataları (`YZHatasi`, iptal) yayılır; tur 2'nin
    /// iptal dışındaki hataları tur 1'in sonucunu döndürür. Yüzdesi yüksek deneme döner, eşitlikte tur 1.
    public static func kolaylastir(
        sayfa: String, baslik: String?, asilCozum: SayfaCozumu, anlik: OgrenmeAnligi, siklik: SiklikListesi?,
        gonderici: @escaping @Sendable () -> MesajGonderici?,
        cozumle: @escaping @Sendable (String, MesajGonderici) async throws -> SayfaCozumu,
        simdi: Date = Date()
    ) async throws -> KolaySayfa {
        let asilOzet = ozetMetni(kararliOzet(sayfa))
        func sonuc(_ metin: String, _ cozum: SayfaCozumu, ayni: Bool) -> KolaySayfa {
            KolaySayfa(asilOzet: asilOzet, istemSurumu: KolayIstemi.surum, metin: metin, cozum: cozum,
                       ayni: ayni, tarih: simdi)
        }
        func yuzde(_ c: SayfaCozumu) -> Int? { anlayis(c, anlik: anlik, siklik: siklik).yuzde }

        guard let asilYuzde = yuzde(asilCozum), asilYuzde < KolayIstemi.hedef else {
            return sonuc(sayfa, asilCozum, ayni: true)
        }
        guard let g = gonderici() else { throw YZHatasi.ayarYok }

        // Gövde ve (0. sayfada) aynen korunan başlık paragrafı (R3-16).
        let belirtecler = belirtecle(sayfa)
        let bas = govdeBaslangici(belirtecler: belirtecler, baslik: baslik)
        let govde = belirtecler[bas...].map(\.metin).joined()
        let baslikParagrafi = belirtecler[..<bas].map(\.metin).joined()
        let onEk = bas == 0 ? "" : String(baslikParagrafi.reversed().drop(while: \.isWhitespace).reversed()) + "\n\n"
        let baslikSozcugu = belirtecler[..<bas].filter(\.kelimeMi).count
        func govdeCozumu(_ c: SayfaCozumu) -> SayfaCozumu {
            SayfaCozumu(sozcukler: c.sozcukler.filter { $0.i >= baslikSozcugu })
        }

        let hazirlik = kolayHazirlik(govdeCozumu: govdeCozumu(asilCozum), anlik: anlik, siklik: siklik)
        func tur(_ h: KolayHazirlik, onceki: String?) async throws -> Deneme {
            let yeni = try await bicimdeBirKezDene(
                gonderici: g, istek: KolayIstemi.istek(govde: govde, hazirlik: h, onceki: onceki)
            ) { (m: String) throws(YZHatasi) in try KolayIstemi.ayristir(m, asil: govde) }
            let cozum = try await cozumle(onEk + yeni, g)
            return Deneme(govde: yeni, cozum: cozum, yuzde: yuzde(cozum) ?? 0)
        }

        let ilk = try await tur(hazirlik, onceki: nil)
        var h2 = hazirlik
        h2.bilinmeyenler = kolayHazirlik(govdeCozumu: govdeCozumu(ilk.cozum), anlik: anlik, siklik: siklik).bilinmeyenler
        // İkinci tur: hedef altında, ölçülebilir (eşik ya da bilinen kayıt var; R3-12) ve gövdede
        // değiştirilecek bilinmeyen kalmışsa (yalnız başlık bilinmiyorsa tur yüzdeyi artıramaz).
        guard ilk.yuzde < KolayIstemi.hedef, hazirlik.esik != nil || !hazirlik.bilinenler.isEmpty,
              !h2.bilinmeyenler.isEmpty else {
            return sonuc(onEk + ilk.govde, ilk.cozum, ayni: false)
        }
        let enIyi: Deneme
        do {
            let ikinci = try await tur(h2, onceki: ilk.govde)
            enIyi = ikinci.yuzde > ilk.yuzde ? ikinci : ilk
        } catch {
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            enIyi = ilk
        }
        return sonuc(onEk + enIyi.govde, enIyi.cozum, ayni: false)
    }
}

/// Asıl ↔ Kolay seçicisinin ve Kitaplık çubuğunun etiketi ile VoiceOver metni (R3-25).
public func surumEtiketi(kolay: Bool, yuzde: Int?) -> (metin: String, erisim: String) {
    let ad = kolay ? "Kolay" : "Asıl"
    guard let yuzde else { return (ad, "\(ad) metin") }
    return ("\(ad) · %\(yuzde)", "\(ad) metin, yüzde \(yuzde)")
}
