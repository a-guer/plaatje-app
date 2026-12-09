#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI
import UniformTypeIdentifiers

/// Kitaplık (tuvaldeki `Kitaplik.dc.html`): üstte metin getirme kartı (⌘V ve .txt/.md bırakma),
/// altta uyarlanabilir ızgarada metin kartları. Anlama yüzdesi çubuğu Plan 2'ye kadar gizli.
struct KitaplikGorunumu: View {
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @State private var hata: String? = nil
    /// Dosya sürüklenirken getirme kartı vurgulanır.
    @State private var birakmaHedefi = false
    /// Silme onayı bekleyen metin.
    @State private var silinecek: Metin? = nil
    @State private var silmeSoruluyor = false
    /// ⌘V düzen menüsünün Yapıştır komutuyla gelir; görünüm odaktayken (metin alanı odakta değilken) çalışır.
    @FocusState private var odakta: Bool

    private let sutunlar = [GridItem(.adaptive(minimum: 270), spacing: 18, alignment: .top)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Kitaplık")
                    .font(Tema.Yazi.baslik(40))
                    .foregroundStyle(Tema.Renk.murekkep)
                    .accessibilityAddTraits(.isHeader)

                GetirKarti(hata: hata, hedefte: birakmaHedefi, yapistir: yapistir)

                if durum.metinler.isEmpty {
                    if durum.yuklendi {
                        BosDurum(simge: "books.vertical",
                                 baslik: "Rafların seni bekliyor",
                                 aciklama: "Okul mektubu, haber ya da ders kitabı sayfası:\ngetirdiğin her metin burada bir kapakla durur\nve kaldığın yerden açılır.") {
                            YapistirIpucu()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 36)
                        .transition(.opacity)
                    }
                } else {
                    let renkler = kapakRenkSiralari(durum.metinler)
                    LazyVGrid(columns: sutunlar, spacing: 18) {
                        ForEach(durum.metinler) { metin in
                            MetinKarti(metin: metin, renkSirasi: renkler[metin.id] ?? 0,
                                       ac: { ac(metin) },
                                       sil: { silmeyiSor(metin) })
                                .transition(.opacity.combined(with: .scale(scale: hareketiAzalt ? 1 : 0.96)))
                        }
                    }
                }
            }
            .padding(.top, 26)
            .padding(.horizontal, 28)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.metinler.map(\.id))
        .dropDestination(for: URL.self) { urller, _ in
            birak(urller)
        } isTargeted: { hedefte in
            withAnimation(Tema.Hareket.dokunus) { birakmaHedefi = hedefte }
        }
        // Yalnız düzenleme etkileşimi (klavye girdisi): tıklayınca odak alır, böylece ⌘V buraya
        // gelir; düğme gibi "etkinleştirme" odağı istemez (tam klavye erişimi kapalıyken Tab durağı olmaz).
        .focusable(interactions: .edit)
        .focusEffectDisabled()
        .focused($odakta)
        .onPasteCommand(of: [.plainText, .utf8PlainText, .text]) { _ in yapistir() }
        .onAppear { odakta = true }
        .confirmationDialog("Bu metni silmek istiyor musun?", isPresented: $silmeSoruluyor,
                            titleVisibility: .visible, presenting: silinecek) { metin in
            Button("Sil", role: .destructive) { sil(metin) }
            Button("Vazgeç", role: .cancel) { silinecek = nil }
        } message: { metin in
            Text("“\(metin.baslik)” ve okuma ilerlemesi silinir. Öğrendiğin kelimeler ve resimleri kalır.")
        }
    }

    // MARK: Eylemler

    private func ac(_ metin: Metin) {
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { durum.bolum = .oku(metin.id) }
    }

    private func yapistir() {
        guard let ham = NSPasteboard.general.string(forType: .string),
              !ham.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            hata = "Panoda metin yok. Bir metni kopyalayıp yeniden dene."
            return
        }
        hata = nil
        Task {
            do {
                if let metin = try await durum.metinEkle(ham, kaynak: .yapistirma) { ac(metin) }
            } catch {
                hata = "Metin kaydedilemedi. Diskte yer olduğundan emin ol."
            }
        }
    }

    private func birak(_ urller: [URL]) -> Bool {
        let uygun = urller.filter(DosyaBirakma.kabulEdilir)
        guard !uygun.isEmpty else {
            hata = "Yalnız .txt ve .md dosyaları eklenebilir."
            return false
        }
        hata = nil
        Task { await dosyalariEkle(uygun) }
        return true
    }

    /// Dosyaları sırayla okur ve ekler. Tek dosyada metin hemen açılır; çok dosyada Kitaplık'ta kalınır.
    private func dosyalariEkle(_ urller: [URL]) async {
        var son: Metin? = nil
        var okunamayan = 0
        for url in urller {
            let ham: String? = await Task.detached(priority: .userInitiated) { () -> String? in
                // Boyut okumadan önce denetlenir: büyük bir dosya belleğe hiç alınmaz.
                guard let boyut = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                      boyut <= DosyaBirakma.enBuyukBayt,
                      let veri = try? Data(contentsOf: url) else { return nil }
                return dosyaMetni(veri)
            }.value
            guard let ham else { okunamayan += 1; continue }
            let metin = DosyaBirakma.markdownMu(url) ? markdownSadelestir(ham) : ham
            do {
                if let eklenen = try await durum.metinEkle(metin, kaynak: .dosya) {
                    son = eklenen
                } else {
                    okunamayan += 1
                }
            } catch {
                hata = "Metin kaydedilemedi. Diskte yer olduğundan emin ol."
                return
            }
        }
        if okunamayan > 0 {
            hata = urller.count == 1
                ? "Bu dosya okunamadı. Düz metin (.txt ya da .md) olduğundan emin ol."
                : "\(okunamayan) dosya okunamadı. Düz metin (.txt ya da .md) olduklarından emin ol."
        }
        if urller.count == 1, let son { ac(son) }
    }

    private func silmeyiSor(_ metin: Metin) {
        silinecek = metin
        silmeSoruluyor = true
    }

    private func sil(_ metin: Metin) {
        silinecek = nil
        Task {
            do {
                try await durum.metinSil(metin.id)
                hata = nil
            } catch {
                hata = "Metin silinemedi. Veri klasörünün yazılabilir olduğundan emin ol."
            }
        }
    }
}

