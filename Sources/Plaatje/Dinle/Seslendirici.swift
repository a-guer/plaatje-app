#if os(macOS)
import AVFoundation
import Foundation
import Observation
import PlaatjeCore

// Dinle'nin sistem yapıştırıcısı (K3): konuşma motoru protokolü, AVSpeechSynthesizer motoru, ekran
// görüntüsünün sessiz motoru ve okuyucunun tek ses sahibi `Seslendirici`. Kararlar çekirdektedir:
// oturumlar ve vurgu `Dinleme`/`KonusmaHaritasi`, ses ve rehber `SesSecimi`, hız `KonusmaHizi`.

/// Konuşma motoru. Her `konus` bir oturum numarası taşır; motor her geri çağrıyla bu numarayı geri
/// verir (R3-13). `konus` süren konuşmayı keser (kuyruk yoktur).
@MainActor
protocol KonusmaMotoru: AnyObject {
    var sesler: [SesBilgisi] { get }
    func konus(_ metin: String, oturum: UInt64, sesKimligi: String?, hiz: Float)
    func durdur()
    /// (oturum, UTF-16 konumu, UTF-16 uzunluğu): o aralık birazdan okunacak.
    var aralikGeldi: ((UInt64, Int, Int) -> Void)? { get set }
    /// Oturumun metni sonuna dek okundu. Kesilen (durdurulan ya da yenisiyle değiştirilen) oturum çağırmaz.
    var bitti: ((UInt64) -> Void)? { get set }
}

// MARK: - AVSpeechSynthesizer

/// Mac'in kendi sesleriyle konuşur. Temsilci çağrıları herhangi bir iş parçacığında gelebilir:
/// `nonisolated` alınır, ana aktöre `Task { @MainActor in … }` ile geçer. Geçişlerin sırası garanti
/// edilmez; koruma oturum numarasıdır (`Dinleme` eski oturumu yok sayar).
@MainActor
final class AVKonusmaMotoru: NSObject, KonusmaMotoru, AVSpeechSynthesizerDelegate {
    private let sentezleyici: AVSpeechSynthesizer
    /// Konuşulan ya da sırada bekleyen sözce → oturum. Sözce bitene ya da kesilene dek güçlü tutulur:
    /// kimliği (bellek adresi) bu sürede başka bir sözceye geçemez.
    private var oturumlar: [ObjectIdentifier: (sozce: AVSpeechUtterance, oturum: UInt64)] = [:]
    /// Son `konus`: temsilci bir kez bile başka bir sözce örneği verirse (eşleme bulunamaz) metin
    /// tutuyorsa bu oturuma düşülür; vurgu kaybolmaz, düğme "Duraklat"ta takılı kalmaz.
    private var son: (metin: String, oturum: UInt64)?

    var aralikGeldi: ((UInt64, Int, Int) -> Void)?
    var bitti: ((UInt64) -> Void)?

    init(sentezleyici: AVSpeechSynthesizer = AVSpeechSynthesizer()) {
        self.sentezleyici = sentezleyici
        super.init()
        sentezleyici.delegate = self
    }

    var sesler: [SesBilgisi] {
        AVSpeechSynthesisVoice.speechVoices().map { v in
            SesBilgisi(id: v.identifier, ad: v.name, dil: v.language, kalite: Self.kalite(v.quality))
        }
    }

    private static func kalite(_ q: AVSpeechSynthesisVoiceQuality) -> SesKalitesi {
        switch q {
        case .premium: .premium
        case .enhanced: .gelismis
        case .default: .varsayilan
        @unknown default: .varsayilan
        }
    }

