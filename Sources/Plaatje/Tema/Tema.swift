#if os(macOS)
import AppKit
import CoreText
import SwiftUI

/// Renkler, yazı tipleri, köşeler ve hareket. Değerler tuvalden (docs/tasarim/tuval) alındı.
enum Tema {

    // MARK: Renk

    enum Renk {
        static var kagit: Color { ikili(0xF4EFE6, 0x1C1F22) }
        static var murekkep: Color { ikili(0x23302A, 0xECE6DA) }
        static var ikincil: Color { ikili(0x3E4A44, 0xC4BDB0) }
        static var soluk: Color { ikili(0x4A5650, 0xA39C90) }
        static var de: Color { ikili(0x2F6FC6, 0x6FA3EC) }
        static var het: Color { ikili(0xB5541F, 0xE0895A) }
        static var zemin: Color { ikili(0xEDE6D8, 0x15181A) }
        static var sicakParilti: Color { ikili(0xF7D9B8, 0x3B2F24) }
        static var lilaParilti: Color { ikili(0xD6CDEB, 0x2B2739) }
        static var maviParilti: Color { ikili(0xCFE0F0, 0x1E2A36) }
        /// Kenar çubuğunda seçili satır: açıkta beyaz %85.
        static var secili: Color { ikili(0xFFFFFF, 0xFFFFFF, acikAlfa: 0.85, koyuAlfa: 0.14) }
        /// İki parçalı seçimin (Asıl / Kolay) seçili parçası: açıkta beyaz %90; koyuda mürekkep okunur
        /// kalsın diye beyaz %16.
        static var seciliParca: Color { ikili(0xFFFFFF, 0xFFFFFF, acikAlfa: 0.90, koyuAlfa: 0.16) }
        /// Kart yüzeyi: açıkta beyaz %72 (tuvaldeki metin kartı).
        static var kartYuzeyi: Color { ikili(0xFFFFFF, 0xFFFFFF, acikAlfa: 0.72, koyuAlfa: 0.07) }
        /// Kitaplık'taki bağlantı alanının zemini: açıkta beyaz %90 (tuval); koyuda açık yazı okunur kalsın
        /// diye beyaz %8.
        static var baglantiZemini: Color { ikili(0xFFFFFF, 0xFFFFFF, acikAlfa: 0.9, koyuAlfa: 0.08) }
        /// Kelime kartının cam tonu: tuvaldeki sütlü beyaz cam (açıkta beyaz %40), koyuda koyu kâğıt %35.
        static var kartCami: Color { ikili(0xFFFFFF, 0x1C1F22, acikAlfa: 0.40, koyuAlfa: 0.35) }
        /// Belirgin düğme dolgusu: açıkta mürekkep; koyuda beyaz yazı okunur kalsın diye koyu yeşil
        /// (#4F7464: koyu zeminde 3:1 üstü, beyaz yazıyla 4,5:1 üstü).
        static var dugme: Color { ikili(0x23302A, 0x4F7464) }
        /// Kitaplık kapaklarının yumuşak zeminleri (tuvaldeki altı pastel); koyuda kısık karşılıkları.
        static func kapak(_ sira: Int) -> Color {
            let ciftler: [(UInt32, UInt32)] = [
                (0xDCE8F4, 0x233140), (0xE4DDF2, 0x2C283D), (0xF6E3CF, 0x3A2F24),
                (0xDDEBDD, 0x243328), (0xF3DCD6, 0x392A27), (0xF7EBC9, 0x37321F),
            ]
            let (acik, koyu) = ciftler[((sira % ciftler.count) + ciftler.count) % ciftler.count]
            return ikili(acik, koyu)
        }
        static var kapakSayisi: Int { 6 }
        /// Çizimlerin kâğıdı (açık krem, görünümden bağımsız): resim çerçeveleri resimle bütünleşir.
        static var resimKagidi: Color { ikili(0xF4EFE6, 0xF4EFE6) }
        /// Kapak resimlerinin dış halkası (tuvaldeki `#FFFDF8`), görünümden bağımsız.
        static var halka: Color { ikili(0xFFFDF8, 0xFFFDF8) }
        /// Oku'nun kâğıt sayfası: açıkta tuvaldeki `#FFFDF8`, koyuda koyu kâğıt.
        static var sayfa: Color { ikili(0xFFFDF8, 0x1C1F22) }
        /// Ayrık parçacığın noktalı alt çizgisi ve artikelsiz sözcüklerin halkası (tuvaldeki `#8A938D`).
        static var notr: Color { ikili(0x8A938D, 0x7D857F) }
        /// 0,5 pt ayırıcılar: mürekkep %8.
        static var ayirici: Color { murekkep.opacity(0.08) }

