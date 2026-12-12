#if os(macOS)
import Foundation
import PlaatjeCore

/// Komut satırı bayrakları: `--veri <klasör>`, `--ornek` (ağsız örnek kitaplık, geçici klasörde),
/// `--ekran <bolum> --cikti <png>`,
/// `--koyu` (ekran görüntüsü modunda koyu görünüm), `--anahtar-reddi` (ekran görüntüsü modunda
/// Anahtar Zinciri erişimi reddedilmiş gibi gösterir; Anahtar Zinciri'ne yine dokunulmaz),
/// `--svg-olcum <klasör> --cikti <klasör>` (yerel SVG çözme ile WebKit'i karşılaştırır; CI),
/// `--yazi <pt>` ve `--sayfa <n>` (ekran görüntüsünde okuma yazısı boyutu ve açılan sayfa),
/// `--yuruyus <adım>`, `--koy-fare <lemma>` ve `--ornek-kalabalik <n>` (Köy ekran görüntüleri),
/// `--yuruyus-cevap`, `--yuruyus-yon <resimden|kelimeden>` ve `--yuruyus-bitti` (Akşam yürüyüşü);
/// `--ekran ilk-tarama` / `ilk-sonuc` (İlk açılış, bellekte); `--ayar-bolumu <sekme>` (Ayarlar'ın
/// sekmesi), `--sesler yok|basit|premium` (ekran görüntüsü modunun sessiz konuşma motorunun sesleri) ve
/// `--geri-yukle-bekle <pid>` (geri yükleme onayından sonra açılan yeni süreç: takastan önce eski süreç
/// çıkana dek bekler, R3-1).
/// Tanınmayan argümanlar (ör. sistemin `-NSDocumentRevisionsDebugMode`) yok sayılır.

/// Ayarlar'ın sekmeleri (K10, R3-6).
enum AyarBolumu: String, CaseIterable, Sendable {
    case baglanti, ogrenme, ses, veri
}

/// Ekran görüntüsü modunun sessiz motorunun sesleri (`--sesler`): yok, yalnız basit nl-NL, premium nl-NL.
enum SesOrnegi: String, Sendable {
    case yok, basit, premium
}

