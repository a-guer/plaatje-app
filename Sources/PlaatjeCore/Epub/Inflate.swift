/// RFC 1951 DEFLATE açıcı (ham akış; zlib/gzip başlığı yok). Saf Swift, zlib'siz.
///
/// Depolanmış, sabit Huffman ve dinamik Huffman bloklarını açar. Bütün çıktı bellekte
/// tutulduğundan 32 KB'lık pencere kendiliğinden desteklenir. Çıktı hiçbir zaman `enCok`'u
/// aşmaz: bir bayt daha yazılacaksa hemen `.cokBuyuk`. Erken biten akış, blok türü 3,
/// geçersiz kod ya da çıktının başından gerideki mesafe `.bozuk` verir.
enum Inflate {
    static func ac(_ girdi: [UInt8], enCok: Int) throws(EpubHatasi) -> [UInt8] {
        var a = Acici(girdi: girdi, enCok: enCok)
        try a.calistir()
        return a.cikti
    }
}

/// IEEE CRC-32 (zlib, ZIP), tablo ile.
func crc32(_ b: [UInt8]) -> UInt32 {
    var c: UInt32 = 0xFFFF_FFFF
    for x in b {
        c = crcTablosu[Int((c ^ UInt32(x)) & 0xFF)] ^ (c >> 8)
    }
    return c ^ 0xFFFF_FFFF
}

private let crcTablosu: [UInt32] = (0..<256).map { (n: UInt32) -> UInt32 in
    var c = n
    for _ in 0..<8 {
        c = c & 1 != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1
    }
    return c
}

// MARK: - Huffman

/// Kanonik Huffman kodu: her uzunluktaki kod sayısı ve koda göre sıralı semboller (puff.c).
private struct Huffman {
    static let enUzun = 15
    var sayilar = [Int](repeating: 0, count: Huffman.enUzun + 1)
    var semboller: [Int]
    /// 0: tam; > 0: eksik (bazı kodlar kullanılmıyor); < 0: aşırı dolu (geçersiz).
    let kalan: Int

    init(_ uzunluklar: ArraySlice<Int>) {
        semboller = [Int](repeating: 0, count: uzunluklar.count)
        for u in uzunluklar { sayilar[u] += 1 }
        var kalan = 1
        for u in 1...Huffman.enUzun {
            kalan <<= 1
            kalan -= sayilar[u]
            if kalan < 0 { break }
        }
        self.kalan = kalan
        guard kalan >= 0 else { return }
        var ofsetler = [Int](repeating: 0, count: Huffman.enUzun + 1)
        for u in 1..<Huffman.enUzun { ofsetler[u + 1] = ofsetler[u] + sayilar[u] }
        for (i, u) in uzunluklar.enumerated() where u != 0 {
            semboller[ofsetler[u]] = i
            ofsetler[u] += 1
        }
    }

    /// Yalnız tek bir kodu (uzunluk 1) olan eksik kod: RFC 1951 izin verir.
    var tekKodlu: Bool { sayilar[0] + sayilar[1] == semboller.count }
}

private let sabitUzunluk: Huffman = {
    var u = [Int](repeating: 8, count: 288)
    for i in 144..<256 { u[i] = 9 }
    for i in 256..<280 { u[i] = 7 }
    return Huffman(u[...])
}()

/// 32 sembol: 30 ve 31 kodlanabilir ama geçersizdir.
private let sabitMesafe = Huffman([Int](repeating: 5, count: 32)[...])

private let uzunlukTabani = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
                             35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
private let uzunlukEki = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
                          3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
private let mesafeTabani = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
                            257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145,
                            8193, 12289, 16385, 24577]
private let mesafeEki = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
                         7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]
/// Kod uzunluğu kodunun uzunluklarının akıştaki sırası.
private let kodUzunluguSirasi = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]

// MARK: - Açıcı

private struct Acici {
    let girdi: [UInt8]
    let enCok: Int
    var cikti: [UInt8] = []
    private var konum = 0
    private var bitTamponu = 0
    private var bitSayisi = 0

    init(girdi: [UInt8], enCok: Int) {
        self.girdi = girdi
        self.enCok = max(0, enCok)
        // Sınırın tamamı baştan ayrılmaz: bomba girdisi büyük bir ayırmaya yol açmasın.
        cikti.reserveCapacity(min(self.enCok, max(girdi.count, 1) * 4))
    }

    mutating func calistir() throws(EpubHatasi) {
        var son = false
        while !son {
            son = try bitler(1) == 1
            switch try bitler(2) {
            case 0: try depolanmis()
            case 1: try sikistirilmis(sabitUzunluk, sabitMesafe)
            case 2:
                let (u, m) = try dinamikKodlar()
                try sikistirilmis(u, m)
            default: throw .bozuk
            }
        }
    }

    /// `n` bit (0–16), en düşük bit önce. Her bayt erişimi sınır denetimlidir.
    private mutating func bitler(_ n: Int) throws(EpubHatasi) -> Int {
        while bitSayisi < n {
            guard konum < girdi.count else { throw .bozuk }
            bitTamponu |= Int(girdi[konum]) << bitSayisi
            konum += 1
            bitSayisi += 8
        }
        let deger = bitTamponu & ((1 << n) - 1)
        bitTamponu >>= n
        bitSayisi -= n
        return deger
    }

