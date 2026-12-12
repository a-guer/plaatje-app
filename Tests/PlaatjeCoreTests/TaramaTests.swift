import Foundation
import Testing
@testable import PlaatjeCore

private let depoKoku = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

@Suite struct TaramaTests {
    private let tarih = Date(timeIntervalSince1970: 1_800_000_000)

    private func liste() throws -> SiklikListesi {
        try SiklikListesi.yukle(depoKoku.appendingPathComponent("veri/siklik/nl-siklik.txt"))
    }

    private func kelimeler(_ bilinenSayilari: [Int]) throws -> (tum: [TaramaKelimesi], bilinen: Set<String>) {
        var u = SabitUretec(tohum: 7)
        let tum = Tarama.kelimeler(liste: try liste(), uretec: &u)
        var bilinen = Set<String>()
        for (i, n) in bilinenSayilari.enumerated() {
            for k in tum.filter({ $0.bant == i }).prefix(n) { bilinen.insert(k.kelime) }
        }
        return (tum, bilinen)
    }

    private func sonuc(_ sayilar: [Int]) throws -> TaramaSonucu {
        let (tum, bilinen) = try kelimeler(sayilar)
        return Tarama.sonuc(kelimeler: tum, bilinenler: bilinen, tarih: tarih)
    }

    private func kur() async throws -> (OgrenmeDefteri, URL) {
        let kok = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let d = OgrenmeDefteri(depo: try Depo(kok: kok), saat: { Date(timeIntervalSince1970: 1_800_000_000) })
        try await d.yukle(kelimeler: [:])
        return (d, kok)
    }

    private func normal() -> TaramaSonucu {
        TaramaSonucu(tarih: tarih, tahmin: 3000, esik: 3000, bilinenler: [], atlandi: false)
    }

    @Test func bantlarYirmiBin() {
        #expect(Tarama.bantlar.count == 10)
        #expect(Tarama.bantlar.map(\.buyukluk).reduce(0, +) == 20_000)
        #expect(Tarama.bantlar.first?.alt == 1 && Tarama.bantlar.last?.ust == 20_000)
    }