struct Baslatma: Equatable, Sendable {
    enum EkranBolumu: String, CaseIterable, Sendable {
        case kitaplik, ayarlar
        /// Oku: örnek verinin ilk metni, sayfa çözümü ve resimlerle.
        case oku
        /// Oku, çözümleme sürüyormuş gibi: düz metin ve "kelimeler tanınıyor" şeridi.
        case okuCozumsuz = "oku-cozumsuz"
        /// Oku, çözümleme başarısız: hata şeridi ve "tekrar dene".
        case okuHata = "oku-hata"
        /// Oku, bağlantı ayarlanmamış: Ayarlar'a götüren şerit.
        case okuAyarsiz = "oku-ayarsiz"
        /// Oku, bir resimli sözcüğün üstünde cam baloncuk açık.
        case okuBaloncuk = "oku-baloncuk"
        /// Kelime kartı okuyucunun üstünde: tam içerik, resim hazır, parçalar ve aile.
        case kart
        /// Kart içeriği yükleniyor: iskelet çizgiler.
        case kartIskelet = "kart-iskelet"
        /// Kartın resmi çiziliyor: kalem animasyonu.
        case kartCiziliyor = "kart-ciziliyor"
        /// Resim çizilemedi: sakin not ve "Yeniden dene".
        case kartCizilemedi = "kart-cizilemedi"
        /// Günlük çizim hakkı doldu: "yarın çizerim".
        case kartYarin = "kart-yarin"
        /// Parçasız kelime: "Nasıl kurulmuş?" paneli görünmez.
        case kartParcasiz = "kart-parcasiz"
        /// "Daha fazla" bölümü açık.
        case kartFazla = "kart-fazla"
        /// Kart içeriği alınamadı (bağlantı yok): sakin not ve "Yeniden dene".
        case kartHata = "kart-hata"
        /// Kart içeriği alınamadı, bağlantı hiç kurulmamış (M1): "Bağlantı henüz kurulmadı".
        case kartHataAyarsiz = "kart-hata-ayarsiz"
        /// Türü belli olmayan kayıt (K14, R2-6): "Tür belli olunca çizerim", yeniden çizim kapalı, köy
        /// satırı yok.
        case kartTurBekliyor = "kart-tur-bekliyor"
        /// Üstten sabitlenme çiftleri: parçasız isim (fiets) ve parçalı fiil (opbellen); iskelet ve
        /// içeriğin gecikmeli geldiği hâl. Kelime iki görüntüde aynı yerde durmalı.
        case kartIskeletYalin = "kart-iskelet-yalin"
        case kartYalin = "kart-yalin"
        case kartIskeletFiil = "kart-iskelet-fiil"
        case kartFiil = "kart-fiil"
        /// Kart, 900 pt yüksek ayrı bir pencerede: tuvaldeki tam ölçüler görünsün (CI ekranı kısa).
        case kartUzun = "kart-uzun"
        /// Köy: gece kanalı (`--yuruyus`, `--koy-fare`, `--ornek-kalabalik` ile).
        case koy
        /// Akşam yürüyüşü: örneğin bu akşamki lambaları (`--yuruyus-cevap`, `--yuruyus-yon`,
        /// `--yuruyus-bitti` ile; durum makinesi bellekte ilerler, deftere yazılmaz).
        case yuruyus
        /// İlk açılış, tarama sürerken: sabit tohumlu 40 kelime, 23'ü işaretli (bellekte; diske yazılmaz).
        case ilkTarama = "ilk-tarama"
        /// İlk açılış, sonuç: örnek tahmin 3200 ve kitaplıktaki ilk dört resim (bellekte).
        case ilkSonuc = "ilk-sonuc"
        /// Oku, sesli okuma sürerken: ilk sayfanın ikinci paragrafındaki "regenjas" okunuyor, düğme
        /// "Duraklat" (okuma durumu bellekte, sessiz motorla).
        case okuDinle = "oku-dinle"
        /// Oku, Hollandaca ses yok: Dinle'nin altında pencere içi ses rehberi açık.
        case okuSesYok = "oku-ses-yok"
        /// Oku, kolay sürüm (Plan 3): örnek ders kitabı sayfasının kolay metni hazır; araç çubuğunda
        /// "Asıl | Kolay", kâğıtta "Kolay metin" çipi, yüzde kolay yüzdeden.
        case okuKolay = "oku-kolay"
        /// Oku, kolay sürüm hazırlanıyor (bellekte zorlanır): asıl metin ve "Sayfa kolaylaştırılıyor" şeridi.
        case okuKolaylastiriliyor = "oku-kolaylastiriliyor"
        /// Oku, kolaylaştırma bağlantısız (bellekte zorlanır): sakin not ve "şimdi dene".
        case okuKolayBaglantisiz = "oku-kolay-baglantisiz"
        /// Oku, "regenjas" sözcüğüne sağ tıkla "Cümleyi çevir" denmiş: örnek çeviri önbellekten hazır, cümle
        /// vurgulu (baloncuk bellekte açılır; ağa çıkılmaz).
        case okuCeviri = "oku-ceviri"
        /// Oku, çeviri baloncuğu yükleniyor: parıltılı iskelet (bellekte zorlanır).
        case okuCeviriYukleniyor = "oku-ceviri-yukleniyor"
        /// Oku, çeviri bağlantısız: sakin not ve "şimdi dene" (bellekte zorlanır).
        case okuCeviriBaglantisiz = "oku-ceviri-baglantisiz"
        /// Kitaplık, web sayfası indiriliyor: bağlantı alanı `https://nos.nl/artikel/2563412` ile dolu, alanın
        /// sağında küçük ilerleme, açıklama "Sayfa indiriliyor…" (bellekte zorlanır; ağa çıkılmaz).
        case kitaplikBaglanti = "kitaplik-baglanti"
        /// Kitaplık, sayfadan metin çıkarılamadı: satır içi hata satırında sakin not (bellekte zorlanır).
        case kitaplikBaglantiHata = "kitaplik-baglanti-hata"
        /// Ayarlar'ın Veri sekmesi, geri yükleme onay katmanı açık: özet bellekte örnek verinin yedeğinden
        /// kurulur (dosya okunmaz, hiçbir şey hazırlanmaz).
        case ayarlarGeriYukleOnay = "ayarlar-geri-yukle-onay"
        /// Kitaplık, açılış notu "Yedek yüklendi" (bellekte; takas yapılmaz).
        case kitaplikYedekYuklendi = "kitaplik-yedek-yuklendi"
        /// Hikâye (Plan 4): örnek hikâye, dört kare ve resimli altyazılar; Türkçe kapalı.
        case hikaye
        /// Hikâye, "Türkçesini göster" açık: başlığın ve altyazıların Türkçesi görünür.
        case hikayeTurkce = "hikaye-turkce"
        /// Hikâye, 3. kare çiziliyor ve 4. kare yarına kaldı (bellekte zorlanır).
        case hikayeCiziliyor = "hikaye-ciziliyor"
        /// Hikâye yazılıyor: "Ayşe'nin bugünkü hikâyesi yazılıyor" (bellekte zorlanır).
        case hikayeHazirlaniyor = "hikaye-hazirlaniyor"
        /// Hikâye yok, kelime az: "Ayşe seni bekliyor" ve "Okumaya git" (bellekte zorlanır).
        case hikayeBos = "hikaye-bos"
        /// Hikâye, bağlantı ayarlanmamış (boş veriyle kendiliğinden): "Hikâye için bağlantı gerekiyor".
        case hikayeAyarsiz = "hikaye-ayarsiz"
        /// Hikâye, Hollandaca ses yok: Dinle'nin altında pencere içi ses rehberi açık.
        case hikayeSesYok = "hikaye-ses-yok"
        /// Oku, örnek e-kitap ("Ayşes week"): 2. bölümün ilk sayfası; araç çubuğunda başlığın altında
        /// "Bölüm 2 / 3 · Thuis" satırı (sayfa yalnız bellekte).
        case okuKitap = "oku-kitap"
        /// Oku, örnek e-kitap, bölüm listesi açık: satırın altında pencere içi cam katman (R4-17).
        case okuKitapBolumler = "oku-kitap-bolumler"
        /// Kitaplık, e-kitap açılamadı (korumalı): getirme kartının satır içi notu (bellekte zorlanır; R4-18).
        case kitaplikEpubHata = "kitaplik-epub-hata"