    func konus(_ metin: String, oturum: UInt64, sesKimligi: String?, hiz: Float) {
        // AVSpeechSynthesizer sözceleri sıraya koyar: yeni istek süreni hemen keser.
        if sentezleyici.isSpeaking || sentezleyici.isPaused { sentezleyici.stopSpeaking(at: .immediate) }
        let sozce = AVSpeechUtterance(string: metin)
        sozce.voice = sesKimligi.flatMap { AVSpeechSynthesisVoice(identifier: $0) }
            ?? AVSpeechSynthesisVoice(language: "nl-NL")
        sozce.rate = hiz
        oturumlar[ObjectIdentifier(sozce)] = (sozce, oturum)
        son = (metin, oturum)
        sentezleyici.speak(sozce)
    }

    /// Sözcük sınırında durur (duraklatma da budur: "Devam et" yeni bir istekle sürer, K3).
    func durdur() {
        sentezleyici.stopSpeaking(at: .word)
    }

    private func yedek(_ metin: String) -> UInt64? {
        guard let son, son.metin == metin else { return nil }
        return son.oturum
    }

    private func aralik(_ kimlik: ObjectIdentifier, _ metin: String, _ konum: Int, _ uzunluk: Int) {
        guard let o = oturumlar[kimlik]?.oturum ?? yedek(metin) else { return }
        aralikGeldi?(o, konum, uzunluk)
    }

    private func sonlandi(_ kimlik: ObjectIdentifier, _ metin: String, bitti tamam: Bool) {
        guard let o = oturumlar.removeValue(forKey: kimlik)?.oturum ?? yedek(metin) else { return }
        if son?.oturum == o { son = nil }
        if tamam { bitti?(o) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       willSpeakRangeOfSpeechString characterRange: NSRange,
                                       utterance: AVSpeechUtterance) {
        let kimlik = ObjectIdentifier(utterance), metin = utterance.speechString
        let konum = characterRange.location, uzunluk = characterRange.length
        Task { @MainActor [weak self] in self?.aralik(kimlik, metin, konum, uzunluk) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let kimlik = ObjectIdentifier(utterance), metin = utterance.speechString
        Task { @MainActor [weak self] in self?.sonlandi(kimlik, metin, bitti: true) }
    }

    /// Kesilen sözce hiçbir şey çağırmaz; yalnız eşlemesi silinir.
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let kimlik = ObjectIdentifier(utterance), metin = utterance.speechString
        Task { @MainActor [weak self] in self?.sonlandi(kimlik, metin, bitti: false) }
    }
}

// MARK: - Ekran görüntüsü motoru

/// Ekran görüntüsü modunun motoru: ses çıkarmaz. Sesleri `--sesler yok|basit|premium` bayrağından
/// gelir (bayrak yoksa premium). Konuşma "başlayınca" ilk sözcüğün aralığını bir kez bildirir (gerçek
/// motorun ilk geri çağrısı gibi); bitmez, böylece okuma durumu görüntüde sabit kalır.
@MainActor
final class SahteKonusmaMotoru: KonusmaMotoru {
    let sesler: [SesBilgisi]
    var aralikGeldi: ((UInt64, Int, Int) -> Void)?
    var bitti: ((UInt64) -> Void)?

    init(ornek: SesOrnegi) {
        sesler = Self.sesler(ornek)
    }

    static func sesler(_ ornek: SesOrnegi) -> [SesBilgisi] {
        switch ornek {
        case .yok: []
        case .basit: [SesBilgisi(id: "ornek.nl-NL.basit", ad: "Xander", dil: "nl-NL", kalite: .varsayilan)]
        case .premium: [SesBilgisi(id: "ornek.nl-NL.premium", ad: "Xander", dil: "nl-NL", kalite: .premium)]
        }
    }

    func konus(_ metin: String, oturum: UInt64, sesKimligi: String?, hiz: Float) {
        guard let bas = metin.firstIndex(where: \.isLetter) else { return }
        let son = metin[bas...].firstIndex { !$0.isLetter } ?? metin.endIndex
        let aralik = NSRange(bas..<son, in: metin)
        aralikGeldi?(oturum, aralik.location, aralik.length)
    }

