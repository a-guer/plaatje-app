#if os(macOS)
import Foundation
import Testing
import PlaatjeCore
@testable import Plaatje

/// Konuşmaları kaydeden, geri çağrıları testin elle verdiği motor.
@MainActor
private final class KayitMotoru: KonusmaMotoru {
    struct Konusma: Equatable {
        let metin: String
        let oturum: UInt64
        let sesKimligi: String?
        let hiz: Float
    }

    var sesler: [SesBilgisi]
    var aralikGeldi: ((UInt64, Int, Int) -> Void)?
    var bitti: ((UInt64) -> Void)?
    private(set) var konusmalar: [Konusma] = []
    private(set) var durdurmalar = 0

    init(sesler: [SesBilgisi]) { self.sesler = sesler }

    func konus(_ metin: String, oturum: UInt64, sesKimligi: String?, hiz: Float) {
        konusmalar.append(Konusma(metin: metin, oturum: oturum, sesKimligi: sesKimligi, hiz: hiz))
    }

    func durdur() { durdurmalar += 1 }

    /// Son konuşmada `sozcuk`'ün aralığını bildirir.
    func oku(_ sozcuk: String, oturum: UInt64? = nil) {
        guard let k = oturum.flatMap({ o in konusmalar.last { $0.oturum == o } }) ?? konusmalar.last,
              let r = k.metin.range(of: sozcuk) else { return }
        let ns = NSRange(r, in: k.metin)
        aralikGeldi?(k.oturum, ns.location, ns.length)
    }
}

@MainActor
@Suite struct SeslendiriciTests {
    private let basit = SesBilgisi(id: "nl.basit", ad: "Xander", dil: "nl-NL", kalite: .varsayilan)
    private let premium = SesBilgisi(id: "nl.premium", ad: "Claire", dil: "nl-NL", kalite: .premium)
    private let ingilizce = SesBilgisi(id: "en", ad: "Samantha", dil: "en-US", kalite: .premium)

    private func gecici() -> UserDefaults {
        let ad = "plaatje-ses-test-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: ad)!
        d.removePersistentDomain(forName: ad)
        return d
    }

    private func kur(_ sesler: [SesBilgisi], kalici: Bool = false, ayarlar: UserDefaults? = nil)
        -> (Seslendirici, KayitMotoru) {
        let m = KayitMotoru(sesler: sesler)
        return (Seslendirici(motor: m, kalici: kalici, ayarlar: ayarlar ?? gecici()), m)
    }

    private let sayfa = belirtecle("Een natte maandag\n\nHet regent hard, maar haar gele regenjas houdt haar droog.")

    private func sira(_ sozcuk: String) -> Int { sayfa.firstIndex { $0.metin == sozcuk }! }

    /// Hollandaca ses yokken konuşulmaz, rehber döner, düğme "Dinle" kalır.
    @Test func sesYoksaRehber() {
        let (s, m) = kur([ingilizce])
        #expect(s.sayfayiOku(sayfa, baslangic: 0) == .sesYok)
        #expect(s.kelimeyiOku("de fiets") == .sesYok)
        #expect(m.konusmalar.isEmpty)
        #expect(s.dinleme.durum == .durgun)
        #expect(!s.kelimeOkunuyor)
    }

    /// Basit ses varken okuma başlar; rehber (`dahaIyisiVar`) yalnız Ayarlar'da görünür.
    @Test func basitSesleOkumaBaslar() {
        let (s, m) = kur([basit])
        #expect(s.rehber == .dahaIyisiVar)
        #expect(s.sayfayiOku(sayfa, baslangic: 0) == nil)
        #expect(m.konusmalar.count == 1)
        #expect(s.dinleme.durum == .okunuyor)
    }

    /// Okuma gövde başından, seçili ses ve hızla; vurgu doğru belirteçte.
    @Test func seciliSesVeHizla() {
        let (s, m) = kur([basit, premium, ingilizce])
        let bas = govdeBaslangici(belirtecler: sayfa, baslik: "Een natte maandag")
        s.sayfayiOku(sayfa, baslangic: bas)
        #expect(m.konusmalar.first?.metin.hasPrefix("Het regent") == true)
        #expect(m.konusmalar.first?.sesKimligi == "nl.premium")
        #expect(m.konusmalar.first?.hiz == KonusmaHizi.yavas.oran)
        m.oku("regenjas")
        #expect(s.dinleme.okunan == sira("regenjas"))
        s.sesTercihi = "nl.basit"
        s.hiz = .normal
        s.durdur()
        s.sayfayiOku(sayfa, baslangic: bas)
        #expect(m.konusmalar.last?.sesKimligi == "nl.basit")
        #expect(m.konusmalar.last?.hiz == 0.5)
    }

    /// Başlıktan ibaret sayfa (gövde başı = belirteç sayısı): sessizce hiçbir şey olmaz.
    @Test func bosGovdeSakin() {
        let (s, m) = kur([premium])
        let yalniz = belirtecle("Een natte maandag")
        #expect(s.sayfayiOku(yalniz, baslangic: yalniz.count) == nil)
        #expect(s.sayfayiOku(belirtecle("…!?"), baslangic: 0) == nil)
        #expect(m.konusmalar.isEmpty)
        #expect(s.dinleme.durum == .durgun)
    }