        /// Okuyucu açılır mı. `default` yok (K11): her yeni durumun yeri derleyiciyle zorlanır.
        var okuMu: Bool {
            switch self {
            case .kitaplik, .ayarlar, .koy, .yuruyus, .ilkTarama, .ilkSonuc: false
            case .kitaplikBaglanti, .kitaplikBaglantiHata: false
            case .kitaplikEpubHata: false
            case .ayarlarGeriYukleOnay, .kitaplikYedekYuklendi: false
            case .hikaye, .hikayeTurkce, .hikayeCiziliyor, .hikayeHazirlaniyor, .hikayeBos, .hikayeAyarsiz,
                 .hikayeSesYok: false
            case .oku, .okuCozumsuz, .okuHata, .okuAyarsiz, .okuBaloncuk, .okuDinle, .okuSesYok: true
            case .okuKolay, .okuKolaylastiriliyor, .okuKolayBaglantisiz: true
            case .okuCeviri, .okuCeviriYukleniyor, .okuCeviriBaglantisiz: true
            case .okuKitap, .okuKitapBolumler: true
            case .kart, .kartIskelet, .kartCiziliyor, .kartCizilemedi, .kartYarin, .kartParcasiz, .kartFazla,
                 .kartHata, .kartHataAyarsiz, .kartTurBekliyor, .kartIskeletYalin, .kartYalin, .kartIskeletFiil,
                 .kartFiil, .kartUzun: true
            }
        }

        /// Okuyucu örnek kitaplığın ilk metni yerine kolay sürümlü metni (`OrnekVeri.kolayMetinKimligi`) açar.
        var kolayMetinMi: Bool {
            switch self {
            case .okuKolay, .okuKolaylastiriliyor, .okuKolayBaglantisiz: true
            default: false
            }
        }

        /// Okuyucu örnek kitaplığın ilk metni yerine örnek e-kitabı (`OrnekVeri.kitapKimligi`) açar.
        var kitapMetniMi: Bool { self == .okuKitap || self == .okuKitapBolumler }

        /// Ekran görüntüsünde çeviri baloncuğu açılır mı.
        var ceviriMi: Bool {
            switch self {
            case .okuCeviri, .okuCeviriYukleniyor, .okuCeviriBaglantisiz: true
            default: false
            }
        }

        /// Ayarlar penceresi açılır mı (görüntü onun penceresinden alınır).
        var ayarlarMi: Bool { self == .ayarlar || self == .ayarlarGeriYukleOnay }

