#if os(macOS)
import AppKit
import Combine
import PlaatjeCore
import SwiftUI

/// Ana pencere: sıcak zemin, solda cam kenar çubuğu, sağda seçili bölüm. Köy ve Akşam yürüyüşü
/// her zaman gecedir: kenar çubuğu ve içerik koyu görünümle, zemin gece sahnesiyle çizilir.
/// Tarama bekliyorsa (ya da ekran modunda `ilk-*`) yerine tam pencere İlk açılış gelir.
struct AnaGorunum: View {
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @Environment(\.openSettings) private var ayarlariAc
    @Environment(\.colorScheme) private var renkDuzeni

    var body: some View {
        ZStack {
            if !durum.yuklendi {
                // Yükleme bitene dek yalnız yansız zemin (R2-34): ana düzen İlk açılıştan önce bir an
                // görünmesin. `yuklendi` ile İlk açılış kararı aynı adımda kurulur; doğru ekrana doğrudan
                // geçilir.
                Tema.Renk.zemin
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
                    .transition(.opacity)
            } else if durum.ilkAcilisGorunur {
                // İlk açılış: kenar çubuğu olmadan tam pencere; bitince yay ile solarak ana düzene geçilir.
                IlkAcilisGorunumu()
                    .transition(.opacity)
            } else {
                anaDuzen
                    .transition(gecis)
            }
        }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.yuklendi)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.ilkAcilisGorunur)
        .background(PencereAyari())
        .ignoresSafeArea()
        .frame(minWidth: 900, minHeight: 600)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willEnterFullScreenNotification)) {
            PencereAyari.tamEkranaGeciyor($0)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) {
            PencereAyari.tamEkrandanCikti($0)
        }
        // Gün sınırı (04:00) uygulama açıkken geçebilir: öne gelince akşam bugüne göre yenilenir; saat,
        // saat dilimi ya da takvim günü değişince sınır zamanlayıcısı yeniden kurulur (I1). Bu üç bildirim
        // ana iş parçacığı dışında gelebilir: `saatDegisti()` ana aktörde olduğundan ana kuyruğa alınır (R2-35).
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await durum.gunuYenile() }
            // Sistem Ayarları'ndan Hollandaca ses indirilip dönüldüyse ses kendiliğinden bulunur.
            durum.seslendirici.sesleriYenile()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemClockDidChange).receive(on: DispatchQueue.main)) { _ in
            durum.saatDegisti()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: DispatchQueue.main)) { _ in
            durum.saatDegisti()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
            durum.saatDegisti()
        }
        .task {
            let b = Baslatma.simdiki
            if let klasor = b.svgOlcum, let cikti = b.cikti {
                exit(await SVGOlcum.calistir(klasor: klasor, cikti: cikti))
            }
            await durum.baslat()
            if durum.ekranModu && b.anahtarReddi { durum.anahtarErisimiYok = true }
            if let ekran = b.ekran, let cikti = b.cikti {
                await EkranGoruntusu.al(ekran, cikti: cikti, durum: durum) { ayarlariAc() }
            }
        }
    }

    /// Kenar çubuğu ve seçili bölüm, bölümün zemini üstünde.
    private var anaDuzen: some View {
        HStack(spacing: 0) {
            KenarCubugu()
                // Kelime kartı açıkken kenar çubuğu soluk ve kapalı: kart kipseldir.
                .disabled(kartAcik)
                .opacity(kartAcik ? 0.45 : 1)
                .accessibilityHidden(kartAcik)
                .animation(Tema.Hareket.uygun(hareketiAzalt), value: kartAcik)
                .padding(Self.kenarPayi)
                .environment(\.colorScheme, bolumDuzeni)
            icerik
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Boş araç çubuğu yalnız trafik ışıklarını konumlar; içerik üstünde kenar bulanıklığı olmaz.
                .scrollEdgeEffectHidden(true, for: .top)
                .environment(\.colorScheme, bolumDuzeni)
        }
        .background { zemin.ignoresSafeArea() }
    }

    private var kartAcik: Bool { durum.acikKart != nil && durum.bolum.okuMu }

    /// Köy ve Akşam yürüyüşü gecedir (sistem görünümü açık da olsa).
    private var gece: Bool { durum.bolum == .koy || durum.bolum == .yuruyus }
    private var bolumDuzeni: ColorScheme { gece ? .dark : renkDuzeni }

    /// Bölümün zemini. Köy ve Akşam yürüyüşü: tam pencere gece sahnesi (kenar çubuğunun arkası dahil,
    /// tuvaldeki gibi).
    @ViewBuilder
    private var zemin: some View {
        switch durum.bolum {
        case .koy:
            KoySahnesi(icerikSolu: Self.icerikSolu, yananPencere: Sehir.yananSayi(bilinen: durum.koySehir),
                       karanlik: durum.koyKaranlik)
                .transition(.opacity)
        case .yuruyus:
            YuruyusSahnesi()
                .transition(.opacity)
        case .oku:
            ArkaPlan(duzen: .oku)
                .transition(.opacity)
        case .kitaplik:
            ArkaPlan(duzen: .kitaplik)
                .transition(.opacity)
        case .hikaye:
            ArkaPlan(duzen: .hikaye)
                .transition(.opacity)
        }
    }

    /// Kenar çubuğunun pencere kenarlarına uzaklığı (trafik ışıkları çubuğun içinde kalsın diye).
    static let kenarPayi: CGFloat = 10
    /// İçerik alanının pencere solundan uzaklığı: kenar çubuğu ve iki yanındaki pay.
    static let icerikSolu: CGFloat = KenarCubugu.genislik + 2 * kenarPayi

    @ViewBuilder
    private var icerik: some View {
        ZStack {
            switch durum.bolum {
            case .kitaplik:
                KitaplikGorunumu()
                    .transition(gecis)
            case .oku(let id):
                OkuGorunumu(metinID: id)
                    .id(id)
                    .transition(gecis)
            case .koy:
                KoyGorunumu(koy: durum.koy)
                    .transition(gecis)
            case .yuruyus:
                YuruyusGorunumu()
                    .transition(gecis)
            case .hikaye:
                // Ekran görüntüsü `hikaye-turkce`: "Türkçesini göster" açık başlar (yalnız bellekte).
                HikayeGorunumu(turkceBaslangic: Baslatma.simdiki.hikayeZorlamasi == .turkce)
                    .transition(gecis)
            }
        }
    }

    private var gecis: AnyTransition {
        hareketiAzalt ? .opacity : .opacity.combined(with: .scale(scale: 0.985))
    }
}