    func durdur() {}
}

// MARK: - Seslendirici

/// Okuyucunun ve kartın tek ses sahibi. Sayfa okuması `Dinleme` durum makinesindedir; kartın tek
/// atımlık sesi (R3-30) kendi oturum numarasıyla konuşur ve geri çağrıları `dinleme`'ye gitmez.
/// Ses ve hız `UserDefaults`'tadır (`sesKimligi`, `konusmaHizi`); örnek ve ekran modunda yalnız bellekte.
@MainActor @Observable
final class Seslendirici {
    static let sesAnahtari = "sesKimligi"
    static let hizAnahtari = "konusmaHizi"
    /// Ayarlar'daki "Dene" düğmesinin cümlesi.
    static let denemeCumlesi = "Goedemorgen! Zullen we samen lezen?"

    @ObservationIgnored private let motor: any KonusmaMotoru
    @ObservationIgnored private let kalici: Bool
    @ObservationIgnored private let ayarlar: UserDefaults

    private(set) var dinleme = Dinleme()
    private(set) var sesler: [SesBilgisi]
    /// Kartın (ya da "Dene"nin) tek atımlık sesi sürüyor.
    private(set) var kelimeOkunuyor = false
    /// Kullanıcının seçtiği ses kimliği (listede yoksa `SesSecimi.sec` ilk Hollandaca sesi alır).
    var sesTercihi: String? {
        didSet { if kalici { ayarlar.set(sesTercihi, forKey: Self.sesAnahtari) } }
    }
    var hiz: KonusmaHizi {
        didSet { if kalici { ayarlar.set(hiz.rawValue, forKey: Self.hizAnahtari) } }
    }

    /// Süren tek atımlık konuşmanın oturumu.
    @ObservationIgnored private var kelimeOturumu: UInt64?
    /// Tek atımlık oturumların numaraları sayfa oturumlarınınkinden (1, 2, …) ayrı bir aralıktadır.
    @ObservationIgnored private var kelimeSayaci: UInt64 = 1 << 63

    var rehber: SesRehberi? { SesSecimi.rehber(sesler) }
    var hollandacaSesler: [SesBilgisi] { SesSecimi.hollandacaSesler(sesler) }
    var seciliSes: SesBilgisi? { SesSecimi.sec(sesler, tercih: sesTercihi) }

    /// `kalici: false` (örnek ve ekran modu): ses ve hız varsayılanla başlar, yalnız bellekte değişir.
    init(motor: any KonusmaMotoru, kalici: Bool = true, ayarlar: UserDefaults = .standard) {
        self.motor = motor
        self.kalici = kalici
        self.ayarlar = ayarlar
        sesler = motor.sesler
        sesTercihi = kalici ? ayarlar.string(forKey: Self.sesAnahtari) : nil
        hiz = kalici ? (ayarlar.string(forKey: Self.hizAnahtari).flatMap(KonusmaHizi.init(rawValue:)) ?? .varsayilan)
            : .varsayilan
        motor.aralikGeldi = { [weak self] oturum, konum, uzunluk in
            self?.aralikGeldi(oturum, konum, uzunluk)
        }
        motor.bitti = { [weak self] oturum in self?.bittiGeldi(oturum) }
    }

    // MARK: Sayfa

    /// Hollandaca ses yoksa konuşmaz ve `.sesYok` döner (görünüm rehberi açar). Okunacak sözcük yoksa
    /// (başlıktan ibaret sayfa, yalnız noktalama) sessizce hiçbir şey yapmaz. Başladıysa nil.
    @discardableResult
    func sayfayiOku(_ belirtecler: [Belirtec], baslangic: Int) -> SesRehberi? {
        if rehber == .sesYok { return .sesYok }
        var d = dinleme
        guard let istek = d.basla(belirtecler: belirtecler, baslangic: baslangic) else { return nil }
        konus(istek, dinleme: d)
        return nil
    }

