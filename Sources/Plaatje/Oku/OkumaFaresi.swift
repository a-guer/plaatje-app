#if os(macOS)
/// Sayfadaki fare mantığı: hangi sözcüğün üstünde (sözcük ya da resmi), baloncuk hangisinde.
/// Görünümler bunu gözlemlemez: her değişiklik `degisti` ile sayfanın kendi durumuna yazılır;
/// sözcükler ve baloncuk yalnız o durumu okur (ekran görüntüsündeki sabit baloncuk da).
@MainActor
final class OkumaFaresi {
    /// Vurgulanan sözcük (fare sözcükte ya da resminde).
    private(set) var ustunde: Int? {
        didSet { if ustunde != oldValue { bildir() } }
    }
    /// Baloncuğu açık sözcük.
    private(set) var baloncuk: Int? {
        didSet {
            if let sabit, baloncuk != sabit { baloncuk = sabit; return }
            if baloncuk != oldValue { bildir() }
        }
    }
    /// Değişiklik bildirimi (vurgulanan, baloncuk); sayfa kendi durumuna yazar.
    var degisti: ((Int?, Int?) -> Void)?

    private func bildir() { degisti?(ustunde, baloncuk) }

    private var sozcukte: Int?
    private var resimde: Int?
    private var resimli: Set<Int> = []
    /// Tıklanan sözcük: fare ayrılana dek baloncuk yeniden açılmaz.
    private var bastirilan: Int?
    private var bekleme: Task<Void, Never>?
    private var ayrilis: Task<Void, Never>?
    /// Ekran görüntüsünde sabit açık baloncuk: fare olayları değiştiremez.
    private var sabit: Int?

    /// Baloncuk için bekleme (0,6 sn) ve ayrılış gecikmesi (80 ms).
    private let beklemeSuresi: Duration
    private let ayrilisSuresi: Duration

    init(bekleme: Duration = .milliseconds(600), ayrilis: Duration = .milliseconds(80)) {
        beklemeSuresi = bekleme
        ayrilisSuresi = ayrilis
    }

    /// Baloncuğu sabit açar (yalnız ekran görüntüsü kipi).
    func sabitle(_ id: Int?) {
        sabit = id
        baloncuk = id
    }

    func sozcuk(_ id: Int, _ ic: Bool, resimli r: Bool) {
        if r { resimli.insert(id) }
        if ic { sozcukte = id } else if sozcukte == id { sozcukte = nil }
        guncelle()
    }

    func resim(_ id: Int, _ ic: Bool) {
        resimli.insert(id)
        if ic { resimde = id } else if resimde == id { resimde = nil }
        guncelle()
    }

    /// Tıklama: bekleyen baloncuk iptal, açık baloncuk kapanır.
    func tiklandi(_ id: Int) {
        bekleme?.cancel()
        bastirilan = id
        baloncuk = nil
    }

    /// Üstüne kart açıldı: açık ya da bekleyen baloncuk kapanır; tıklamadaki gibi fare sözcükten
    /// ayrılana dek yeniden açılmaz.
    func kapat() {
        bekleme?.cancel()
        bastirilan = ustunde
        baloncuk = nil
    }

    func sifirla() {
        bekleme?.cancel()
        ayrilis?.cancel()
        sozcukte = nil
        resimde = nil
        ustunde = nil
        baloncuk = nil
    }

    /// Sözcükten resme geçerken kısa kopuş baloncuğu kapatmasın diye ayrılış 80 ms gecikir.
    private func guncelle() {
        let hedef = sozcukte ?? resimde
        if let hedef {
            ayrilis?.cancel()
            guard hedef != ustunde else { return }
            gir(hedef)
        } else {
            ayrilis?.cancel()
            let sure = ayrilisSuresi
            ayrilis = Task { @MainActor [weak self] in
                try? await Task.sleep(for: sure)
                guard !Task.isCancelled, let self, self.sozcukte == nil, self.resimde == nil else { return }
                self.bekleme?.cancel()
                self.ustunde = nil
                self.bastirilan = nil
                self.baloncuk = nil
            }
        }
    }

    private func gir(_ id: Int) {
        bekleme?.cancel()
        if bastirilan != id { bastirilan = nil }
        ustunde = id
        if baloncuk != id { baloncuk = nil }
        guard resimli.contains(id), bastirilan == nil else { return }
        let sure = beklemeSuresi
        bekleme = Task { @MainActor [weak self] in
            try? await Task.sleep(for: sure)
            guard !Task.isCancelled, let self, self.ustunde == id, self.bastirilan == nil else { return }
            self.baloncuk = id
        }
    }
}
#endif
