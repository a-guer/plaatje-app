#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI

@main
struct PlaatjeApp: App {
    /// Ana pencerenin sahne kimliği (`openWindow(id:)` onu öne alır).
    static let anaPencere = "ana"

    @NSApplicationDelegateAdaptor(UygulamaTemsilcisi.self) private var temsilci
    @State private var durum: UygulamaDurumu?
    /// Kitaplık açılmadıysa yerine gelen ekran (R3-39, R3-41).
    @State private var acilisEkrani: AcilisEkrani
    private let veriKoku: URL

    /// Depo açılmadığında ana pencerede ne görünür.
    enum AcilisEkrani: Equatable {
        /// Kitaplık açıldı ya da veri klasörü açılamadı (`AcilisHatasiGorunumu`).
        case normal
        /// Eski süreç çıkmadı, yükleme bekliyor (R3-41).
        case eskiSurecBekleniyor
        /// Güvenlik yedeğine dönülemedi (R3-39).
        case kurtarilamadi(GeriYukleme.KurtarmaHatasi)
    }

    init() {
        Tema.fontlariKaydet()
        let baslatma = Baslatma.simdiki
        let kok = baslatma.etkinVeriKoku()
        // Örnek kitaplık her açılışta kendi geçici klasöründe sıfırdan kurulur (`baslat()`).
        if baslatma.ornek { try? FileManager.default.removeItem(at: kok) }
        veriKoku = kok
        // Bekleyen geri yükleme ve kurtarma: Depo açılmadan önce (K2). Örnek ve otomatik modda yok.
        let acilis: GeriYukleme.Acilis = baslatma.otomatik || baslatma.ornek
            ? .ac(geriYukleme: nil, kurtarilan: nil)
            : AcilisTakasi.yap(kok: kok, eskiSurec: baslatma.geriYukleBekle)
        if let dosya = baslatma.ayarDosyasi, !baslatma.otomatik, !baslatma.ornek {
            if case .failure(let hata) = AyarIceAktar.iceAktar(dosya) {
                FileHandle.standardError.write(Data("Plaatje: ayar içe aktarılamadı. \(hata.localizedDescription)\n".utf8))
            }
        }
        let kurulan = Self.kur(acilis, kok: kok, baslatma: baslatma)
        _durum = State(initialValue: kurulan.durum)
        _acilisEkrani = State(initialValue: kurulan.ekran)
    }

    /// Açılış kararından durum ve ekran. Yalnız `.ac`'ta Depo açılır: kurtarma düştüyse ya da eski süreç
    /// beklenirken boş ya da eski bir kitaplık açılmaz.
    private static func kur(_ acilis: GeriYukleme.Acilis, kok: URL, baslatma: Baslatma)
        -> (durum: UygulamaDurumu?, ekran: AcilisEkrani) {
        switch acilis {
        case .eskiSurecBekleniyor:
            return (nil, .eskiSurecBekleniyor)
        case .kurtarilamadi(let hata):
            return (nil, .kurtarilamadi(hata))
        case let .ac(sonuc, kurtarilan):
            let durum = try? UygulamaDurumu(
                kok: kok, ekranModu: baslatma.otomatik,
                ornek: baslatma.ornek
                    ? UygulamaDurumu.OrnekKurulumu.kur(svgKlasoru: OrnekKlasoru.svgKlasoru(),
                                                       kalabalik: baslatma.ekranModu ? baslatma.ornekKalabalik : nil)
                    : nil)
            durum?.geriYuklemeSonucu = sonuc
            durum?.kurtarilanGuvenlikYedegi = kurtarilan
            return (durum, .normal)
        }
    }

    /// Bekleme ekranının "Yeniden dene"si: eski süreç yeniden beklenir (ana iş parçacığı dışında), çıktıysa
    /// takas yapılır ve kitaplık açılır; çıkmadıysa ekran kalır.
    private func eskiSureciYenidenBekle() async {
        let kok = veriKoku
        let pid = Baslatma.simdiki.geriYukleBekle
        let acilis = await Task.detached(priority: .userInitiated) {
            AcilisTakasi.yap(kok: kok, eskiSurec: pid)
        }.value
        ac(acilis)
    }

    /// "Yüklemeden vazgeç": bekleyen yükleme kaldırılır (önce işaret, sonra hazırlık) ve şimdiki kitaplık açılır.
    /// İşaret silinemezse `false`; ekran kalır.
    private func yuklemedenVazgec() async -> Bool {
        let kok = veriKoku
        let acilis: GeriYukleme.Acilis? = await Task.detached(priority: .userInitiated) { () -> GeriYukleme.Acilis? in
            guard GeriYukleme.bekleyeniBirak(kok: kok) else { return nil }
            return AcilisTakasi.yap(kok: kok, eskiSurec: nil)
        }.value
        guard let acilis else { return false }
        ac(acilis)
        return true
    }

    private func ac(_ acilis: GeriYukleme.Acilis) {
        let kurulan = Self.kur(acilis, kok: veriKoku, baslatma: Baslatma.simdiki)
        durum = kurulan.durum
        acilisEkrani = kurulan.ekran
    }