    /// Duraklatılmış okumayı kalınan sözcükten yeni bir istekle sürdürür (K3). Ses kaldırıldıysa okuma
    /// durur ve `.sesYok` döner; okunacak sözcük kalmadıysa okuma durgun olur.
    @discardableResult
    func devam(_ belirtecler: [Belirtec]) -> SesRehberi? {
        guard dinleme.durum == .duraklatildi else { return nil }
        if rehber == .sesYok {
            durdur()
            return .sesYok
        }
        var d = dinleme
        guard let istek = d.devam(belirtecler: belirtecler) else {
            ata(d)
            return nil
        }
        konus(istek, dinleme: d)
        return nil
    }

    /// Okunan sözcük korunur; düğme "Devam et" der.
    func duraklat() {
        guard dinleme.durum == .okunuyor else { return }
        var d = dinleme
        d.duraklat()
        ata(d)
        motor.durdur()
    }

    /// Sayfa okumasını ve tek atımlık sesi bitirir (sayfa çevrilince, metin değişince, Oku'dan çıkınca).
    func durdur() {
        let sesVardi = dinleme.durum == .okunuyor || kelimeOturumu != nil
        var d = dinleme
        d.durdur()
        ata(d)
        kelimeyiBirak()
        if sesVardi { motor.durdur() }
    }

    // MARK: Tek atımlık ses

    /// Kartın ses düğmesi (R3-30): sayfa okunuyorsa önce duraklatılır ve duraklatılmış kalır. Kendi oturum
    /// numarasıyla konuşur; geri çağrıları `dinleme`'ye gitmez. Ses yoksa `.sesYok`, konuştuysa nil.
    @discardableResult
    func kelimeyiOku(_ metin: String) -> SesRehberi? {
        if rehber == .sesYok { return .sesYok }
        duraklat()
        kelimeSayaci &+= 1
        kelimeOturumu = kelimeSayaci
        kelimeOkunuyor = true
        motor.konus(metin, oturum: kelimeSayaci, sesKimligi: seciliSes?.id, hiz: hiz.oran)
        return nil
    }

    /// Ayarlar'daki "Dene": seçili ses ve hızla deneme cümlesi.
    @discardableResult
    func dene() -> SesRehberi? { kelimeyiOku(Self.denemeCumlesi) }

    // MARK: Sesler

    /// Uygulama öne gelince: kullanıcı Sistem Ayarları'ndan ses indirip döndüyse ses kendiliğinden bulunur.
    func sesleriYenile() {
        let yeni = motor.sesler
        if yeni != sesler { sesler = yeni }
    }

    // MARK: İç

    /// Sayfa oturumunu kurar ve motora verir. Motor geri çağrıyı hemen verebilir: durum önce yazılır.
    private func konus(_ istek: KonusmaIstegi, dinleme d: Dinleme) {
        kelimeyiBirak()
        ata(d)
        motor.konus(istek.metin, oturum: istek.oturum, sesKimligi: seciliSes?.id, hiz: hiz.oran)
    }

    /// Gözlemciler yalnız gerçek değişiklikte uyanır.
    private func ata(_ d: Dinleme) {
        if d != dinleme { dinleme = d }
    }

    /// Tek atımlık ses yenisiyle değiştirildi ya da durduruldu: motor onun için artık çağırmaz.
    private func kelimeyiBirak() {
        kelimeOturumu = nil
        if kelimeOkunuyor { kelimeOkunuyor = false }
    }

    private func aralikGeldi(_ oturum: UInt64, _ konum: Int, _ uzunluk: Int) {
        guard oturum < 1 << 63 else { return }
        var d = dinleme
        d.aralik(oturum: oturum, utf16Konum: konum, uzunluk: uzunluk)
        ata(d)
    }

    private func bittiGeldi(_ oturum: UInt64) {
        if oturum >= 1 << 63 {
            if oturum == kelimeOturumu { kelimeyiBirak() }
            return
        }
        var d = dinleme
        d.bitti(oturum: oturum)
        ata(d)
    }
}
#endif