    /// Kartın sesi sayfa okumasını duraklatır; kendi geri çağrıları vurguyu oynatmaz; bitince okuma
    /// duraklatılmış kalır ve "Devam et" kalınan sözcükten sürer (R3-30).
    @Test func kartSesiSayfayiDuraklatir() {
        let (s, m) = kur([premium])
        s.sayfayiOku(sayfa, baslangic: sira("Het"))
        m.oku("gele")
        let sayfaOturumu = m.konusmalar[0].oturum
        #expect(s.kelimeyiOku("de regenjas") == nil)
        #expect(s.dinleme.durum == .duraklatildi)
        #expect(s.kelimeOkunuyor)
        #expect(m.durdurmalar == 1)
        let kelimeOturumu = m.konusmalar[1].oturum
        #expect(kelimeOturumu != sayfaOturumu)
        // Kelime oturumunun aralığı ve eski sayfa oturumunun geç gelen aralığı vurguyu değiştirmez.
        m.oku("regenjas", oturum: kelimeOturumu)
        m.aralikGeldi?(sayfaOturumu, 0, 3)
        #expect(s.dinleme.okunan == sira("gele"))
        m.bitti?(kelimeOturumu)
        #expect(!s.kelimeOkunuyor)
        #expect(s.dinleme.durum == .duraklatildi)
        s.devam(sayfa)
        #expect(s.dinleme.durum == .okunuyor)
        #expect(m.konusmalar.last?.metin.hasPrefix("gele regenjas") == true)
    }

    /// Eski oturumun bitişi yeni okumayı bitirmez; güncelin bitişi düğmeyi "Dinle"ye döndürür.
    @Test func eskiOturumBitisiYokSayilir() {
        let (s, m) = kur([premium])
        s.sayfayiOku(sayfa, baslangic: 0)
        let eski = m.konusmalar[0].oturum
        s.duraklat()
        s.devam(sayfa)
        m.bitti?(eski)
        #expect(s.dinleme.durum == .okunuyor)
        m.bitti?(m.konusmalar.last!.oturum)
        #expect(s.dinleme.durum == .durgun)
    }

    /// Durdur hem sayfa okumasını hem kartın sesini bitirir; boştayken motora gitmez.
    @Test func durdurHepsiniBitirir() {
        let (s, m) = kur([premium])
        s.durdur()
        #expect(m.durdurmalar == 0)
        s.sayfayiOku(sayfa, baslangic: 0)
        s.durdur()
        #expect(s.dinleme.durum == .durgun)
        #expect(m.durdurmalar == 1)
        s.kelimeyiOku("de fiets")
        s.durdur()
        #expect(!s.kelimeOkunuyor)
        #expect(m.durdurmalar == 2)
    }

    /// Ses kaldırıldıysa "Devam et" konuşmaz, okuma durur ve rehber döner.
    @Test func sesKalkincaDevamRehberDoner() {
        let (s, m) = kur([premium])
        s.sayfayiOku(sayfa, baslangic: 0)
        s.duraklat()
        m.sesler = []
        s.sesleriYenile()
        #expect(s.devam(sayfa) == .sesYok)
        #expect(s.dinleme.durum == .durgun)
        #expect(m.konusmalar.count == 1)
    }

    /// Ses ve hız kalıcıyken `UserDefaults`'a yazılır ve oradan okunur; örnek/ekran modunda yalnız bellekte.
    @Test func sesVeHizAyari() {
        let d = gecici()
        let (s, _) = kur([basit, premium], kalici: true, ayarlar: d)
        #expect(s.hiz == .yavas)
        #expect(s.seciliSes?.id == "nl.premium")
        s.sesTercihi = "nl.basit"
        s.hiz = .normal
        #expect(d.string(forKey: Seslendirici.sesAnahtari) == "nl.basit")
        #expect(d.string(forKey: Seslendirici.hizAnahtari) == "normal")
        let (yeni, _) = kur([basit, premium], kalici: true, ayarlar: d)
        #expect(yeni.seciliSes?.id == "nl.basit")
        #expect(yeni.hiz == .normal)

        let bellek = gecici()
        let (b, _) = kur([basit, premium], kalici: false, ayarlar: d)
        #expect(b.hiz == .yavas)
        #expect(b.sesTercihi == nil)
        let (c, _) = kur([basit], kalici: false, ayarlar: bellek)
        c.hiz = .normal
        c.sesTercihi = "nl.basit"
        #expect(bellek.object(forKey: Seslendirici.hizAnahtari) == nil)
        #expect(bellek.object(forKey: Seslendirici.sesAnahtari) == nil)
    }

    /// Ekran görüntüsünün sessiz motoru: sesleri bayraktan gelir, ilk sözcüğün aralığını bir kez bildirir.
    @Test func sahteMotor() {
        #expect(SahteKonusmaMotoru.sesler(.yok).isEmpty)
        #expect(SesSecimi.rehber(SahteKonusmaMotoru.sesler(.basit)) == .dahaIyisiVar)
        #expect(SesSecimi.rehber(SahteKonusmaMotoru.sesler(.premium)) == nil)
        let s = Seslendirici(motor: SahteKonusmaMotoru(ornek: .premium), kalici: false, ayarlar: gecici())
        s.sayfayiOku(sayfa, baslangic: sira("regenjas"))
        #expect(s.dinleme.durum == .okunuyor)
        #expect(s.dinleme.okunan == sira("regenjas"))
        #expect(dinleDugmesi(s.dinleme.durum).ad == "Duraklat")
    }
}
#endif
