import Foundation

/// Bellekte ZIP okuyucu (EPUB için). Diske hiçbir şey yazılmaz, bu yüzden yol aşımı olmaz.
///
/// Arşiv bir kez `[UInt8]`'e çevrilir; her ofset ve uzunluk sınır denetiminden geçer.
/// Hazırlanmış bir arşiv hiçbir zaman çökertmez: sonuç ya veri ya da bir `EpubHatasi`dır.
/// Yalnız depolanmış (0) ve deflate (8) yöntemleri; ZIP64, çok diskli arşiv, şifreli kayıt
/// ve diğer yöntemler sakin bir hata verir. Sayaç (`toplamOkunan`) tuttuğu için sınıftır.
final class ZipArsivi {
    /// Kayıt adları merkez dizindeki sırayla (normalleştirilmiş: baştaki `/` yok, `\` → `/`).
    let adlar: [String]
    private let baytlar: [UInt8]
    private let kayitlar: [Kayit]
    /// Ad → aynı adlı ilk kaydın indisi; küçük harfli ad → o ada sahip ilk kayıt adı (`bul` O(1)).
    private let indisler: [String: Int]
    private let kucukAdlar: [String: String]
    private let toplamSinir: Int
    /// Bu arşivden şimdiye dek açılan (açılmak üzere ayrılan) toplam bayt.
    private(set) var toplamOkunan = 0

    private struct Kayit {
        let ad: String
        let bayrak: Int
        let yontem: Int
        let crc: UInt32
        let sikisik: Int
        let acik: Int
        let yerelOfset: Int
    }

    private static let eocdImzasi: UInt32 = 0x0605_4b50
    private static let merkezImzasi: UInt32 = 0x0201_4b50
    private static let yerelImza: UInt32 = 0x0403_4b50
    private static let zip64BulucuImzasi: UInt32 = 0x0706_4b50

    init(_ veri: Data, toplamSinir: Int = 64 << 20) throws(EpubHatasi) {
        let b = [UInt8](veri)
        baytlar = b
        self.toplamSinir = toplamSinir

        // EOCD: son 65.557 bayt (22 + en uzun yorum) içinde, sondan başa. Yorum uzunluğu
        // dosyanın sonuna tam oturan son EOCD seçilir.
        guard b.count >= 22 else { throw .zipDegil }
        var eocd: Int?
        let alt = max(0, b.count - 65_557)
        var i = b.count - 22
        while i >= alt {
            if Self.u32(b, i) == Self.eocdImzasi, i + 22 + Self.u16(b, i + 20) == b.count {
                eocd = i
                break
            }
            i -= 1
        }
        guard let e = eocd else { throw .zipDegil }

        // ZIP64 (bulucu ya da işaret değerleri) ve çok diskli arşiv desteklenmez.
        if e >= 20, Self.u32(b, e - 20) == Self.zip64BulucuImzasi { throw .desteklenmeyen }
        let kayitSayisi = Self.u16(b, e + 10)
        let dizinBoyu = Int(Self.u32(b, e + 12))
        let dizinOfseti = Int(Self.u32(b, e + 16))
        guard Self.u16(b, e + 8) != 0xFFFF, kayitSayisi != 0xFFFF,
              dizinBoyu != 0xFFFF_FFFF, dizinOfseti != 0xFFFF_FFFF else { throw .desteklenmeyen }
        guard Self.u16(b, e + 4) == 0, Self.u16(b, e + 6) == 0,
              Self.u16(b, e + 8) == kayitSayisi else { throw .desteklenmeyen }

        let dizinSonu = dizinOfseti + dizinBoyu
        guard dizinSonu <= e, kayitSayisi * 46 <= dizinBoyu else { throw .bozuk }

        var kayitlar: [Kayit] = []
        kayitlar.reserveCapacity(kayitSayisi)
        var p = dizinOfseti
        for _ in 0..<kayitSayisi {
            guard p + 46 <= dizinSonu, Self.u32(b, p) == Self.merkezImzasi else { throw .bozuk }
            let bayrak = Self.u16(b, p + 8)
            let adBoyu = Self.u16(b, p + 28)
            let ekBoyu = Self.u16(b, p + 30)
            let yorumBoyu = Self.u16(b, p + 32)
            let adBasi = p + 46
            let ekBasi = adBasi + adBoyu
            let sonraki = ekBasi + ekBoyu + yorumBoyu
            guard sonraki <= dizinSonu else { throw .bozuk }
            let sikisik = Self.u32(b, p + 20)
            let acik = Self.u32(b, p + 24)
            let yerel = Self.u32(b, p + 42)
            guard sikisik != 0xFFFF_FFFF, acik != 0xFFFF_FFFF, yerel != 0xFFFF_FFFF,
                  Self.u16(b, p + 34) != 0xFFFF,
                  !Self.zip64EkAlaniVar(b, ekBasi, ekBasi + ekBoyu) else { throw .desteklenmeyen }
            kayitlar.append(Kayit(
                ad: Self.adCoz(b[adBasi..<ekBasi], utf8: bayrak & 0x800 != 0),
                bayrak: bayrak, yontem: Self.u16(b, p + 10), crc: Self.u32(b, p + 16),
                sikisik: Int(sikisik), acik: Int(acik), yerelOfset: Int(yerel)))
            p = sonraki
        }
        self.kayitlar = kayitlar
        adlar = kayitlar.map(\.ad)
        var indisler: [String: Int] = [:], kucukAdlar: [String: String] = [:]
        for (i, ad) in adlar.enumerated() {
            if indisler[ad] == nil { indisler[ad] = i }
            let kucuk = ad.lowercased()
            if kucukAdlar[kucuk] == nil { kucukAdlar[kucuk] = ad }
        }
        self.indisler = indisler
        self.kucukAdlar = kucukAdlar
    }

