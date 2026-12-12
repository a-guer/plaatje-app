#if os(macOS)
import PlaatjeCore
import SwiftUI
import UniformTypeIdentifiers

/// Ayarlar'ın Bağlantı sekmesi: CLIProxy bağlantısı (adres, anahtar, deneme, ayar dosyası) ve çizim
/// sınırları. Anahtar hiçbir zaman gösterilmez. Örnek kitaplıkta yalnız sakin not (gerçek ayarlara ve
/// Anahtar Zinciri'ne dokunulmaz).
struct BaglantiSekmesi: View {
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

    @State private var dosyaSecici = false
    @State private var dropHedef = false
    @State private var iceAktarNotu: IceAktarNotu? = nil
    @State private var notGorevi: Task<Void, Never>? = nil

    private enum IceAktarNotu: Equatable {
        /// `dosya`: içe aktarılan dosya; anahtar taşıyorsa "Dosyayı sil" önerilir (anahtar düz metin kalmasın).
        case basarili(anahtar: Bool, dosya: URL?)
        case silindi
        case hata(String)
    }

    private enum DenemeDurumu: Equatable {
        case bos, deneniyor, kaydedildi
        case sonuc(BaglantiSonucu)
    }

    private var ornekModu: Bool { durum?.ornekModu ?? false }

    var body: some View {
        if ornekModu {
            Form { OrnekNotu() }
                .ayarSekmesi()
        } else {
            ayarFormu
        }
    }

    private var ayarFormu: some View {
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
                    Button("Bağlantıyı dene") { dene() }
                        .buttonStyle(.glass)
                        .disabled(deneme == .deneniyor)
                    Button("Kaydet", action: kaydet)
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!degisti || adresGecersiz)
                }
                .frame(minHeight: 30)
                HStack(spacing: 10) {
                    Spacer(minLength: 8)
                    Button {
                        dosyaSecici = true
                    } label: {
                        Label("Ayar dosyasından içe aktar…", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.glass)
                    .help("plaatje-ayarlar.json dosyasından adres ve anahtarı al; dosyayı buraya da bırakabilirsin")
                }
                .frame(minHeight: 30)
                if iceAktarNotu != nil {
                    iceAktarSatiri
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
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
        .ayarSekmesi()
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: deneme)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: anahtarKayitli)
        .onAppear(perform: yukle)
        .onChange(of: eszamanli) { sinirlariKaydet() }
        .onChange(of: gunlukSinir) { sinirlariKaydet() }
        .onChange(of: adres) {
            if case .sonuc = deneme { deneme = .bos }
            if temizAdres != kayitliAdres { notuTemizle() }
        }
        .onChange(of: anahtar) { if !anahtar.isEmpty { notuTemizle() } }
        .onDisappear { denemeGorevi?.cancel(); notGorevi?.cancel() }
        .fileImporter(isPresented: $dosyaSecici, allowedContentTypes: [.json]) { sonuc in
            switch sonuc {
            case .success(let url): iceAktar(url)
            case .failure: notuAyarla(.hata(AyarIceAktar.Hata.okunamadi.localizedDescription))
            }
        }
        .dropDestination(for: URL.self) { urller, _ in
            guard let url = urller.first(where: { $0.isFileURL && $0.pathExtension.lowercased() == "json" }) else {
                notuAyarla(.hata("Yalnız .json ayar dosyası bırakılabilir."))
                return false
            }
            return iceAktar(url)
        } isTargeted: { dropHedef = $0 }
        .overlay {
            if dropHedef {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 2)
                    .padding(4)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: dropHedef)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: iceAktarNotu)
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

    @ViewBuilder
    private var iceAktarSatiri: some View {
        switch iceAktarNotu {
        case nil:
            EmptyView()
        case .basarili(let anahtarKaydedildi, let dosya):
            HStack(spacing: 10) {
                Label {
                    Text(anahtarKaydedildi ? "Ayarlar içe aktarıldı. Anahtar kaydedildi." : "Ayarlar içe aktarıldı.")
                } icon: {
                    Image(systemName: "checkmark.circle")
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.secondary)
                }
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                if let dosya {
                    Spacer(minLength: 8)
                    Button("Dosyayı sil", role: .destructive) { dosyayiSil(dosya) }
                        .buttonStyle(.glass)
                        .help("Anahtar Zinciri'ne alındı; düz metin dosya diskte kalmasın. Yalnız bu dosya silinir.")
                }
            }
            .transition(.opacity)
        case .silindi:
            Label {
                Text("Ayar dosyası silindi.")
            } icon: {
                Image(systemName: "trash")
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .transition(.opacity)
        case .hata(let ileti):
            Label {
                Text(ileti)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.orange)
            }
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .transition(.opacity)
        }
    }

    /// Notu gösterir ve yaklaşık 6 sn sonra yavaşça kaldırır (animasyon "Hareketi azalt"a uyar).
    /// "Dosyayı sil" öneren not kendiliğinden kalkmaz: karar kullanıcınındır.
    private func notuAyarla(_ not: IceAktarNotu) {
        notGorevi?.cancel()
        iceAktarNotu = not
        if case .basarili(_, let dosya?) = not, dosya.isFileURL { return }
        notGorevi = Task {
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            iceAktarNotu = nil
        }
    }

    private func notuTemizle() {
        notGorevi?.cancel()
        notGorevi = nil
        iceAktarNotu = nil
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
        notuTemizle()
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

    /// Dosyadaki değerleri uygular, alanları doldurur ve bağlantı sınamasını kendiliğinden başlatır.
    @discardableResult
    private func iceAktar(_ url: URL) -> Bool {
        switch AyarIceAktar.iceAktar(url) {
        case .failure(let hata):
            notuAyarla(.hata(hata.localizedDescription))
            return false
        case .success(let dosya):
            let ayar = Ayarlar.oku()
            // Dosyada adres yoksa kullanıcının yazdığı kaydedilmemiş adres korunur.
            if dosya.adres != nil { adres = ayar.adres }
            kayitliAdres = ayar.adres
            eszamanli = ayar.eszamanli
            gunlukSinir = ayar.gunlukSinir
            if dosya.anahtar != nil {
                anahtar = ""
                anahtarKayitli = true
                erisimYok = false
            }
            kayitHatasi = nil
            notuAyarla(.basarili(anahtar: dosya.anahtar != nil, dosya: dosya.anahtar != nil ? url : nil))
            uygula()
            if Ayarlar.adresURL(ayar.adres) != nil { dene(otomatik: true) }
            return true
        }
    }

    /// Yalnız içe aktarılan dosyayı, yalnız düğmeye basılınca siler.
    private func dosyayiSil(_ url: URL) {
        if AyarIceAktar.dosyayiSil(url) {
            notuAyarla(.silindi)
        } else {
            notuAyarla(.hata("Dosya silinemedi; Finder'dan kendin silebilirsin."))
        }
    }

    private func anahtariSil() {
        notuTemizle()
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
    private func dene(otomatik: Bool = false) {
        if !otomatik { notuTemizle() }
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