    private mutating func yaz(_ b: UInt8) throws(EpubHatasi) {
        guard cikti.count < enCok else { throw .cokBuyuk }
        cikti.append(b)
    }

    private mutating func depolanmis() throws(EpubHatasi) {
        // Bayt sınırına hizala: tamponda kalan (< 8) bit atılır.
        bitTamponu = 0
        bitSayisi = 0
        guard konum + 4 <= girdi.count else { throw .bozuk }
        let uzunluk = Int(girdi[konum]) | Int(girdi[konum + 1]) << 8
        let tumleyen = Int(girdi[konum + 2]) | Int(girdi[konum + 3]) << 8
        konum += 4
        guard uzunluk == ~tumleyen & 0xFFFF else { throw .bozuk }
        guard konum + uzunluk <= girdi.count else { throw .bozuk }
        guard cikti.count + uzunluk <= enCok else { throw .cokBuyuk }
        cikti.append(contentsOf: girdi[konum..<(konum + uzunluk)])
        konum += uzunluk
    }

    /// Bir sembol: kod bit bit okunur, her uzunlukta o uzunluğun kod aralığına bakılır.
    private mutating func coz(_ h: Huffman) throws(EpubHatasi) -> Int {
        var kod = 0, ilk = 0, indis = 0
        for u in 1...Huffman.enUzun {
            kod |= try bitler(1)
            let sayi = h.sayilar[u]
            if kod - sayi < ilk { return h.semboller[indis + (kod - ilk)] }
            indis += sayi
            ilk = (ilk + sayi) << 1
            kod <<= 1
        }
        throw .bozuk
    }

    private mutating func sikistirilmis(_ uzunlukKodu: Huffman, _ mesafeKodu: Huffman) throws(EpubHatasi) {
        while true {
            let sembol = try coz(uzunlukKodu)
            if sembol < 256 {
                try yaz(UInt8(sembol))
            } else if sembol == 256 {
                return
            } else {
                let i = sembol - 257
                guard i < uzunlukTabani.count else { throw .bozuk }
                let uzunluk = uzunlukTabani[i] + (try bitler(uzunlukEki[i]))
                let m = try coz(mesafeKodu)
                guard m < mesafeTabani.count else { throw .bozuk }
                let mesafe = mesafeTabani[m] + (try bitler(mesafeEki[m]))
                guard mesafe <= cikti.count else { throw .bozuk }
                guard cikti.count + uzunluk <= enCok else { throw .cokBuyuk }
                // Örtüşen kopya (mesafe < uzunluk) bayt bayt doğru tekrarlar.
                var kaynak = cikti.count - mesafe
                for _ in 0..<uzunluk {
                    cikti.append(cikti[kaynak])
                    kaynak += 1
                }
            }
        }
    }

    private mutating func dinamikKodlar() throws(EpubHatasi) -> (Huffman, Huffman) {
        let uzunlukSayisi = try bitler(5) + 257
        let mesafeSayisi = try bitler(5) + 1
        let kodSayisi = try bitler(4) + 4
        guard uzunlukSayisi <= 286, mesafeSayisi <= 30 else { throw .bozuk }

        var kl = [Int](repeating: 0, count: 19)
        for i in 0..<kodSayisi { kl[kodUzunluguSirasi[i]] = try bitler(3) }
        let kodKodu = Huffman(kl[...])
        guard kodKodu.kalan == 0 else { throw .bozuk }

        let toplam = uzunlukSayisi + mesafeSayisi
        var u = [Int](repeating: 0, count: toplam)
        var i = 0
        while i < toplam {
            var sembol = try coz(kodKodu)
            if sembol < 16 {
                u[i] = sembol
                i += 1
                continue
            }
            var tekrar: Int
            switch sembol {
            case 16:
                guard i > 0 else { throw .bozuk }
                sembol = u[i - 1]
                tekrar = 3 + (try bitler(2))
            case 17:
                sembol = 0
                tekrar = 3 + (try bitler(3))
            default:
                sembol = 0
                tekrar = 11 + (try bitler(7))
            }
            guard i + tekrar <= toplam else { throw .bozuk }
            while tekrar > 0 {
                u[i] = sembol
                i += 1
                tekrar -= 1
            }
        }
        // Blok sonu kodu olmadan blok bitemez.
        guard u[256] != 0 else { throw .bozuk }

        let uzunlukKodu = Huffman(u[..<uzunlukSayisi])
        guard uzunlukKodu.kalan == 0 || (uzunlukKodu.kalan > 0 && uzunlukKodu.tekKodlu) else { throw .bozuk }
        let mesafeKodu = Huffman(u[uzunlukSayisi...])
        guard mesafeKodu.kalan == 0 || (mesafeKodu.kalan > 0 && mesafeKodu.tekKodlu) else { throw .bozuk }
        return (uzunlukKodu, mesafeKodu)
    }
}