/// R3-39: veri klasörü yok, bir geri yüklemenin izi var ve doğrulanmış güvenlik yedeğine dönülemedi. Boş
/// kitaplık açılmaz, hiçbir şey silinmez. Sakin not (`kurtarmaNotu`), "Finder'da göster" (güvenlik yedekleri,
/// yoksa eski klasör ya da hazırlık) ve "Yeniden dene": yeni süreç, bu süreç çıktıktan sonra yeniden dener.
struct KurtarmaGorunumu: View {
    let not: (baslik: String, metin: String)
    let kok: URL
    @State private var aciliyor = false
    @State private var acilamadi = false
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    /// Finder'da gösterilecek ilk var olan iz; hiçbiri yoksa kökün bulunduğu klasör.
    private var gosterilecek: URL {
        let izler = [GeriYukleme.guvenlikKlasoru(kok: kok), GeriYukleme.eski(kok: kok), GeriYukleme.hazirlik(kok: kok)]
        return izler.first { FileManager.default.fileExists(atPath: $0.path) } ?? kok.deletingLastPathComponent()
    }

    var body: some View {
        BosDurum(simge: "clock.arrow.circlepath", baslik: not.baslik, aciklama: not.metin) {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([gosterilecek])
                    } label: {
                        Label("Finder'da göster", systemImage: "folder")
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    Button(action: yenidenDene) {
                        HStack(spacing: 8) {
                            if aciliyor { ProgressView().controlSize(.small) }
                            Text("Yeniden dene")
                        }
                        .font(.system(size: 13, weight: .semibold))
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Tema.Renk.dugme)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(aciliyor)
                    .help("Plaatje kapanıp yeniden açılır ve güvenlik yedeğine dönmeyi yeniden dener")
                }
                if acilamadi {
                    Text("Plaatje kendini yeniden açamadı. Kapatıp açınca yeniden dener.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Tema.Renk.ikincil)
                        .transition(.opacity)
                }
            }
            .animation(Tema.Hareket.uygun(hareketiAzalt), value: acilamadi)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { ArkaPlan().ignoresSafeArea() }
        .ignoresSafeArea()
        .frame(minWidth: 900, minHeight: 600)
    }