    @Test func kirkKelimeSiraliVeKararli() throws {
        let l = try liste()
        var a = SabitUretec(tohum: 7)
        var b = SabitUretec(tohum: 7)
        let x = Tarama.kelimeler(liste: l, uretec: &a)
        let y = Tarama.kelimeler(liste: l, uretec: &b)
        #expect(x.count == 40)
        #expect(x == y)
        #expect(x.map(\.sira) == x.map(\.sira).sorted())
        for i in 0..<10 { #expect(x.filter { $0.bant == i }.count == 4) }
        for k in x {
            #expect(k.kelime.count >= 4)
            #expect(!k.kelime.contains("'") && !k.kelime.contains("-"))
            #expect(l.sira(k.kelime) == k.sira)
            #expect(Tarama.bantlar[k.bant].alt <= k.sira && k.sira <= Tarama.bantlar[k.bant].ust)
        }
    }

    @Test func kucukListeBandiAtlar() {
        let l = SiklikListesi(metin: (1...600).map { "kelime\($0)" }.joined(separator: "\n"))
        var u = SabitUretec(tohum: 1)
        let x = Tarama.kelimeler(liste: l, uretec: &u)
        #expect(x.count == 8)
        #expect(Set(x.map(\.bant)) == [0, 1])
    }

    @Test func tahminVeEsik() throws {
        let s = try sonuc([4, 4, 4, 3, 3, 2, 1, 0, 0, 0])
        #expect(s.tahmin == 5000)
        #expect(s.esik == 4000)
        #expect(!s.atlandi)
        #expect(s.bilinenler == s.bilinenler.sorted())
    }

    @Test func hicBilinmiyor() throws {
        let s = try sonuc(Array(repeating: 0, count: 10))
        #expect(s.tahmin == 0 && s.esik == 0)
    }

    @Test func hepsiBiliniyor() throws {
        let s = try sonuc(Array(repeating: 4, count: 10))
        #expect(s.tahmin == 20_000 && s.esik == 20_000)
    }

    @Test func esikKesintideDurur() throws {
        let s = try sonuc([4, 4, 0, 0, 4, 4, 4, 4, 4, 4])
        #expect(s.esik == 1000)
        #expect(s.tahmin == 18_000)
    }

    @Test func esikTahminiAsmaz() throws {
        let s = try sonuc([3, 3, 3, 3, 3, 0, 0, 0, 0, 0])
        #expect(s.tahmin == 3000)
        #expect(s.esik == 3000)
    }

    @Test func atlandiSonucu() {
        let s = Tarama.atlandi(tarih: tarih)
        #expect(s.tahmin == 0 && s.esik == 0 && s.atlandi && s.bilinenler.isEmpty)
    }

    @Test func taramaKaydiYalnizEsikUstu() async throws {
        let l = try liste()
        let ust = try #require(l.kelime(sira: 2500))
        let baska = try #require(l.kelime(sira: 3000))
        #expect(try #require(l.sira("huis")) <= 500)
        let (d, _) = try await kur()
        let baskaAnahtar = KelimeAnahtari(lemma: baska, anlamNo: 1)
        try await d.kartAcildi(baskaAnahtar, tur: .isim)
        let once = try #require(await d.anlik().kayitlar[baskaAnahtar])

        let s = TaramaSonucu(tarih: tarih, tahmin: 2000, esik: 2000,
                             bilinenler: ["huis", ust, baska], atlandi: false)
        try await d.taramaKaydet(s, siklik: l)

        let anlik = await d.anlik()
        #expect(anlik.kayitlar[KelimeAnahtari(lemma: "huis", anlamNo: 1)] == nil)
        let yeni = try #require(anlik.kayitlar[KelimeAnahtari(lemma: ust, anlamNo: 1)])
        #expect(yeni.bilinen == .tarama)
        #expect(anlik.kayitlar[baskaAnahtar] == once)
        #expect(anlik.tarama == s)
    }

    @Test func taramaYazmaSirasi() async throws {
        let l = try liste()
        let ust = try #require(l.kelime(sira: 2500))
        let (d, kok) = try await kur()
        try FileManager.default.createDirectory(at: kok.appendingPathComponent("tarama.json"),
                                                withIntermediateDirectories: true)
        let s = TaramaSonucu(tarih: tarih, tahmin: 2000, esik: 2000, bilinenler: [ust], atlandi: false)
        await #expect(throws: (any Error).self) { try await d.taramaKaydet(s, siklik: l) }

        let ham = try String(contentsOf: kok.appendingPathComponent("ogrenme.json"), encoding: .utf8)
        #expect(ham.contains(ust))

        try FileManager.default.removeItem(at: kok.appendingPathComponent("tarama.json"))
        let yeniDefter = OgrenmeDefteri(depo: try Depo(kok: kok))
        try await yeniDefter.yukle(kelimeler: [:])
        let anlik = await yeniDefter.anlik()
        #expect(anlik.tarama == nil)
        #expect(anlik.kayitlar[KelimeAnahtari(lemma: ust, anlamNo: 1)]?.bilinen == .tarama)
        #expect(baslangicTaramaDurumu(kayitli: .tamamlandi, tarama: nil) == .bekliyor)
    }

    @Test func taramaDurumuBaslangici() {
        let atlandi = Tarama.atlandi(tarih: tarih)
        #expect(baslangicTaramaDurumu(kayitli: nil, tarama: nil) == .bekliyor)
        #expect(baslangicTaramaDurumu(kayitli: nil, tarama: atlandi) == .atlandi)
        #expect(baslangicTaramaDurumu(kayitli: nil, tarama: normal()) == .tamamlandi)
        #expect(baslangicTaramaDurumu(kayitli: .tamamlandi, tarama: nil) == .bekliyor)
        #expect(baslangicTaramaDurumu(kayitli: .bekliyor, tarama: normal()) == .bekliyor)
    }

    @Test func taramaListesizGosterilmez() {
        #expect(taramaGosterilir(durum: .bekliyor, listeVar: false, defterAcik: true) == false)
        #expect(taramaGosterilir(durum: .bekliyor, listeVar: true, defterAcik: true))
        #expect(taramaGosterilir(durum: .tamamlandi, listeVar: true, defterAcik: true) == false)
        #expect(taramaGosterilir(durum: .atlandi, listeVar: true, defterAcik: true) == false)
    }

    /// Defter kapalıyken tarama kaydedilemez: İlk açılış hiç gösterilmez.
    @Test func defterKapaliykenTaramaGosterilmez() {
        #expect(taramaGosterilir(durum: .bekliyor, listeVar: true, defterAcik: false) == false)
    }

    /// Defter açılamadıysa `tarama.json` bilinmez: kayıtlı durum korunur ve ayara yazılmaz (kullanıcının
    /// `tamamlandi`'sı `bekliyor`la ezilmesin). Açıldıysa `baslangicTaramaDurumu` ve yazılır.
    @Test func acilistaTaramaDurumu() {
        #expect(taramaAcilisi(defterAcik: false, kayitli: .tamamlandi, tarama: nil)
                == TaramaAcilisi(durum: .tamamlandi, ayaraYazilir: false))
        #expect(taramaAcilisi(defterAcik: false, kayitli: .atlandi, tarama: nil)
                == TaramaAcilisi(durum: .atlandi, ayaraYazilir: false))
        #expect(taramaAcilisi(defterAcik: false, kayitli: nil, tarama: nil).ayaraYazilir == false)
        #expect(taramaAcilisi(defterAcik: true, kayitli: .tamamlandi, tarama: normal())
                == TaramaAcilisi(durum: .tamamlandi, ayaraYazilir: true))
        // Açık defterde tarama.json yoksa onarım (R2-19) geçerli.
        #expect(taramaAcilisi(defterAcik: true, kayitli: .tamamlandi, tarama: nil)
                == TaramaAcilisi(durum: .bekliyor, ayaraYazilir: true))
        #expect(taramaAcilisi(defterAcik: true, kayitli: nil, tarama: Tarama.atlandi(tarih: tarih))
                == TaramaAcilisi(durum: .atlandi, ayaraYazilir: true))
    }

    @Test func sonucMetinleri() {
        let a = taramaSonucMetni(tahmin: 3249)
        #expect(a.sayi == "3.200" && a.ustSatir == "Altı yıl boşa gitmemiş.")
        #expect(a.onEk == "Aslında yaklaşık " && a.sonEk == " kelime biliyorsun.")
        #expect(a.paragraf.hasPrefix("Gündelik bir Hollandaca"))
        let b = taramaSonucMetni(tahmin: 347)
        #expect(b.sayi == "350" && b.ustSatir == "Sağlam bir temel var.")
        #expect(b.paragraf == "Plaatje bilmediğin kelimelere resim çizecek; bildiklerini rahat bırakacak.")
        let c = taramaSonucMetni(tahmin: 20_000)
        #expect(c.onEk == "Aslında " && c.sayi == "20.000" && c.sonEk == "'den fazla kelime biliyorsun.")
        let d = taramaSonucMetni(tahmin: 0)
        #expect(d.sayi == nil && d.sonEk == "" && d.ustSatir == "Birlikte başlıyoruz.")
        #expect(d.onEk == "Henüz bildiğin kelime çıkmadı; ilk evlerini okurken kuracağız.")
        #expect(taramaBasligi(isaretli: 23) == "Kısa tarama · 23 kelime işaretli")
    }

    @Test func ozetMetni() {
        let t = { (_: Date) in "11 Aralık" }
        let s = TaramaSonucu(tarih: tarih, tahmin: 3249, esik: 3000, bilinenler: [], atlandi: false)
        #expect(taramaOzetMetni(s, durum: .tamamlandi, tarih: t) == "Tahmin: yaklaşık 3.200 kelime · 11 Aralık")
        #expect(taramaOzetMetni(nil, durum: .atlandi, tarih: t) == "Tarama atlandı")
        #expect(taramaOzetMetni(nil, durum: .bekliyor, tarih: t) == "Tarama henüz yapılmadı")
    }
}