// MARK: - Getirme kartı

/// "Okumak istediğin bir şey getir": tuvaldeki kesik kenarlı cam kart. Dosya sürüklenirken
/// kenar mavi olur ve kart bırakmaya davet eder. Web bağlantısı alanı Plan 3'te gelir.
private struct GetirKarti: View {
    let hata: String?
    let hedefte: Bool
    let yapistir: () -> Void
    private let sekil = RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous)

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(hedefte ? "Bırak, Kitaplık'a ekleyeyim" : "Okumak istediğin bir şey getir")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(hedefte ? Tema.Renk.de : Tema.Renk.murekkep)
                    .contentTransition(.opacity)
                Text("Metni yapıştır ya da .txt veya .md dosyasını buraya bırak. Okul mektubu, haber, ders kitabı sayfası, ne olursa.")
                    .font(.system(size: 14))
                    .foregroundStyle(Tema.Renk.ikincil)
                    .fixedSize(horizontal: false, vertical: true)
                if let hata {
                    Label {
                        Text(hata)
                    } icon: {
                        Image(systemName: "exclamationmark.circle.fill")
                            .symbolRenderingMode(.hierarchical)
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(Tema.Renk.het)
                    .padding(.top, 4)
                    .transition(.opacity)
                }
            }
            Spacer(minLength: 12)
            Button(action: yapistir) {
                HStack(spacing: 8) {
                    Label("Yapıştır", systemImage: "doc.on.clipboard")
                        .font(.system(size: 14, weight: .semibold))
                    Text("⌘V")
                        .font(.system(size: 13, weight: .medium))
                        .opacity(0.6)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 6)
                // .extraLarge kapsül ~38 pt; tuvaldeki 44 pt yüksekliğe tamamlar.
                .padding(.vertical, 3)
            }
            .buttonStyle(.glassProminent)
            .tint(Tema.Renk.dugme)
            .buttonBorderShape(.capsule)
            .controlSize(.extraLarge)
            .help("Panodaki metni Kitaplık'a ekle (⌘V)")
        }
        .padding(.vertical, 18)
        .padding(.leading, 24)
        .padding(.trailing, 18)
        .camYuzey(sekil)
        .background(Tema.Renk.de.opacity(hedefte ? 0.06 : 0), in: sekil)
        .overlay(sekil.strokeBorder(hedefte ? Tema.Renk.de.opacity(0.7) : Tema.Renk.murekkep.opacity(0.22),
                                    style: StrokeStyle(lineWidth: hedefte ? 2 : 1.5, dash: [6, 5])))
        .accessibilityElement(children: .contain)
        .accessibilityHint("Metin yapıştırabilir ya da .txt veya .md dosyası bırakabilirsin.")
    }
}