    private func yenidenDene() {
        aciliyor = true
        acilamadi = false
        Task {
            if await UygulamaDurumu.yenidenAc(veriKoku: Baslatma.simdiki.veriKoku) {
                NSApplication.shared.terminate(nil)
            } else {
                aciliyor = false
                acilamadi = true
            }
        }
    }
}

/// R3-41: geri yükleme onaylandı ama önceki süreç beklenen sürede çıkmadı. Kitaplık açılmaz (iki süreç aynı
/// klasöre yazmasın, onaylanan yükleme sessizce ertelenmesin). "Yeniden dene" eski süreci yeniden bekler ve
/// takası yapar; "Yüklemeden vazgeç" bekleyen yüklemeyi kaldırıp şimdiki kitaplığı açar. Metinler çekirdekten.
struct EskiSurecBeklemeGorunumu: View {
    let yenidenDene: @MainActor () async -> Void
    let vazgec: @MainActor () async -> Bool
    @State private var calisiyor = false
    @State private var vazgecilemedi = false
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    var body: some View {
        BosDurum(simge: "hourglass", baslik: eskiSurecBekleniyorNotu.baslik, aciklama: eskiSurecBekleniyorNotu.metin) {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Button("Yüklemeden vazgeç") {
                        calis { vazgecilemedi = !(await vazgec()) }
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .disabled(calisiyor)
                    .help("Bekleyen yüklemeyi kaldırır ve şimdiki kitaplığını açar")
                    Button {
                        calis { await yenidenDene() }
                    } label: {
                        HStack(spacing: 8) {
                            if calisiyor { ProgressView().controlSize(.small) }
                            Text("Yeniden dene")
                        }
                        .font(.system(size: 13, weight: .semibold))
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Tema.Renk.dugme)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(calisiyor)
                    .help("Önceki Plaatje'nin kapanmasını yeniden bekler, sonra yedeği yükler")
                }
                if vazgecilemedi {
                    Text(yuklemedenVazgecilemediNotu)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Tema.Renk.ikincil)
                        .transition(.opacity)
                }
            }
            .animation(Tema.Hareket.uygun(hareketiAzalt), value: vazgecilemedi)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { ArkaPlan().ignoresSafeArea() }
        .ignoresSafeArea()
        .frame(minWidth: 900, minHeight: 600)
    }

    private func calis(_ is_: @escaping @MainActor () async -> Void) {
        guard !calisiyor else { return }
        calisiyor = true
        vazgecilemedi = false
        Task {
            await is_()
            calisiyor = false
        }
    }
}

/// Veri klasörü açılamazsa gösterilen tasarlanmış hata ekranı.
struct AcilisHatasiGorunumu: View {
    let klasor: String

    var body: some View {
        BosDurum(simge: "externaldrive.badge.exclamationmark",
                 baslik: "Veri klasörü açılamadı",
                 aciklama: "Plaatje metinlerini ve resimlerini şu klasörde saklar:\n\(klasor)\nKlasörün yazılabilir olduğundan emin olup uygulamayı yeniden aç.") {
            Button("Çık") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.glass)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { ArkaPlan().ignoresSafeArea() }
        .ignoresSafeArea()
        .frame(minWidth: 900, minHeight: 600)
    }
}
#endif
