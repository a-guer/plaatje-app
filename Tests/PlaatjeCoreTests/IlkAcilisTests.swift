import Foundation
import Testing
@testable import PlaatjeCore

private let depoKoku = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

/// İlk açılış ekranının çekirdek kararları (Görev 13).
@Suite struct IlkAcilisTests {
    private let tarih = Date(timeIntervalSince1970: 1_800_000_000)

    private func kelimeler() throws -> [TaramaKelimesi] {
        let l = try SiklikListesi.yukle(depoKoku.appendingPathComponent("veri/siklik/nl-siklik.txt"))
        var u = SabitUretec(tohum: 7)
        return Tarama.kelimeler(liste: l, uretec: &u)
    }

    // MARK: Ekran görüntüsü işaretlemesi

    /// `ilk-tarama`: sabit tohumla 40 kelimenin 23'ü işaretli; her çalıştırmada aynı.
    @Test func ornekIsaretlilerYirmiUc() throws {
        let k = try kelimeler()
        let a = Tarama.ornekIsaretliler(k, sayi: 23)
        #expect(a.count == 23)
        #expect(a.isSubset(of: Set(k.map(\.kelime))))
        #expect(a == Tarama.ornekIsaretliler(k.reversed(), sayi: 23))
    }

    /// Gerçek bir kullanıcı gibi: sık kelimeler çoğunlukla işaretli, seyrekler arada bir; ilk banttaki
    /// kelimeler de hepsi değil, en seyrek bant da hepsi boş olmak zorunda değil.
    @Test func ornekIsaretlilerSiktanSeyrege() throws {
        let k = try kelimeler()
        let a = Tarama.ornekIsaretliler(k, sayi: 23)
        let ilkYari = k.prefix(20).filter { a.contains($0.kelime) }.count
        let sonYari = k.suffix(20).filter { a.contains($0.kelime) }.count
        #expect(ilkYari > sonYari)
        #expect(sonYari > 0)
    }

    @Test func ornekIsaretlilerSinirlar() throws {
        let k = try kelimeler()
        #expect(Tarama.ornekIsaretliler(k, sayi: 0).isEmpty)
        #expect(Tarama.ornekIsaretliler(k, sayi: -3).isEmpty)
        #expect(Tarama.ornekIsaretliler(k, sayi: 99).count == k.count)
        #expect(Tarama.ornekIsaretliler([], sayi: 23).isEmpty)
    }

    // MARK: Sonuç sayısı

    /// Sayı 0'dan sayarak gelir: hedef, gösterilen sayının kendisidir (`binlik(deger) == sayi`).
    @Test func sonucSayisiDegeri() {
        let a = taramaSonucMetni(tahmin: 3249)
        #expect(a.deger == 3200 && a.sayi.map { $0 == binlik(3200) } == true)
        #expect(taramaSonucMetni(tahmin: 347).deger == 350)
        #expect(taramaSonucMetni(tahmin: 7).deger == 7)
        #expect(taramaSonucMetni(tahmin: 20_000).deger == 20_000)
        #expect(taramaSonucMetni(tahmin: 0).deger == nil)
    }

    // MARK: Resim sırası

    private func kayit(_ lemma: String, gun: Double, cizim: Bool) -> KelimeKaydi {
        let a = KelimeAnahtari(lemma: lemma, anlamNo: 1)
        let c = cizim ? [CizimKaydi(dosya: "cizimler/\(lemma).svg", teknik: "", sahne: "", tarih: tarih)] : []
        return KelimeKaydi(id: a, tur: .isim, cizimler: c, eklenme: tarih.addingTimeInterval(gun * 86_400))
    }