        var ilkMi: Bool { self == .ilkTarama || self == .ilkSonuc }

        var kartMi: Bool {
            switch self {
            case .kart, .kartIskelet, .kartCiziliyor, .kartCizilemedi, .kartYarin, .kartParcasiz, .kartFazla, .kartHata,
                 .kartHataAyarsiz, .kartTurBekliyor,
                 .kartUzun, .kartIskeletYalin, .kartYalin, .kartIskeletFiil, .kartFiil: true
            default: false
            }
        }

        /// Ekran görüntüsünde kartı açılan kelime (örnek verideki lemma).
        var kartKelimesi: String? {
            guard kartMi else { return nil }
            switch self {
            case .kartParcasiz, .kartIskeletYalin, .kartYalin: return "fiets"
            case .kartIskeletFiil, .kartFiil: return "opbellen"
            case .kartTurBekliyor: return "fietsen"
            default: return "ziekenhuis"
            }
        }

        var kartFazlaAcik: Bool { self == .kartFazla }

        /// Hikâye bölümü açılır mı.
        var hikayeMi: Bool {
            switch self {
            case .hikaye, .hikayeTurkce, .hikayeCiziliyor, .hikayeHazirlaniyor, .hikayeBos, .hikayeAyarsiz,
                 .hikayeSesYok: true
            default: false
            }
        }

        var uzunPencere: Bool { self == .kartUzun }

        /// Ekran görüntüsünün pencere içeriği: varsayılan 1280×800; uzun kart 900; "Daha fazla"
        /// kartı sıkışık ölçüyle de sığmasın (kaydırmalı düzen ve üst solma görünsün) diye 640.
        var pencereBoyutu: CGSize {
            switch self {
            case .kartUzun: CGSize(width: 1280, height: 900)
            case .kartFazla: CGSize(width: 1280, height: 640)
            default: CGSize(width: 1280, height: 800)
            }
        }
    }

    /// Ekran görüntüsü için kartın durumunu sabitler (yalnız ekran modunda; bellekte, diske yazılmaz).
    /// `gecikmeli`: kart iskeletle açılır, içerik biraz sonra gelir (gerçek akıştaki gibi).
    /// `ayarYok`: içerik alınamadı ve bağlantı kurulmamış (M1). `turBekliyor`: kayıt çözümsüz bir
    /// sayfadan açılmış gibi türü belli değil ve çizimsiz (K14).
    enum KartZorlamasi: Sendable { case iskelet, ciziliyor, cizilemedi, yarin, hata, ayarYok, turBekliyor, gecikmeli }

    /// Ekran görüntüsü için Oku'nun çözüm durumunu sabitler (yalnız ekran modunda).
    enum OkuZorlamasi: Sendable { case cozuluyor, hata, ayarYok }

    /// Ekran görüntüsü için Oku'nun kolay sürüm durumunu sabitler (yalnız ekran modunda; bellekte).
    enum KolayZorlamasi: Sendable { case hazirlaniyor, baglantisiz }

    /// Ekran görüntüsü için Kitaplık'ın bağlantı alanının durumunu sabitler (yalnız ekran modunda; bellekte).
    enum BaglantiZorlamasi: Sendable { case indiriliyor, hata }

    /// Ekran görüntüsü için Hikâye'nin durumunu sabitler (yalnız ekran modunda; bellekte, R4-6). Görünümün kendi
    /// yeniden yüklemesinden sonra `UygulamaDurumu.hikayeZorla` ile yeniden uygulanır.
    enum HikayeZorlamasi: Sendable { case turkce, ciziliyor, hazirlaniyor, bos, sesYok }

