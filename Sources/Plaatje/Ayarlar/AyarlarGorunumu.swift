#if os(macOS)
import PlaatjeCore
import SwiftUI

/// Ayarlar (⌘,): standart macOS sekmeli Ayarlar (K10, R3-6). Bağlantı (CLIProxy ve çizim), Öğrenme
/// (tarama), Ses (Hollandaca ses ve hız), Veri (yedek). Her sekme kendi kısa formudur: 520 pt genişlik, ölçülen
/// içeriğe göre en çok 580 pt yükseklik (CI ekranının 677 pt'sine sığar). Örnek kitaplıkta her sekmenin üstünde
/// aynı not durur. `--ayar-bolumu` açılan sekmeyi seçer; Dosya menüsünün yedek isteği Veri sekmesini.
struct AyarlarGorunumu: View {
    @Environment(UygulamaDurumu.self) private var durum: UygulamaDurumu?
    @State private var sekme: AyarBolumu

    static let sekmeler: [AyarBolumu] = [.baglanti, .ogrenme, .ses, .veri]

    init() {
        let istenen = Baslatma.simdiki.ayarSekmesi
        _sekme = State(initialValue: istenen.flatMap { Self.sekmeler.contains($0) ? $0 : nil } ?? .baglanti)
    }

    var body: some View {
        TabView(selection: $sekme) {
            Tab("Bağlantı", systemImage: "network", value: AyarBolumu.baglanti) {
                BaglantiSekmesi()
            }
            Tab("Öğrenme", systemImage: "brain", value: AyarBolumu.ogrenme) {
                OgrenmeSekmesi()
            }
            Tab("Ses", systemImage: "speaker.wave.2", value: AyarBolumu.ses) {
                SesSekmesi()
            }
            Tab("Veri", systemImage: "externaldrive", value: AyarBolumu.veri) {
                VeriSekmesi()
            }
        }
        // Dosya menüsünden yedek isteği: Veri sekmesi açılır, akışı o başlatır.
        .onChange(of: durum?.veriIstegi, initial: true) { _, istek in
            if istek != nil { sekme = .veri }
        }
    }
}

/// Bir Ayarlar sekmesinin çerçevesi: gruplu form, sabit 520 pt genişlik. Yükseklik formun ölçülen içerik
/// boyudur, en çok 580 pt (+ ~80 pt pencere süsü, CI ekranının 677 pt'sine sığar); üstündeki içerik form
/// içinde kayar. Yükseklik değişimi yay ile ("Hareketi azalt"ta solma).
struct AyarSekmesiCercevesi: ViewModifier {
    static let genislik: CGFloat = 520
    static let enYuksek: CGFloat = 580
    /// En az yükseklik (Veri sekmesi: onay katmanı açıkken katman sığsın).
    let enAz: CGFloat
    /// İlk ölçümden önceki yükseklik (ölçüm ilk karede gelir).
    @State private var icerik: CGFloat = 320
    /// İlk ölçüm animasyonsuz uygulanır: pencere açılırken 320'den büyümez, doğrudan doğru boyla gelir.
    @State private var olculdu = false
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    init(enAz: CGFloat = 0) { self.enAz = enAz }

    func body(content: Content) -> some View {
        content
            .formStyle(.grouped)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { _, h in
                guard h > 0, abs(h - icerik) > 0.5 else { return }
                if olculdu {
                    icerik = h
                } else {
                    var t = Transaction()
                    t.disablesAnimations = true
                    withTransaction(t) { icerik = h }
                    olculdu = true
                }
            }
            .frame(width: Self.genislik, height: min(max(icerik, enAz), Self.enYuksek))
            .animation(Tema.Hareket.uygun(hareketiAzalt), value: icerik)
            .animation(Tema.Hareket.uygun(hareketiAzalt), value: enAz)
    }
}

extension View {
    func ayarSekmesi(enAz: CGFloat = 0) -> some View { modifier(AyarSekmesiCercevesi(enAz: enAz)) }
}

/// `--ornek`: gerçek Anahtar Zinciri'ne, ayarlara ve sunucuya dokunulmaz. Her sekmenin üstündeki sakin not.
struct OrnekNotu: View {
    /// Sekmeye özgü ek satır (Ses sekmesi: seçimler denenir ama kaydedilmez).
    var ek: String? = nil

    var body: some View {
        Section {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Örnek kitaplıkta ayarlar kapalı")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Bu açılışta hiçbir şey sunucuya gitmez; gerçek ayarlarına ve anahtarına dokunulmaz. "
                         + "Bağlanmak için Plaatje'yi normal aç.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let ek {
                        Text(ek)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } icon: {
                Image(systemName: "lock")
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }
}
#endif