        private static func ikili(_ acik: UInt32, _ koyu: UInt32,
                                  acikAlfa: CGFloat = 1, koyuAlfa: CGFloat = 1) -> Color {
            Color(nsColor: NSColor(name: nil) { gorunum in
                gorunum.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                    ? NSColor(onaltilik: koyu, alfa: koyuAlfa)
                    : NSColor(onaltilik: acik, alfa: acikAlfa)
            })
        }
    }

    // MARK: Köşe

    enum Kose {
        /// Büyük yüzeyler (kenar çubuğu, kâğıt, getirme kartı).
        static let yuzey: CGFloat = 26
        /// Kartlar (Kitaplık metin kartı).
        static let kart: CGFloat = 18
        /// Çipler.
        static let cip: CGFloat = 12
        /// Kenar çubuğu satırı: 26 pt yüzeyin 12 pt içinde eşmerkezli.
        static let satir: CGFloat = 14
    }

    // MARK: Hareket

    enum Hareket {
        /// Temel yay.
        static var yay: Animation { .spring(response: 0.35, dampingFraction: 0.85) }
        /// "Hareketi azalt" açıkken yay yerine solma.
        static var solma: Animation { .easeInOut(duration: 0.2) }
        static func uygun(_ hareketiAzalt: Bool) -> Animation { hareketiAzalt ? solma : yay }
        /// Fareyle üstüne gelme / basılma geri bildirimi.
        static var dokunus: Animation { .easeOut(duration: 0.12) }
    }

    // MARK: Yazı

    enum Yazi {
        /// Okuma metni: Newsreader; optik boyut punto boyutunu izler.
        static func okuma(_ boyut: CGFloat, agirlik: CGFloat = 400, italik: Bool = false) -> Font {
            Tema.degisken(italik ? .newsreaderItalik : .newsreader, boyut: boyut,
                          eksenler: [.wght: agirlik, .opsz: min(max(boyut, 6), 72)])
                ?? .system(size: boyut, design: .serif)
        }

        /// Başlıklar: Fraunces, tuvaldeki gibi SOFT 100 ve optik boyutla.
        static func baslik(_ boyut: CGFloat, agirlik: CGFloat = 650, italik: Bool = false) -> Font {
            Tema.degisken(italik ? .frauncesItalik : .fraunces, boyut: boyut,
                          eksenler: [.wght: agirlik, .opsz: min(max(boyut, 9), 144), .soft: 100])
                ?? .system(size: boyut, weight: .semibold, design: .serif)
        }
    }

    // MARK: Yazı tipi kaydı

    enum FontDosyasi: String, CaseIterable {
        case fraunces = "Fraunces-VF"
        case frauncesItalik = "Fraunces-Italic-VF"
        case newsreader = "Newsreader-VF"
        case newsreaderItalik = "Newsreader-Italic-VF"
    }

    enum Eksen: UInt32 {
        case wght = 0x7767_6874
        case opsz = 0x6F70_737A
        case soft = 0x534F_4654
    }

    /// Paketteki yazı tiplerini süreç kapsamında kaydeder (bir kez).
    static func fontlariKaydet() { _ = tanimlar }