/// Boş durumun altındaki ipucu: "Bir Hollandaca metin yapıştır (⌘V)", tuş çipiyle.
private struct YapistirIpucu: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.on.clipboard")
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 13))
            Text("Bir Hollandaca metin yapıştır")
                .font(.system(size: 13, weight: .medium))
            Text("⌘V")
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Tema.Renk.murekkep.opacity(0.06),
                            in: RoundedRectangle(cornerRadius: Tema.Kose.cip, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Tema.Kose.cip, style: .continuous)
                    .strokeBorder(Tema.Renk.ayirici, lineWidth: 0.5))
        }
        .foregroundStyle(Tema.Renk.ikincil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bir Hollandaca metin yapıştır, Komut V")
    }
}

// MARK: - Metin kartı

/// Metin kartı: üç resimli kapak, Fraunces başlık, kaynak satırı. 18 pt köşe.
private struct MetinKarti: View {
    let metin: Metin
    /// Eklenme sırası (`kapakRenkSiralari`): komşu kartlar farklı pastel alır, ekleme renkleri kaydırmaz.
    let renkSirasi: Int
    let ac: () -> Void
    let sil: () -> Void

    var body: some View {
        let altSatir = kaynakSatiri(metin)
        Button(action: ac) {
            // Tuvaldeki aralıklar: 14 iç boşluk, 12 dikey ara.
            VStack(alignment: .leading, spacing: 12) {
                Kapak(metin: metin, renkSirasi: renkSirasi)
                // Kaynak satırı başlığın hemen altında (tuvaldeki gibi); iki satırlık başlık yeri
                // bloğun altında ayrılır: bir satırdaki kartlar yine eşit boyda.
                ZStack(alignment: .topLeading) {
                    basliklar(baslik: "A\nA", altSatir: altSatir).hidden()
                    basliklar(baslik: metin.baslik, altSatir: altSatir)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(KartBicimi())
        .contextMenu {
            Button("Aç", systemImage: "book.pages", action: ac)
            Divider()
            Button("Sil", systemImage: "trash", role: .destructive, action: sil)
        }
        .accessibilityLabel("\(metin.baslik), \(altSatir)")
        .accessibilityHint("Okumak için aç")
        .accessibilityAction(named: "Sil", sil)
    }

    private func basliklar(baslik: String, altSatir: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(baslik)
                .font(Tema.Yazi.baslik(19, agirlik: 600))
                .foregroundStyle(Tema.Renk.murekkep)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.locale, Locale(identifier: "nl_NL"))
            Text(altSatir)
                .font(.system(size: 13))
                .monospacedDigit()
                .foregroundStyle(Tema.Renk.soluk)
                .lineLimit(1)
        }
    }
}

/// Kapak: metnin ilk sayfasında çizimi olan ilk üç kelimenin resmi (ortadaki biraz büyük,
/// yanlar hafifçe altına girer). Resim yoksa yumuşak renkli boş kapak.
private struct Kapak: View {
    let metin: Metin
    let renkSirasi: Int
    @Environment(UygulamaDurumu.self) private var durum
    @State private var ilkSayfa: IlkSayfa? = nil

    private struct IlkSayfa {
        let belirtecler: [Belirtec]
        let cozum: SayfaCozumu?
    }