    /// Önce birebir, sonra büyük/küçük harf duyarsız eşleşen kayıt adı.
    func bul(_ ad: String) -> String? {
        if indisler[ad] != nil { return ad }
        return kucukAdlar[ad.lowercased()]
    }

    /// Kaydın açık içeriği. Boyutlar merkez dizinden alınır (veri tanımlayıcılı kayıtlar da
    /// okunur). Açılan her kayıt `toplamOkunan`'a eklenir; `toplamSinir` aşılırsa `.cokBuyuk`.
    func veri(_ ad: String, enCok: Int = 16 << 20) throws(EpubHatasi) -> Data {
        guard let i = indisler[ad] else { throw .bozuk }
        let k = kayitlar[i]
        let b = baytlar

        // Yerel başlık: veri başlangıcı yerel başlığın kendi ad ve ek alan uzunluklarından.
        let o = k.yerelOfset
        guard o + 30 <= b.count, Self.u32(b, o) == Self.yerelImza else { throw .bozuk }
        let bas = o + 30 + Self.u16(b, o + 26) + Self.u16(b, o + 28)
        guard bas + k.sikisik <= b.count else { throw .bozuk }

        if (k.bayrak | Self.u16(b, o + 6)) & 1 != 0 { throw .sifreli }
        guard k.yontem == 0 || k.yontem == 8 else { throw .desteklenmeyen }
        guard k.acik <= enCok else { throw .cokBuyuk }
        guard toplamOkunan + k.acik <= toplamSinir else { throw .cokBuyuk }
        toplamOkunan += k.acik

        let girdi = Array(b[bas..<(bas + k.sikisik)])
        let cikti: [UInt8]
        if k.yontem == 0 {
            guard k.sikisik == k.acik else { throw .bozuk }
            cikti = girdi
        } else {
            do throws(EpubHatasi) {
                // Sınır bildirilen boyuttur: daha uzun akış boyutu yalanlar (`.bozuk`).
                cikti = try Inflate.ac(girdi, enCok: k.acik)
            } catch {
                throw .bozuk
            }
        }
        guard cikti.count == k.acik, crc32(cikti) == k.crc else { throw .bozuk }
        return Data(cikti)
    }

    // MARK: - Yardımcılar (çağıran sınırı denetler)

    private static func u16(_ b: [UInt8], _ i: Int) -> Int {
        Int(b[i]) | Int(b[i + 1]) << 8
    }

    private static func u32(_ b: [UInt8], _ i: Int) -> UInt32 {
        UInt32(b[i]) | UInt32(b[i + 1]) << 8 | UInt32(b[i + 2]) << 16 | UInt32(b[i + 3]) << 24
    }

    /// Ek alanda ZIP64 bloğu (kimlik 0x0001) var mı? Bloklar `[bas, son)` içinde yürünür;
    /// başlığı sığmayan kırık bir kuyruk yok sayılır.
    private static func zip64EkAlaniVar(_ b: [UInt8], _ bas: Int, _ son: Int) -> Bool {
        var q = bas
        while q + 4 <= son {
            if u16(b, q) == 0x0001 { return true }
            q += 4 + u16(b, q + 2)
        }
        return false
    }

    /// Bayrak 11 varsa UTF-8; yoksa önce UTF-8, olmazsa ISO Latin-1. Baştaki `/` atılır,
    /// `\` `/` olur.
    private static func adCoz(_ ham: ArraySlice<UInt8>, utf8: Bool) -> String {
        let metin: String
        if utf8 {
            metin = String(decoding: ham, as: UTF8.self)
        } else if let u = String(validating: ham, as: UTF8.self) {
            metin = u
        } else {
            metin = String(String.UnicodeScalarView(ham.map { Unicode.Scalar($0) }))
        }
        var ad = metin.replacingOccurrences(of: "\\", with: "/")
        while ad.hasPrefix("/") { ad.removeFirst() }
        return ad
    }
}