    var body: some Scene {
        Window("Plaatje", id: Self.anaPencere) {
            if let durum {
                AnaGorunum()
                    .environment(durum)
            } else {
                switch acilisEkrani {
                case .eskiSurecBekleniyor:
                    EskiSurecBeklemeGorunumu(yenidenDene: eskiSureciYenidenBekle, vazgec: yuklemedenVazgec)
                case .kurtarilamadi(let hata):
                    KurtarmaGorunumu(not: kurtarmaNotu(.donulemedi(hata)), kok: veriKoku)
                case .normal:
                    AcilisHatasiGorunumu(klasor: veriKoku.path)
                }
            }
        }
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .importExport) {
                YedekMenusu(durum: durum)
            }
            CommandMenu("Okuma") {
                OkumaMenusu(durum: durum)
            }
        }

        Settings {
            AyarlarGorunumu()
                .environment(durum)
        }
        .windowResizability(.contentSize)
    }
}

/// "Okuma" menüsü (K8, R3-23): Dinle / Duraklat / Devam et (adı `dinleDugmesi`'nden). Çıplak tuş kısayolu
/// yoktur: Boşluk okuyucunun ve Hikâye görünümünün kendisindedir. "Kolay Metin" (⌘K) işaretli öğedir: okunan
/// metnin Asıl ↔ Kolay seçimi. Dinle, Hikâye bölümünde bir hikâye açıkken de çalışır ve hikâyeyi okur (K10,
/// R4-1: `dinleDugmesineBasildi` → `hikayeDinle`); Kolay Metin orada kapalı kalır. Okuyucu ya da hikâye açık
/// değilken (ya da üstünde kart varken) ikisi de kapalı.
private struct OkumaMenusu: View {
    let durum: UygulamaDurumu?

    var body: some View {
        Button(dinleDugmesi(durum?.seslendirici.dinleme.durum ?? .durgun).ad) {
            durum?.dinleDugmesineBasildi()
        }
        .disabled(!(durum?.dinlenebilir ?? false))
        .help("Boşluk tuşuyla da")

        Toggle("Kolay Metin", isOn: Binding(
            get: { durum?.okunanMetin?.kolayGorunum == true },
            set: { _ in durum?.kolayGorunumunuDegistir() }))
            .keyboardShortcut("k", modifiers: .command)
            .disabled(!(durum?.kolaylastirilabilir ?? false))
    }
}

/// Dosya menüsü (K8): ikisi de Ayarlar'ı Veri sekmesinde açar ve akışı başlatır (`veriIstegi`).
private struct YedekMenusu: View {
    let durum: UygulamaDurumu?
    @Environment(\.openSettings) private var ayarlariAc

    var body: some View {
        Button("Yedeği Dışa Aktar…") { iste(.disaAktar) }
            .disabled(durum == nil)
        Button("Yedekten Geri Yükle…") { iste(.geriYukle) }
            .disabled(durum == nil)
    }

    private func iste(_ istek: UygulamaDurumu.VeriIstegi) {
        guard let durum else { return }
        durum.veriIstegi = istek
        ayarlariAc()
    }
}

/// Açılışta, Depo açılmadan önce: karar çekirdekte (`GeriYukleme.acilis`, Linux'ta sınanır); burada yalnız
/// sistem yapıştırıcısı: `kill(pid, 0)`, uyku, ayarlar (`UserDefaults`) ve PNG önbelleği.
enum AcilisTakasi {
    static func yap(kok: URL, eskiSurec pid: Int32?) -> GeriYukleme.Acilis {
        let acilis = GeriYukleme.acilis(
            kok: kok, eskiSurec: pid,
            yasiyor: { kill($0, 0) == 0 },
            uyu: { sure in
                let c = sure.components
                Thread.sleep(forTimeInterval: Double(c.seconds) + Double(c.attoseconds) / 1e18)
            },
            uygulamaSurumu: UygulamaDurumu.uygulamaSurumu, simdikiAyarlar: Ayarlar.yedekAyarlari(),
            ayarlariUygula: { Ayarlar.uygula($0) },
            onbellegiSil: {
                SVGOnbellek.temizle(SVGOnbellek.klasor(temel: SVGOnbellek.temelKlasor(), veriKoku: kok,
                                                       varsayilanKok: Baslatma.varsayilanVeriKoku()))
            })
        switch acilis {
        case .eskiSurecBekleniyor:
            UygulamaDurumu.gunluk("eski süreç (\(pid.map { "\($0)" } ?? "-")) çıkmadı; yükleme bekliyor")
        case .kurtarilamadi(let h):
            UygulamaDurumu.gunluk("veri klasörü yok; güvenlik yedeğine dönülemedi (\(h))")
        case .ac(_, let kurtarilan?):
            UygulamaDurumu.gunluk("veri klasörü yoktu; güvenlik yedeğine dönüldü: \(kurtarilan.path)")
        case .ac:
            break
        }
        return acilis
    }
}

@MainActor
final class UygulamaTemsilcisi: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
#endif
