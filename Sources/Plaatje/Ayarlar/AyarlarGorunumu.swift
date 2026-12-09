#if os(macOS)
import PlaatjeCore
import SwiftUI

/// Ayarlar (⌘,): CLIProxy bağlantısı ve çizim sınırları. Anahtar hiçbir zaman gösterilmez.
struct AyarlarGorunumu: View {
    @Environment(UygulamaDurumu.self) private var durum: UygulamaDurumu?
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt

    @State private var adres = ""
    @State private var kayitliAdres = ""
    @State private var anahtar = ""
    @State private var anahtarKayitli = false
    @State private var eszamanli = Ayarlar.varsayilanEszamanli
    @State private var gunlukSinir = Ayarlar.varsayilanSinir
    @State private var deneme: DenemeDurumu = .bos
    @State private var denemeGorevi: Task<Void, Never>? = nil
    @State private var kayitHatasi: String? = nil
    @State private var yuklendi = false
    /// Anahtar Zinciri okuması reddedildi: sakin not, anahtar asla gösterilmez.
    @State private var erisimYok = false

    private enum DenemeDurumu: Equatable {
        case bos, deneniyor, kaydedildi
        case sonuc(BaglantiSonucu)
    }

    var body: some View {
        Form {
            Section {
                TextField("Adres", text: $adres, prompt: Text("http://sunucu:8318"))
                    .autocorrectionDisabled()
                    .onSubmit(kaydet)
                SecureField("Anahtar", text: $anahtar,
                            prompt: Text(anahtarKayitli ? "Kayıtlı · değiştirmek için yaz" : "CLIProxy anahtarı"))
                    .onSubmit(kaydet)
                HStack(spacing: 10) {
                    durumEtiketi
                    Spacer(minLength: 8)
                    Button("Bağlantıyı dene", action: dene)
                        .buttonStyle(.glass)
                        .disabled(deneme == .deneniyor)
                    Button("Kaydet", action: kaydet)
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!degisti || adresGecersiz)
                }
                .frame(minHeight: 30)
            } header: {
                Text("CLIProxy bağlantısı")
            } footer: {
                Text("Anahtar yalnız bu Mac'in Anahtar Zinciri'nde saklanır ve hiçbir yerde gösterilmez.")
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("Aynı anda çizim") {
                    sayac($eszamanli, aralik: Ayarlar.eszamanliAraligi, adim: 1, etiket: "Aynı anda çizim")
                }
                LabeledContent("Günlük çizim sınırı") {
                    sayac($gunlukSinir, aralik: Ayarlar.sinirAraligi, adim: Ayarlar.sinirAdimi,
                          etiket: "Günlük çizim sınırı")
                }
            } header: {
                Text("Çizim")
            } footer: {
                Text("Her resmi Claude çizer. Günlük sınır dolunca kalan resimler ertesi gün çizilir.")
                    .foregroundStyle(.secondary)
            }

            if anahtarKayitli {
                Section {
                    HStack {
                        Text("Kayıtlı anahtar")
                        Spacer()
                        Button("Anahtarı sil", role: .destructive, action: anahtariSil)
                            .buttonStyle(.glass)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: 540, height: anahtarKayitli ? 440 : 372)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: deneme)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: anahtarKayitli)
        .onAppear(perform: yukle)
        .onChange(of: eszamanli) { sinirlariKaydet() }
        .onChange(of: gunlukSinir) { sinirlariKaydet() }
        .onChange(of: adres) { if case .sonuc = deneme { deneme = .bos } }
        .onDisappear { denemeGorevi?.cancel() }
    }

    // MARK: Parçalar

    private func sayac(_ deger: Binding<Int>, aralik: ClosedRange<Int>, adim: Int, etiket: String) -> some View {
        HStack(spacing: 8) {
            Text(deger.wrappedValue, format: .number)
                .monospacedDigit()
                .foregroundStyle(.primary)
                .frame(minWidth: 28, alignment: .trailing)
                .contentTransition(.numericText())
            Stepper(etiket, value: deger, in: aralik, step: adim)
                .labelsHidden()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(etiket)
        .accessibilityValue(Text(deger.wrappedValue, format: .number))
    }

    @ViewBuilder
    private var durumEtiketi: some View {
        if erisimYok && anahtar.isEmpty {
            Label {
                Text(AnahtarZinciri.erisimYokIletisi)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "lock.fill")
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.orange)
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .help("Anahtar Zinciri erişimi reddedildi")
            .accessibilityLabel("Anahtar Zinciri erişimi reddedildi. \(AnahtarZinciri.erisimYokIletisi)")
        } else if let kayitHatasi {
            Label {
                Text(kayitHatasi)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            .font(.system(size: 13))
        } else if adresGecersiz {
            sonucEtiketi(.adresHatali)
        } else {
            switch deneme {
            case .bos:
                EmptyView()
            case .deneniyor:
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Deneniyor…")
                        .foregroundStyle(.secondary)
                }
                .font(.system(size: 13))
                .transition(.opacity)
            case .kaydedildi:
                Label {
                    Text("Kaydedildi")
                } icon: {
                    Image(systemName: "checkmark.circle").foregroundStyle(.secondary)
                }
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .transition(.opacity)
            case .sonuc(let s):
                sonucEtiketi(s)
            }
        }
    }