    var veriKoku: URL?
    var ornek = false
    /// `--ayar-ice-aktar <yol>`: açılışta ayar dosyasını içe aktarır (dosya silinmez).
    var ayarDosyasi: URL?
    var koyu = false
    /// `--tamekran`: ekran görüntüsü modunda pencere tam ekrana geçer (araç çubuğu şeridi denetimi).
    var tamEkran = false
    var anahtarReddi = false
    var ekran: EkranBolumu?
    var cikti: URL?
    var svgOlcum: URL?
    /// `--yazi <pt>`: ekran görüntüsünde okuma yazısı boyutu (19/21/23/26).
    var yazi: CGFloat?
    /// `--sayfa <n>`: ekran görüntüsünde Oku'nun açılacağı sayfa (1'den başlar; burada 0 tabanlı).
    var sayfa: Int?
    /// `--yuruyus <adım>`: ekran görüntüsünde köyde kanal boyunca yürünmüş derinlik (≥ 0).
    var koyYuruyus: Double?
    /// `--koy-fare <lemma>`: ekran görüntüsünde fare bu kelimenin öğesinin üstündeymiş gibi.
    var koyFare: String?
    /// `--ornek-kalabalik <n>`: ekran görüntüsünde örnek köye listeden `n` kelime daha (1…5000).
    var ornekKalabalik: Int?
    /// `--yuruyus-cevap`: ekran görüntüsünde yürüyüşte iki lamba yakılmış, üçüncü kartın cevabı açık.
    var yuruyusCevap = false
    /// `--yuruyus-yon <resimden|kelimeden>`: ekran görüntüsünde kartların yönü (varsayılan resimden).
    var yuruyusYonu: YuruyusYonu?
    /// `--yuruyus-bitti`: ekran görüntüsünde bütün lambalar yakılmış, yürüyüş bitmiş.
    var yuruyusBitti = false
    /// `--ayar-bolumu baglanti|ogrenme|ses|veri`: Ayarlar'ın açılacağı sekme.
    var ayarBolumu: AyarBolumu?
    /// `--sesler yok|basit|premium`: ekran görüntüsü modunun sessiz motorunun Hollandaca sesleri.
    var sesler: SesOrnegi?
    /// `--geri-yukle-bekle <pid>`: geri yükleme onayından sonra açılan süreç; takastan önce bu süreç çıkana
    /// dek (en çok 10 sn) beklenir (R3-1).
    var geriYukleBekle: Int32?

    /// Ekran görüntüsü modu yalnız bölüm ve çıktı birlikte verilince açılır.
    var ekranModu: Bool { ekran != nil && cikti != nil }
    /// Ekran görüntüsü ya da ölçüm: kendiliğinden çalışıp çıkar, Anahtar Zinciri'ne dokunulmaz.
    var otomatik: Bool { ekranModu || (svgOlcum != nil && cikti != nil) }

    /// Ayarlar'ın açılacağı sekme: `--ayar-bolumu`; yoksa geri yükleme onayının ekran görüntüsünde Veri.
    var ayarSekmesi: AyarBolumu? {
        if let ayarBolumu { return ayarBolumu }
        return ekranModu && ekran == .ayarlarGeriYukleOnay ? .veri : nil
    }

    /// Ekran modunda Oku'nun sabitlenen çözüm durumu.
    var okuZorlamasi: OkuZorlamasi? {
        guard ekranModu else { return nil }
        switch ekran {
        case .okuCozumsuz: return .cozuluyor
        case .okuHata: return .hata
        case .okuAyarsiz: return .ayarYok
        default: return nil
        }
    }

    /// Ekran modunda Oku'nun sabitlenen kolay sürüm durumu.
    var kolayZorlamasi: KolayZorlamasi? {
        guard ekranModu else { return nil }
        switch ekran {
        case .okuKolaylastiriliyor: return .hazirlaniyor
        case .okuKolayBaglantisiz: return .baglantisiz
        default: return nil
        }
    }

    /// Ekran modunda Kitaplık'ın bağlantı alanının sabitlenen durumu.
    var baglantiZorlamasi: BaglantiZorlamasi? {
        guard ekranModu else { return nil }
        switch ekran {
        case .kitaplikBaglanti: return .indiriliyor
        case .kitaplikBaglantiHata: return .hata
        default: return nil
        }
    }

    /// Ekran modunda Hikâye'nin sabitlenen durumu (`hikaye-ayarsiz` boş veriyle kendiliğinden; zorlama yok).
    var hikayeZorlamasi: HikayeZorlamasi? {
        guard ekranModu else { return nil }
        switch ekran {
        case .hikayeTurkce: return .turkce
        case .hikayeCiziliyor: return .ciziliyor
        case .hikayeHazirlaniyor: return .hazirlaniyor
        case .hikayeBos: return .bos
        case .hikayeSesYok: return .sesYok
        default: return nil
        }
    }