    var body: some View {
        let resimler = ilkSayfa.map {
            kapakResimleri(belirtecler: $0.belirtecler, cozum: $0.cozum, kelimeler: durum.kelimeler)
        } ?? []
        RoundedRectangle(cornerRadius: Tema.Kose.cip, style: .continuous)
            .fill(Tema.Renk.kapak(renkSirasi))
            .frame(height: 92)
            .overlay {
                if !resimler.isEmpty {
                    UcResim(resimler: resimler)
                } else if ilkSayfa != nil {
                    // Resimsiz metin: resimli kapaklarla aynı kâğıt mat (64 pt + 3 pt halka), içinde
                    // sakin bir kitap simgesi. Resimler geldikçe yerini onlar alır.
                    Image(systemName: "text.book.closed")
                        .font(.system(size: 24, weight: .regular))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Tema.Renk.soluk)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(Tema.Renk.resimKagidi))
                        .padding(3)
                        .background(Circle().fill(Tema.Renk.halka)
                            .shadow(color: Color.black.opacity(0.12), radius: 2, y: 1))
                        .transition(.opacity)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: Tema.Kose.cip, style: .continuous)
                .strokeBorder(Tema.Renk.ayirici, lineWidth: 0.5))
            .task(id: metin.id) {
                guard let ilk = metin.sayfalar.first else {
                    ilkSayfa = IlkSayfa(belirtecler: [], cozum: nil)
                    return
                }
                let veri = await durum.depo.cozum(metin: metin.id, sayfa: 0)
                ilkSayfa = IlkSayfa(belirtecler: belirtecle(ilk), cozum: sayfaCozumu(veri))
            }
            .accessibilityHidden(true)
    }
}

/// Tuvaldeki üçlü: 64 / 72 / 64 pt resimler, dışlarında 3 pt `#FFFDF8` halka (tuvaldeki
/// `box-shadow: 0 0 0 3px #FFFDF8`), yanlar 10 pt bindirmeli. Resimler planın boyutlarında
/// (64, 72) çizilir; halka resmin dışına eklenir. Halka iki görünümde de aynı açık kâğıttır:
/// koyuda koyu halka resmi kalın siyah bir çizgiyle çerçeveliyordu (CI g10-1).
private struct UcResim: View {
    let resimler: [String]
    private static let halka: CGFloat = 3

    var body: some View {
        HStack(spacing: -10) {
            ForEach(Array(resimler.enumerated()), id: \.element) { sira, yol in
                let buyuk = resimler.count != 2 && sira == resimler.count / 2
                // Tek temiz mat (tuval): resmin kendi iç halkası ve gölgesi kapalı, gölge matta.
                SVGResmi(yol, boyut: buyuk ? 72 : 64, cerceve: false)
                    .padding(Self.halka)
                    .background(Circle().fill(Tema.Renk.halka)
                        .shadow(color: Color.black.opacity(0.12), radius: 2, y: 1))
                    .zIndex(buyuk ? 1 : 0)
            }
        }
    }
}

// MARK: - Kart biçimi

/// Kart düğmesi: üstüne gelince hafifçe kalkar (`1.015` + gölge), basılınca içe çöker.
/// "Hareketi azalt" açıkken ölçek değişmez; yalnız gölge ve ton değişir.
struct KartBicimi: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        KartGovdesi(etiket: configuration.label, basili: configuration.isPressed)
    }
}

private struct KartGovdesi<Etiket: View>: View {
    let etiket: Etiket
    let basili: Bool
    @State private var uzerinde = false
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    private let sekil = RoundedRectangle(cornerRadius: Tema.Kose.kart, style: .continuous)

    private var olcek: CGFloat {
        guard !hareketiAzalt else { return 1 }
        return basili ? 0.98 : (uzerinde ? 1.015 : 1)
    }

    var body: some View {
        etiket
            .background(Tema.Renk.kartYuzeyi, in: sekil)
            .overlay(sekil.fill(Tema.Renk.murekkep.opacity(basili ? 0.04 : 0)))
            .shadow(color: Color.black.opacity(uzerinde ? 0.12 : 0.08), radius: uzerinde ? 18 : 13, y: uzerinde ? 10 : 8)
            .scaleEffect(olcek)
            .contentShape(sekil)
            .onHover { uzerinde = $0 }
            .animation(hareketiAzalt ? Tema.Hareket.solma : Tema.Hareket.yay, value: uzerinde)
            .animation(Tema.Hareket.dokunus, value: basili)
    }
}
#endif