    private func sonucEtiketi(_ s: BaglantiSonucu) -> some View {
        Label {
            Text(s.metin)
                .monospacedDigit()
                .foregroundStyle(s.basariliMi ? Color.primary : Color.secondary)
        } icon: {
            Image(systemName: s.simge)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(s.basariliMi ? Color.green : Color.orange)
        }
        .font(.system(size: 13, weight: .medium))
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
        .accessibilityLabel("Bağlantı: \(s.metin)")
    }

    // MARK: Durum

    private var temizAdres: String { adres.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var adresGecersiz: Bool { !temizAdres.isEmpty && Ayarlar.adresURL(temizAdres) == nil }
    private var degisti: Bool { temizAdres != kayitliAdres || !anahtar.isEmpty }

    private func yukle() {
        guard !yuklendi else { return }
        let ayar = Ayarlar.oku()
        adres = ayar.adres
        kayitliAdres = ayar.adres
        eszamanli = ayar.eszamanli
        gunlukSinir = ayar.gunlukSinir
        let okunan: AnahtarZinciri.Durum = (durum?.ekranModu ?? false) ? .yok : AnahtarZinciri.oku()
        anahtarKayitli = okunan.anahtar != nil
        if case .erisimYok = okunan { erisimYok = true }
        // Ekran görüntüsü modunda (`--anahtar-reddi`) reddedilmiş durum uygulama durumundan gelir.
        if durum?.ekranModu == true, durum?.anahtarErisimiYok == true { erisimYok = true }
        yuklendi = true
    }

    private func kaydet() {
        guard degisti, !adresGecersiz else { return }
        kayitHatasi = nil
        if !anahtar.isEmpty {
            do {
                try AnahtarZinciri.yaz(anahtar)
            } catch {
                kayitHatasi = "Anahtar Zinciri'ne yazılamadı"
                return
            }
            anahtar = ""
            anahtarKayitli = true
            erisimYok = false
        }
        var ayar = Ayarlar.oku()
        ayar.adres = temizAdres
        ayar.yaz()
        kayitliAdres = temizAdres
        deneme = .kaydedildi
        uygula()
    }

    /// Sayaçlar yalnız sınırları değiştirir; istemci kurulmaz, kuyruk yeniden başlatılmaz.
    /// Açılışta kayıtlı değerlerin yüklenmesi (değişiklik yok) hiçbir şey yapmaz.
    private func sinirlariKaydet() {
        guard yuklendi else { return }
        let kayitli = Ayarlar.oku()
        guard kayitli.eszamanli != eszamanli || kayitli.gunlukSinir != gunlukSinir else { return }
        if let durum {
            durum.sinirlariUygula(eszamanli: eszamanli, gunlukSinir: gunlukSinir)
        } else {
            Ayarlar(adres: kayitli.adres, eszamanli: eszamanli, gunlukSinir: gunlukSinir).yaz()
        }
    }

    private func anahtariSil() {
        AnahtarZinciri.sil()
        anahtarKayitli = false
        erisimYok = false
        anahtar = ""
        deneme = .bos
        uygula()
    }

    private func uygula() {
        guard let durum else { return }
        Task { await durum.ayarlariUygula() }
    }

    /// Kaydedilmemiş alanlarla dener; anahtar alanı boşsa kayıtlı anahtarı kullanır.
    private func dene() {
        denemeGorevi?.cancel()
        kayitHatasi = nil
        guard let url = Ayarlar.adresURL(temizAdres) else {
            deneme = .sonuc(.adresHatali)
            return
        }
        var aday: String? = anahtar.isEmpty ? nil : anahtar
        if aday == nil {
            switch AnahtarZinciri.oku() {
            case .mevcut(let k): aday = k
            case .yok: break
            case .erisimYok:
                erisimYok = true
                deneme = .bos
                return
            }
        }
        guard let girilen = aday, !girilen.isEmpty else {
            deneme = .sonuc(.anahtarEksik)
            return
        }
        deneme = .deneniyor
        let istemci = CLIProxyIstemcisi(adres: url, anahtar: girilen, tasiyici: URLSessionTasiyici(zamanAsimi: 20))
        denemeGorevi = Task {
            let sonuc = await BaglantiTesti.dene(istemci)
            guard !Task.isCancelled else { return }
            deneme = .sonuc(sonuc)
        }
    }
}
#endif