    /// Kitaplıkta çizimi olan ilk (en eski) 4 kelimenin güncel resmi; çizimsizler atlanır.
    @Test func resimSirasiIlkDortCizim() {
        let liste = [
            kayit("huis", gun: 3, cizim: true), kayit("fiets", gun: 1, cizim: true),
            kayit("boek", gun: 0, cizim: false), kayit("tafel", gun: 2, cizim: true),
            kayit("brug", gun: 5, cizim: true), kayit("raam", gun: 4, cizim: true),
        ]
        let kelimeler = Dictionary(uniqueKeysWithValues: liste.map { ($0.id, $0) })
        #expect(taramaResimleri(kelimeler) == ["cizimler/fiets.svg", "cizimler/tafel.svg",
                                               "cizimler/huis.svg", "cizimler/raam.svg"])
    }

    /// Hiç çizim yoksa resim sırası boş (görünüm yalnız cümleyi gösterir); aynı anda eklenenler
    /// anahtara göre kararlı sıralanır.
    @Test func resimSirasiBosVeKararli() {
        #expect(taramaResimleri([:]).isEmpty)
        let cizimsiz = kayit("boek", gun: 0, cizim: false)
        #expect(taramaResimleri([cizimsiz.id: cizimsiz]).isEmpty)
        let liste = [kayit("zee", gun: 0, cizim: true), kayit("appel", gun: 0, cizim: true)]
        let kelimeler = Dictionary(uniqueKeysWithValues: liste.map { ($0.id, $0) })
        #expect(taramaResimleri(kelimeler) == ["cizimler/appel.svg", "cizimler/zee.svg"])
    }

    // MARK: Ayarlar ve VoiceOver

    /// "Taramayı yeniden yap": tarama zaten bekliyorsa (İlk açılış ekranda), liste yoksa ya da defter
    /// kapalıysa kapalı (kaydedilemeyecek bir tarama önerilmez).
    @Test func yenidenTaramaKosullari() {
        #expect(taramaYenilenebilir(durum: .tamamlandi, listeVar: true, defterAcik: true))
        #expect(taramaYenilenebilir(durum: .atlandi, listeVar: true, defterAcik: true))
        #expect(taramaYenilenebilir(durum: .bekliyor, listeVar: true, defterAcik: true) == false)
        #expect(taramaYenilenebilir(durum: .tamamlandi, listeVar: false, defterAcik: true) == false)
        #expect(taramaYenilenebilir(durum: .tamamlandi, listeVar: true, defterAcik: false) == false)
    }

    @Test func cipErisimDegeri() {
        #expect(taramaCipiErisimDegeri(isaretli: true) == "seçili")
        #expect(taramaCipiErisimDegeri(isaretli: false) == "seçili değil")
    }

    // MARK: Bozuk liste

    /// Boş ya da tarama kuramayacak kadar bozuk liste "yok" sayılır: tarama gösterilmez, uygulama açılır.
    @Test func bozukListeTaramayaYetmez() throws {
        #expect(Tarama.listeYeterli(SiklikListesi(metin: "")) == false)
        #expect(Tarama.listeYeterli(SiklikListesi(metin: "\u{0}\u{1}\n####\n12345\n")) == false)
        #expect(Tarama.listeYeterli(SiklikListesi(metin: "huis\nfiets\nboek")) == false)
        let l = try SiklikListesi.yukle(depoKoku.appendingPathComponent("veri/siklik/nl-siklik.txt"))
        #expect(Tarama.listeYeterli(l))
        #expect(Tarama.listeYeterli(SiklikListesi(metin: (1...600).map { "kelime\($0)" }.joined(separator: "\n"))))
    }

    // MARK: Atlama

    /// İlk taramada "atla" atlandı sonucunu kaydeder; yeniden taramada önceki sonuç korunur ve önceki
    /// durum geri gelir (R2-33): eşik silinmez, sık kelimelerin resimleri geri gelmez.
    @Test func atlamaOncekiSonucuKorur() {
        #expect(taramaAtlamasi(onceki: nil, tarih: tarih) == .kaydet(Tarama.atlandi(tarih: tarih)))
        let tamam = TaramaSonucu(tarih: tarih, tahmin: 3200, esik: 2000, bilinenler: ["huis"], atlandi: false)
        #expect(taramaAtlamasi(onceki: tamam, tarih: tarih.addingTimeInterval(86_400)) == .geriDon(.tamamlandi))
        #expect(taramaAtlamasi(onceki: Tarama.atlandi(tarih: tarih), tarih: tarih) == .geriDon(.atlandi))
    }

    /// Yeniden taramada atlama `tarama.json`'a dokunmaz: dosya bayt bayt aynı kalır.
    @Test func yenidenTaramaAtlamasiDosyayaDokunmaz() async throws {
        let l = try SiklikListesi.yukle(depoKoku.appendingPathComponent("veri/siklik/nl-siklik.txt"))
        let kok = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let d = OgrenmeDefteri(depo: try Depo(kok: kok), saat: { Date(timeIntervalSince1970: 1_800_000_000) })
        try await d.yukle(kelimeler: [:])
        let tamam = TaramaSonucu(tarih: tarih, tahmin: 3200, esik: 2000, bilinenler: [], atlandi: false)
        try await d.taramaKaydet(tamam, siklik: l)
        let dosya = kok.appendingPathComponent("tarama.json")
        let once = try Data(contentsOf: dosya)

        guard case .geriDon(let durum) = taramaAtlamasi(onceki: await d.anlik().tarama, tarih: Date()) else {
            Issue.record("önceki sonuç varken atlama kaydetmemeli")
            return
        }
        #expect(durum == .tamamlandi)
        #expect(try Data(contentsOf: dosya) == once)
        #expect(await d.anlik().tarama == tamam)
    }

    /// İlk taramada "atla" yalnız `tarama.json`'u yazar (atlandı, eşik 0); kayıtlara dokunmaz.
    @Test func atlamaKayitlaraDokunmaz() async throws {
        let l = try SiklikListesi.yukle(depoKoku.appendingPathComponent("veri/siklik/nl-siklik.txt"))
        let kok = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let d = OgrenmeDefteri(depo: try Depo(kok: kok), saat: { Date(timeIntervalSince1970: 1_800_000_000) })
        try await d.yukle(kelimeler: [:])
        let a = KelimeAnahtari(lemma: "fiets", anlamNo: 1)
        try await d.kartAcildi(a, tur: .isim)
        let once = await d.anlik().kayitlar

        try await d.taramaKaydet(Tarama.atlandi(tarih: tarih), siklik: l)

        let sonra = await d.anlik()
        #expect(sonra.kayitlar == once)
        #expect(sonra.tarama == Tarama.atlandi(tarih: tarih))
        #expect(FileManager.default.fileExists(atPath: kok.appendingPathComponent("tarama.json").path))
        #expect(baslangicTaramaDurumu(kayitli: nil, tarama: sonra.tarama) == .atlandi)
    }
}
