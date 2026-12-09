#if os(macOS)
/// Rasterleştiricinin iş sırası (arayüzsüz, sınanabilir).
///
/// - En son istenen önce alınır (LIFO): ekranda yeni görünen resimler, çoktan kaybolmuş
///   olanlardan önce çizilir. Sırada bekleyen bir anahtar yeniden istenirse öne geçer.
/// - Her anahtar için kaç çağıranın beklediği sayılır. Son çağıran vazgeçince anahtar sıradan
///   çıkar; başka çağıran bekliyorsa ya da iş zaten sürüyorsa kalır.
struct CizimSirasi<Anahtar: Hashable> {
    /// Sonu en yeni istek.
    private var sira: [Anahtar] = []
    private var istekSayisi: [Anahtar: Int] = [:]
    private var suruyor: Set<Anahtar> = []

    var bos: Bool { sira.isEmpty && suruyor.isEmpty }

    func bekleyen(_ a: Anahtar) -> Int { istekSayisi[a] ?? 0 }

    /// Bir çağıran ekler. Yeni bir iş açıldıysa true (sırada ya da sürüyorsa false).
    mutating func iste(_ a: Anahtar) -> Bool {
        istekSayisi[a, default: 0] += 1
        if suruyor.contains(a) { return false }
        if let i = sira.firstIndex(of: a) {
            sira.remove(at: i)
            sira.append(a)
            return false
        }
        sira.append(a)
        return true
    }

    /// Bir çağıran vazgeçer. Anahtar sıradan çıktıysa true.
    mutating func vazgec(_ a: Anahtar) -> Bool {
        guard let n = istekSayisi[a] else { return false }
        if n > 1 {
            istekSayisi[a] = n - 1
            return false
        }
        istekSayisi[a] = nil
        guard let i = sira.firstIndex(of: a) else { return false }
        sira.remove(at: i)
        return true
    }

    /// En yeniden başlayarak `uygun` olan en çok `enFazla` anahtarı alır ve "sürüyor" işaretler.
    mutating func al(enFazla: Int, uygun: (Anahtar) -> Bool = { _ in true }) -> [Anahtar] {
        var alinan: [Anahtar] = []
        var i = sira.count - 1
        while i >= 0, alinan.count < enFazla {
            let a = sira[i]
            if uygun(a) {
                alinan.append(a)
                sira.remove(at: i)
                suruyor.insert(a)
            }
            i -= 1
        }
        return alinan
    }

    /// İş bitti (başarılı ya da değil): bekleyenler yanıtlandı.
    mutating func bitti(_ a: Anahtar) {
        suruyor.remove(a)
        istekSayisi[a] = nil
    }

    /// Süren iş bir kez daha denenecek: bekleyen sayısı korunur, en öne konur.
    mutating func yenidenSirala(_ a: Anahtar) {
        suruyor.remove(a)
        sira.removeAll { $0 == a }
        sira.append(a)
    }
}
#endif