    /// Ekran modunda kartın sabitlenen durumu.
    var kartZorlamasi: KartZorlamasi? {
        guard ekranModu else { return nil }
        switch ekran {
        case .kartIskelet, .kartIskeletYalin, .kartIskeletFiil: return .iskelet
        case .kartYalin, .kartFiil: return .gecikmeli
        case .kartCiziliyor: return .ciziliyor
        case .kartCizilemedi: return .cizilemedi
        case .kartYarin: return .yarin
        case .kartHata: return .hata
        case .kartHataAyarsiz: return .ayarYok
        case .kartTurBekliyor: return .turBekliyor
        default: return nil
        }
    }

    static let simdiki = Baslatma(argumanlar: CommandLine.arguments)

    init(argumanlar: [String]) {
        var i = 1
        while i < argumanlar.count {
            let deger: String? = i + 1 < argumanlar.count ? argumanlar[i + 1] : nil
            switch argumanlar[i] {
            case "--veri":
                if let deger { veriKoku = Self.yol(deger, klasor: true); i += 1 }
            case "--cikti":
                if let deger { cikti = Self.yol(deger, klasor: false); i += 1 }
            case "--svg-olcum":
                if let deger { svgOlcum = Self.yol(deger, klasor: true); i += 1 }
            case "--yazi":
                if let deger, let d = Double(deger), OkumaOlculeri.boyutlar.contains(CGFloat(d)) {
                    yazi = CGFloat(d)
                }
                if deger != nil { i += 1 }
            case "--sayfa":
                if let deger, let n = Int(deger), n >= 1 { sayfa = n - 1 }
                if deger != nil { i += 1 }
            case "--yuruyus":
                if let deger, let y = Double(deger), y.isFinite, y >= 0 { koyYuruyus = y }
                if deger != nil { i += 1 }
            case "--koy-fare":
                if let deger, !deger.isEmpty { koyFare = deger }
                if deger != nil { i += 1 }
            case "--ornek-kalabalik":
                if let deger, let n = Int(deger), (1...5000).contains(n) { ornekKalabalik = n }
                if deger != nil { i += 1 }
            case "--yuruyus-yon":
                if let deger, let y = YuruyusYonu(rawValue: deger) { yuruyusYonu = y }
                if deger != nil { i += 1 }
            case "--ayar-bolumu":
                if let deger, let b = AyarBolumu(rawValue: deger) { ayarBolumu = b }
                if deger != nil { i += 1 }
            case "--sesler":
                if let deger, let o = SesOrnegi(rawValue: deger) { sesler = o }
                if deger != nil { i += 1 }
            case "--geri-yukle-bekle":
                if let deger, let pid = Int32(deger), pid > 0 { geriYukleBekle = pid }
                if deger != nil { i += 1 }
            case "--yuruyus-cevap":
                yuruyusCevap = true
            case "--yuruyus-bitti":
                yuruyusBitti = true
            case "--ekran":
                if let deger { ekran = EkranBolumu(rawValue: deger); i += 1 }
            case "--ayar-ice-aktar":
                if let deger { ayarDosyasi = Self.yol(deger, klasor: false); i += 1 }
            case "--ornek":
                ornek = true
            case "--koyu":
                koyu = true
            case "--tamekran":
                tamEkran = true
            case "--anahtar-reddi":
                anahtarReddi = true
            default:
                break
            }
            i += 1
        }
    }

    private static func yol(_ metin: String, klasor: Bool) -> URL {
        URL(fileURLWithPath: (metin as NSString).expandingTildeInPath, isDirectory: klasor).standardizedFileURL
    }

    /// Açılışta kullanılacak veri klasörü. `--ornek` her zaman kendi geçici klasörünü alır
    /// (`<gecici>/Plaatje-ornek`; açılışta silinip yeniden kurulur), `--veri` yok sayılır: kullanıcının
    /// verdiği bir klasör asla silinmez. Yoksa `--veri`, o da yoksa varsayılan klasör.
    func etkinVeriKoku(gecici: URL = FileManager.default.temporaryDirectory) -> URL {
        if ornek { return gecici.appendingPathComponent("Plaatje-ornek", isDirectory: true) }
        return veriKoku ?? Self.varsayilanVeriKoku()
    }

    /// `~/Library/Application Support/Plaatje/`
    static func varsayilanVeriKoku() -> URL {
        let destek = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return destek.appendingPathComponent("Plaatje", isDirectory: true)
    }
}
#endif