    /// Kaydedilen her dosyanın temel tanımı; değişken eksenler bunun üstüne kurulur.
    private nonisolated(unsafe) static let tanimlar: [FontDosyasi: CTFontDescriptor] = {
        var sonuc: [FontDosyasi: CTFontDescriptor] = [:]
        for dosya in FontDosyasi.allCases {
            guard let url = fontURL(dosya.rawValue) else { continue }
            var hata: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &hata) {
                // Zaten kayıtlıysa da false döner; tanım yine dosyadan alınır.
                _ = hata?.takeRetainedValue()
            }
            if let dizi = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
               let ilk = dizi.first {
                sonuc[dosya] = ilk
            }
        }
        return sonuc
    }()

    /// `.app` içinde `Contents/Resources/Fonts`; `swift run` ile SwiftPM kaynak paketi.
    private static func fontURL(_ ad: String) -> URL? {
        let paket = "Plaatje_Plaatje.bundle"
        let klasorler: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("Fonts"),
            Bundle.main.resourceURL?.appendingPathComponent("\(paket)/Fonts"),
            Bundle.main.resourceURL?.appendingPathComponent("\(paket)/Contents/Resources/Fonts"),
            Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("\(paket)/Fonts"),
            Bundle.main.executableURL?.deletingLastPathComponent()
                .appendingPathComponent("\(paket)/Contents/Resources/Fonts"),
        ]
        for case let klasor? in klasorler {
            let url = klasor.appendingPathComponent("\(ad).ttf")
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    static func degisken(_ dosya: FontDosyasi, boyut: CGFloat, eksenler: [Eksen: CGFloat]) -> Font? {
        degiskenCT(dosya, boyut: boyut, eksenler: eksenler).map { Font($0) }
    }

    static func degiskenCT(_ dosya: FontDosyasi, boyut: CGFloat, eksenler: [Eksen: CGFloat]) -> CTFont? {
        guard let temel = tanimlar[dosya] else { return nil }
        var degisim: [NSNumber: NSNumber] = [:]
        for (eksen, deger) in eksenler {
            degisim[NSNumber(value: eksen.rawValue)] = NSNumber(value: Double(deger))
        }
        let nitelikler = [kCTFontVariationAttribute as String: degisim] as CFDictionary
        let tanim = CTFontDescriptorCreateCopyWithAttributes(temel, nitelikler)
        return CTFontCreateWithFontDescriptor(tanim, boyut, nil)
    }

    /// Okuma yazısının ölçüleri: boşluk genişliği ve yazı kutusu (çıkıntı + iniş). Yazı tipi
    /// yoksa Newsreader'ın değerleri (boşluk 0,25 em, kutu 1 em).
    static func okumaOlcusu(_ boyut: CGFloat) -> (bosluk: CGFloat, kutu: CGFloat) {
        guard let ct = degiskenCT(.newsreader, boyut: boyut,
                                  eksenler: [.wght: 400, .opsz: min(max(boyut, 6), 72)]) else {
            return (boyut * 0.25, boyut)
        }
        var karakter: [UniChar] = [0x20]
        var glif: [CGGlyph] = [0]
        var bosluk = boyut * 0.25
        if CTFontGetGlyphsForCharacters(ct, &karakter, &glif, 1) {
            bosluk = CGFloat(CTFontGetAdvancesForGlyphs(ct, .horizontal, &glif, nil, 1))
        }
        return (bosluk, CTFontGetAscent(ct) + CTFontGetDescent(ct) + CTFontGetLeading(ct))
    }
}

extension NSColor {
    convenience init(onaltilik h: UInt32, alfa: CGFloat = 1) {
        self.init(srgbRed: CGFloat((h >> 16) & 0xFF) / 255,
                  green: CGFloat((h >> 8) & 0xFF) / 255,
                  blue: CGFloat(h & 0xFF) / 255,
                  alpha: alfa)
    }
}
#endif
