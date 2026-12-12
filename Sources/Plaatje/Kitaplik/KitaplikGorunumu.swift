#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI
import UniformTypeIdentifiers

/// Kitaplık (tuvaldeki `Kitaplik.dc.html`): üstte metin getirme kartı (⌘V, .txt/.md/.epub bırakma ve web
/// bağlantısı), altta uyarlanabilir ızgarada metin kartları; çözülmüş metnin kartında "%x anlıyorsun" çubuğu
/// (e-kitapta bütün bölümler çözülene dek altında "çözülen bölümlere göre"), kolay sayfası olan metnin kartında
/// altta "Asıl · %71 / Kolay · %88" seçimi.
struct KitaplikGorunumu: View {
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    /// Dosya sürüklenirken getirme kartı vurgulanır.
    @State private var birakmaHedefi = false
    /// Silme onayı bekleyen metin.
    @State private var silinecek: Metin? = nil
    @State private var silmeSoruluyor = false
    /// ⌘V düzen menüsünün Yapıştır komutuyla gelir; görünüm odaktayken (metin alanı odakta değilken) çalışır.
    @FocusState private var odakta: Bool

    /// Izgaranın genişliği: "Asıl / Kolay" seçim satırının yeri satır başına buna göre ayrılır (R3-32).
    @State private var izgaraGenisligi: CGFloat = 0

    /// Kartın en küçük genişliği ve kartlar arası boşluk (sütunlar ve `izgaraSutunSayisi` aynı ölçüyü kullanır).
    private static let kartEnAz: CGFloat = 270
    private static let aralik: CGFloat = 18
    private var sutunlar: [GridItem] {
        [GridItem(.adaptive(minimum: Self.kartEnAz), spacing: Self.aralik, alignment: .top)]
    }

    private var sutunSayisi: Int {
        izgaraSutunSayisi(genislik: Double(izgaraGenisligi), enAz: Double(Self.kartEnAz), aralik: Double(Self.aralik))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                // Geri yüklemenin açılış notu: bu açılışta bir kez, kapatılabilir (R3-2: yalnız alındıyla).
                if let not = acilisNotu(durum.geriYuklemeSonucu, kurtarilan: durum.kurtarilanGuvenlikYedegi) {
                    AcilisSeridi(metin: not.metin, simge: not.simge, finder: not.finderdaGoster,
                                 ekranModu: durum.ekranModu, kapat: acilisNotunuKapat)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                Text("Kitaplık")
                    .font(Tema.Yazi.baslik(40))
                    .foregroundStyle(Tema.Renk.murekkep)
                    .accessibilityAddTraits(.isHeader)

                GetirKarti(hata: durum.kitaplikNotu, hedefte: birakmaHedefi, baglantiKapali: baglantiKapali,
                           yapistir: yapistir, baglantiGonder: { baglantiyiEkle(durum.baglantiAlani) })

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
                    // Seçim satırının yeri yalnız seçimli kart bulunan ızgara satırlarında ayrılır (R3-32).
                    let yerler = secimYeriAyrilir(durum.metinler.map { durum.kolayAnlayislari[$0.id] != nil },
                                                  sutun: sutunSayisi)
                    // E-kitabın yüzde notu (R4-19) da aynı kuralla: notlu kartın satırındaki kartlar eşit boyda.
                    let notlar = durum.metinler.map { kitapYuzdeNotu($0, durum.metinAnlayislari[$0.id]) }
                    let notYerleri = secimYeriAyrilir(notlar.map { $0 != nil }, sutun: sutunSayisi)
                    LazyVGrid(columns: sutunlar, spacing: Self.aralik) {
                        ForEach(Array(durum.metinler.enumerated()), id: \.element.id) { i, metin in
                            MetinKarti(metin: metin, renkSirasi: renkler[metin.id] ?? 0,
                                       yuzde: durum.metinAnlayislari[metin.id]?.anlayis.yuzde,
                                       yuzdeNotu: notlar.indices.contains(i) ? notlar[i] : nil,
                                       notYeriAyir: notYerleri.indices.contains(i) && notYerleri[i],
                                       kolay: durum.kolayAnlayislari[metin.id],
                                       yerAyir: yerler.indices.contains(i) && yerler[i],
                                       ac: { ac(metin) },
                                       sil: { silmeyiSor(metin) },
                                       surumSec: { surumSec(metin, kolay: $0) })
                                .transition(.opacity.combined(with: .scale(scale: hareketiAzalt ? 1 : 0.96)))
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { genislikOlculdu($0) }
                    // Satırın yeri açılıp kapanınca kartlar yay ile uzar/kısalır ("Hareketi azalt"ta solma).
                    .animation(Tema.Hareket.uygun(hareketiAzalt), value: yerler)
                    .animation(Tema.Hareket.uygun(hareketiAzalt), value: notYerleri)
                }
            }
            .padding(.top, 26)
            .padding(.horizontal, 28)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.metinler.map(\.id))
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.geriYuklemeSonucu)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: durum.kurtarilanGuvenlikYedegi)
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
        .onPasteCommand(of: [.plainText, .utf8PlainText, .text, .url]) { _ in yapistir() }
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

    private func acilisNotunuKapat() {
        guard !durum.ekranModu else { return }
        durum.acilisNotunuKapat()
    }

    private func ac(_ metin: Metin) {
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { durum.bolum = .oku(metin.id) }
    }

    /// İlk ölçüm animasyonsuz (kartlar açılışta büyüyerek gelmesin); sonraki genişlik değişimleri (pencere
    /// boyutu) satırların yerini yay ile değiştirir.
    private func genislikOlculdu(_ yeni: CGFloat) {
        guard yeni != izgaraGenisligi else { return }
        if izgaraGenisligi == 0 {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { izgaraGenisligi = yeni }
        } else {
            izgaraGenisligi = yeni
        }
        if durum.ekranModu {
            let secimli = durum.metinler.filter { durum.kolayAnlayislari[$0.id] != nil }.count
            let sutun = izgaraSutunSayisi(genislik: Double(yeni), enAz: Double(Self.kartEnAz), aralik: Double(Self.aralik))
            FileHandle.standardError.write(Data(("ekran: kitaplık ızgara \(Int(yeni)) pt sütun \(sutun) "
                + "seçimli kart \(secimli)\n").utf8))
        }
    }

    /// Karttaki "Asıl / Kolay" seçimi: metni açmaz, yalnız sürümü değiştirir (Oku'daki seçimle aynı alan).
    private func surumSec(_ metin: Metin, kolay: Bool) {
        withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { durum.kolayGorunumu(metin.id, kolay) }
    }

    /// Örnek kitaplıkta bağlantı alanı kapalı; yapıştırılan ve bırakılan bağlantılar da yok sayılır (R3-27).
    /// Ekran modunda alan etkin görünür (düğmeleri bir şey yapmaz).
    private var baglantiKapali: Bool { durum.ornekModu && !durum.ekranModu }

    private func yapistir() {
        let pano = NSPasteboard.general
        guard let ham = pano.string(forType: .string) ?? pano.string(forType: .URL),
              !ham.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            durum.kitaplikNotu = "Panoda metin yok. Bir metni kopyalayıp yeniden dene."
            return
        }
        // Panodaki tek bir http(s) adresi metin değil, bağlantı olarak eklenir.
        if case .baglanti(let url) = yapistirmaTuru(ham) {
            guard !baglantiKapali else { return }
            baglantiyiEkle(url.absoluteString)
            return
        }
        durum.kitaplikNotu = nil
        durum.baglantiHatasiniKapat()
        Task {
            do {
                if let metin = try await durum.metinEkle(ham, kaynak: .yapistirma) { ac(metin) }
            } catch {
                durum.kitaplikNotu = Self.kaydedilemedi
            }
        }
    }

    private static let kaydedilemedi = "Metin kaydedilemedi. Diskte yer olduğundan emin ol."

    private func birak(_ urller: [URL]) -> Bool {
        let uygun = urller.filter(DosyaBirakma.kabulEdilir)
        // Dosya değil, bir web bağlantısı (Safari'den sürüklenen adres) bırakıldı.
        if uygun.isEmpty, let baglanti = urller.lazy.compactMap(DosyaBirakma.webBaglantisi).first {
            guard !baglantiKapali else { return false }
            baglantiyiEkle(baglanti.absoluteString)
            return true
        }
        guard !uygun.isEmpty else {
            durum.kitaplikNotu = KitaplikMetni.yalnizBunlar
            return false
        }
        durum.kitaplikNotu = nil
        durum.baglantiHatasiniKapat()
        // E-kitaplar düz metin yoluna (2 MB sınırı, metin kod çözme) hiç girmez (R4-3). Tek dosya bırakıldıysa
        // eklenen metin açılır; birden çok dosyada Kitaplık'ta kalınır.
        let kitaplar = uygun.filter(DosyaBirakma.epubMu)
        let metinler = uygun.filter { !DosyaBirakma.epubMu($0) }
        let tek = uygun.count == 1
        Task {
            if !kitaplar.isEmpty { await kitaplariEkle(kitaplar, tekse: tek) }
            if !metinler.isEmpty { await dosyalariEkle(metinler, tekse: tek) }
        }
        return true
    }

    /// Sayfayı indirir; başarıda alan temizlenir ve metin açılır (indirme sürerken Kitaplık'tan çıkıldıysa
    /// okuyucu kendiliğinden açılmaz). Not ve hata satır içinde görünür; hata penceresi yok.
    private func baglantiyiEkle(_ girdi: String) {
        guard !baglantiKapali, !girdi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        durum.kitaplikNotu = nil
        Task {
            if let metin = await durum.baglantiEkle(girdi), durum.bolum == .kitaplik { ac(metin) }
        }
    }

    /// E-kitapları sırayla okur (ana iş parçacığı dışında, bellekte; K8) ve ekler. 100 MB'tan büyük dosya
    /// belleğe hiç alınmaz. Okunamayan kitabın sakin notu Kitaplık notunda görünür (`epubHataMetni`); başlık
    /// OPF'den (yoksa dosya adından), 60 karakter kuralıyla (R4-19). Okunurken getirme kartı "E-kitap açılıyor…"
    /// der. `tekse`: bırakılan tek dosya buysa eklenen kitap açılır (yalnız hâlâ Kitaplık'taysa).
    private func kitaplariEkle(_ urller: [URL], tekse: Bool) async {
        durum.acilanKitap += 1
        defer { durum.acilanKitap -= 1 }
        var son: Metin? = nil
        var not: String? = nil
        for url in urller {
            let sonuc = await Task.detached(priority: .userInitiated) { () -> Result<Metin, EpubHatasi> in
                epubDosyasiniOku(url)
            }.value
            switch sonuc {
            case .success(let metin):
                do {
                    try await durum.kitapEkle(metin)
                    son = metin
                } catch {
                    durum.kitaplikNotu = Self.kaydedilemedi
                    return
                }
            case .failure(let h):
                not = not ?? epubHataMetni(h)
            }
        }
        if let not { durum.kitaplikNotu = not }
        // Bağlantıdaki kural: okuma sürerken Kitaplık'tan çıkıldıysa okuyucu kendiliğinden açılmaz.
        if tekse, let son, durum.bolum == .kitaplik { ac(son) }
    }

    /// Düz metin dosyalarını sırayla okur ve ekler. `tekse`: bırakılan tek dosya buysa metin hemen açılır; çok
    /// dosyada Kitaplık'ta kalınır.
    private func dosyalariEkle(_ urller: [URL], tekse: Bool) async {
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
                durum.kitaplikNotu = Self.kaydedilemedi
                return
            }
        }
        if okunamayan > 0 {
            durum.kitaplikNotu = urller.count == 1
                ? "Bu dosya okunamadı. Düz metin (.txt ya da .md) olduğundan emin ol."
                : "\(okunamayan) dosya okunamadı. Düz metin (.txt ya da .md) olduklarından emin ol."
        }
        if tekse, let son { ac(son) }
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
                durum.kitaplikNotu = nil
            } catch {
                durum.kitaplikNotu = "Metin silinemedi. Veri klasörünün yazılabilir olduğundan emin ol."
            }
        }
    }
}

// MARK: - Getirme kartı

/// "Okumak istediğin bir şey getir": tuvaldeki kesik kenarlı cam kart. Dosya sürüklenirken kenar mavi olur ve
/// kart bırakmaya davet eder. Açıklamanın sağında web bağlantısı alanı, onun sağında Yapıştır düğmesi; dar
/// pencerede alan ve düğme alt satıra sarar (tuvaldeki `flex-wrap`). Sayfa indirilirken açıklama "Sayfa
/// indiriliyor…", e-kitap okunurken küçük bir ilerlemeyle "E-kitap açılıyor…" olur; hata ve bağlantı notu
/// açıklamanın altındaki satır içi satırda görünür.
private struct GetirKarti: View {
    let hata: String?
    let hedefte: Bool
    /// Örnek kitaplıkta alan kapalı ve altında "Örnek kitaplıkta kapalı" notu (R3-27).
    let baglantiKapali: Bool
    let yapistir: () -> Void
    /// Alandaki adresle ↩.
    let baglantiGonder: () -> Void
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    private let sekil = RoundedRectangle(cornerRadius: Tema.Kose.yuzey, style: .continuous)

    private var indiriliyor: Bool {
        if case .indiriliyor = durum.baglantiDurumu { return true }
        return false
    }

    private var kitapAciliyor: Bool { durum.acilanKitap > 0 }

    /// Açıklama satırı: e-kitap açılışı, sayfa indirme ya da tuvaldeki davet.
    private var aciklamaMetni: String {
        if kitapAciliyor { return KitaplikMetni.epubAciliyor }
        if indiriliyor { return "Sayfa indiriliyor…" }
        return "Metni yapıştır, dosyayı buraya bırak ya da bir web bağlantısı ver. Okul mektubu, haber, ders kitabı sayfası, ne olursa."
    }

    /// Satır içi not: önce görünümün kendi hatası (yapıştırma, bırakma), sonra bağlantının durumu.
    private var not: SatirNotu? {
        if let hata { return SatirNotu(metin: hata, sakin: false) }
        switch durum.baglantiDurumu {
        case .hata(let metin): return SatirNotu(metin: metin, sakin: false)
        case .bekliyor: return SatirNotu(metin: iceAlmaNotu(.baglantiYok), sakin: true)
        case .bos, .indiriliyor: return nil
        }
    }

    var body: some View {
        GetirDuzeni(aralik: 14, metinEnAz: 300) {
            aciklama
            BaglantiAlani(kapali: baglantiKapali, indiriliyor: indiriliyor, gonder: baglantiGonder)
            yapistirDugmesi
        }
        .padding(.vertical, 18)
        .padding(.leading, 24)
        .padding(.trailing, 18)
        .camYuzey(sekil)
        .background(Tema.Renk.de.opacity(hedefte ? 0.06 : 0), in: sekil)
        .overlay(sekil.strokeBorder(hedefte ? Tema.Renk.de.opacity(0.7) : Tema.Renk.murekkep.opacity(0.22),
                                    style: StrokeStyle(lineWidth: hedefte ? 2 : 1.5, dash: [6, 5])))
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: not)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: indiriliyor)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: kitapAciliyor)
        .accessibilityElement(children: .contain)
        .accessibilityHint(KitaplikMetni.erisimIpucu)
        // Not görünmeden de duyulsun (indirme sonucu, alan odakta değilken gelebilir).
        .onChange(of: not) { _, yeni in
            if let yeni { AccessibilityNotification.Announcement(AttributedString(yeni.metin)).post() }
        }
    }

    private var aciklama: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(hedefte ? "Bırak, Kitaplık'a ekleyeyim" : "Okumak istediğin bir şey getir")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(hedefte ? Tema.Renk.de : Tema.Renk.murekkep)
                .contentTransition(.opacity)
            HStack(alignment: .center, spacing: 8) {
                if kitapAciliyor {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
                Text(aciklamaMetni)
                    .font(.system(size: 14))
                    .foregroundStyle(Tema.Renk.ikincil)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
            if let not {
                Label {
                    Text(not.metin)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: not.sakin ? "wifi.slash" : "exclamationmark.circle.fill")
                        .symbolRenderingMode(.hierarchical)
                }
                .font(.system(size: 13))
                .foregroundStyle(not.sakin ? Tema.Renk.ikincil : Tema.Renk.het)
                .padding(.top, 4)
                .transition(.opacity)
            }
        }
    }

    private var yapistirDugmesi: some View {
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
}

/// Getirme kartının satır içi notu: hata (turuncu, ünlem) ya da sakin bağlantı notu (ikincil, `wifi.slash`).
private struct SatirNotu: Equatable {
    let metin: String
    let sakin: Bool
}

/// Tuvaldeki `flex-wrap`: açıklama (ilk alt görünüm) en az `metinEnAz` genişlikle solda, alan ve düğme sağda;
/// sığmazsa alan ve düğme açıklamanın altında yeni bir satıra sarar. Bir satırdakiler dikeyde ortalanır.
private struct GetirDuzeni: Layout {
    var aralik: CGFloat = 14
    /// Tuvaldeki `flex: 1 1 300px`.
    var metinEnAz: CGFloat = 300

    private struct Olcu {
        let tekSatir: Bool
        let metin: CGSize
        let digerleri: [CGSize]
        var satir: CGFloat { digerleri.map(\.height).max() ?? 0 }
    }

    private func olc(_ genislik: CGFloat?, _ subviews: Subviews) -> (Olcu, CGFloat) {
        let digerleri = subviews.dropFirst().map { $0.sizeThatFits(.unspecified) }
        let sag = digerleri.reduce(0) { $0 + $1.width + aralik }
        let g = genislik.flatMap { $0.isFinite ? $0 : nil } ?? metinEnAz + sag
        let tek = g - sag >= metinEnAz
        let metinGenisligi = tek ? g - sag : g
        let yukseklik = subviews.first?.sizeThatFits(ProposedViewSize(width: metinGenisligi, height: nil)).height ?? 0
        return (Olcu(tekSatir: tek, metin: CGSize(width: metinGenisligi, height: yukseklik), digerleri: digerleri), g)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let (o, g) = olc(proposal.width, subviews)
        let yukseklik = o.tekSatir ? max(o.metin.height, o.satir) : o.metin.height + aralik + o.satir
        return CGSize(width: g, height: yukseklik)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let ilk = subviews.first else { return }
        let (o, _) = olc(bounds.width, subviews)
        let metinOnerisi = ProposedViewSize(width: o.metin.width, height: o.metin.height)
        let satirOrtasi: CGFloat
        var x: CGFloat
        if o.tekSatir {
            ilk.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: metinOnerisi)
            satirOrtasi = bounds.midY
            x = bounds.minX + o.metin.width + aralik
        } else {
            ilk.place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading, proposal: metinOnerisi)
            satirOrtasi = bounds.minY + o.metin.height + aralik + o.satir / 2
            x = bounds.minX
        }
        for (alt, boyut) in zip(subviews.dropFirst(), o.digerleri) {
            alt.place(at: CGPoint(x: x, y: satirOrtasi), anchor: .leading, proposal: ProposedViewSize(boyut))
            x += boyut.width + aralik
        }
    }
}

/// Tuvaldeki bağlantı alanı: 220 × 44 pt kapsül (22 pt köşe), beyaz %90 zemin, 1 pt mürekkep %18 kenar, 16 pt
/// yazı, `https://…` yer tutucu. ↩ sayfayı indirir. İndirilirken salt okunur ve sağında küçük ilerleme;
/// örnek kitaplıkta kapalı (soluk) ve altında 12 pt not.
private struct BaglantiAlani: View {
    let kapali: Bool
    let indiriliyor: Bool
    let gonder: () -> Void
    @Environment(UygulamaDurumu.self) private var durum
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @FocusState private var odakta: Bool
    @State private var uzerinde = false

    private static let genislik: CGFloat = 220
    private static let yukseklik: CGFloat = 44
    /// Kenar: odakta mavi, üstüne gelince biraz koyu, yoksa tuvaldeki mürekkep %18.
    private var kenar: Color {
        if odakta, !kapali { return Tema.Renk.de.opacity(0.7) }
        return Tema.Renk.murekkep.opacity(uzerinde && !kapali && !indiriliyor ? 0.3 : 0.18)
    }

    var body: some View {
        let sekil = Capsule(style: .continuous)
        VStack(alignment: .leading, spacing: 5) {
            TextField("Web bağlantısı",
                      text: Binding(get: { durum.baglantiAlani }, set: { durum.baglantiAlaniniYaz($0) }),
                      prompt: Text(verbatim: "https://…").foregroundStyle(Tema.Renk.soluk))
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .foregroundStyle(Tema.Renk.murekkep)
                .textContentType(.URL)
                .autocorrectionDisabled()
                .lineLimit(1)
                .focused($odakta)
                .onSubmit(gonder)
                .disabled(kapali || indiriliyor)
                .padding(.leading, 16)
                .padding(.trailing, indiriliyor ? 40 : 16)
                .frame(width: Self.genislik, height: Self.yukseklik)
                .background(Tema.Renk.baglantiZemini, in: sekil)
                .overlay(sekil.strokeBorder(kenar, lineWidth: odakta && !kapali ? 1.5 : 1))
                .overlay(alignment: .trailing) {
                    if indiriliyor {
                        ProgressView()
                            .controlSize(.small)
                            .padding(.trailing, 14)
                            .accessibilityLabel("Sayfa indiriliyor")
                            .transition(.opacity)
                    }
                }
                .contentShape(sekil)
                .onHover { uzerinde = $0 }
                .animation(Tema.Hareket.dokunus, value: uzerinde)
                .animation(Tema.Hareket.uygun(hareketiAzalt), value: odakta)
                .opacity(kapali ? 0.5 : 1)
                .accessibilityLabel("Web bağlantısı")
                .help(kapali ? ornekKitaplikNotu : "Bir web sayfasının adresini yapıştır ve ↩'ye bas")
            if kapali {
                Text(ornekKitaplikNotu)
                    .font(.system(size: 12))
                    .foregroundStyle(Tema.Renk.soluk)
                    .padding(.leading, 16)
            }
        }
    }
}

/// Boş durumun altındaki ipucu: "Bir Hollandaca metin yapıştır (⌘V)", tuş çipiyle.
/// Geri yüklemenin açılış şeridi: sakin cam satır, "Finder'da göster" (güvenlik yedeği) ve kapatma düğmesi.
/// Metin ve simge çekirdekten (`acilisNotu`). Ekran modunda düğmeler bir şey yapmaz.
private struct AcilisSeridi: View {
    let metin: String
    let simge: String
    let finder: URL?
    let ekranModu: Bool
    let kapat: () -> Void
    @State private var kapatUstunde = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: simge)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Tema.Renk.de)
                .font(.system(size: 15, weight: .medium))
                .accessibilityHidden(true)
            Text(metin)
                .font(.system(size: 13.5))
                .foregroundStyle(Tema.Renk.murekkep)
                .fixedSize(horizontal: false, vertical: true)
            if let finder {
                Button("Finder'da göster") {
                    guard !ekranModu else { return }
                    NSWorkspace.shared.activateFileViewerSelecting([finder])
                }
                .buttonStyle(.link)
                .font(.system(size: 13.5, weight: .medium))
                .help("Güvenlik yedeğini Finder'da göster")
            }
            Spacer(minLength: 8)
            Button(action: kapat) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(kapatUstunde ? Tema.Renk.murekkep : Tema.Renk.soluk)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Tema.Renk.murekkep.opacity(kapatUstunde ? 0.08 : 0)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { ustunde in withAnimation(Tema.Hareket.dokunus) { kapatUstunde = ustunde } }
            .accessibilityLabel("Notu kapat")
            .help("Notu kapat")
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 11)
        .camYuzey(RoundedRectangle(cornerRadius: Tema.Kose.satir, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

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

/// Metin kartı: üç resimli kapak, Fraunces başlık, kaynak satırı, anlayış çubuğu ve (kolay sayfası olan
/// metinde) "Asıl / Kolay" seçimi. 18 pt köşe. Kart kabı açma düğmesini ve seçimi alt alta taşır (iç içe
/// düğme yok); kartın zemini, kalkışı ve basılması kabı sarar.
private struct MetinKarti: View {
    let metin: Metin
    /// Eklenme sırası (`kapakRenkSiralari`): komşu kartlar farklı pastel alır, ekleme renkleri kaydırmaz.
    let renkSirasi: Int
    /// Asıl anlayış yüzdesi; hiçbir sayfası çözülmediyse nil (çubuk görünmez, yeri ayrılır).
    let yuzde: Int?
    /// E-kitabın bütün bölümleri çözülene dek yüzdenin altındaki "çözülen bölümlere göre" (`kitapYuzdeNotu`, R4-19).
    let yuzdeNotu: String?
    /// Notsuz kartta notun satırı gizlice ayrılır mı: ızgara satırında notlu bir kart varsa (R3-32).
    let notYeriAyir: Bool
    /// Kolay yüzde (R3-5); metnin hiç kolay sayfası yoksa nil (seçim görünmez).
    let kolay: MetinAnlayisi?
    /// Seçimsiz kartta seçim satırının yeri gizlice ayrılır mı: ızgara satırında seçimli bir kart varsa
    /// (`secimYeriAyrilir`, R3-32). Seçimsiz satırlarda kart Plan 2'deki boydadır.
    let yerAyir: Bool
    let ac: () -> Void
    let sil: () -> Void
    /// `true`: Kolay, `false`: Asıl. Metni açmaz.
    let surumSec: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @State private var basili = false

    /// Kart kolay sürümü mü gösteriyor (seçim varsa ve metin kolay sürümdeyse).
    private var kolaySecili: Bool { kolay != nil && metin.kolayGorunum == true }
    /// Çubuktaki yüzde: seçili sürümünkü (tuvalde Kolay seçili kartın çubuğu %88).
    private var gosterilenYuzde: Int? { kolaySecili ? kolay?.anlayis.yuzde : yuzde }

    var body: some View {
        let altSatir = kaynakSatiri(metin)
        let gosterilen = gosterilenYuzde
        let kaynak = kaynakAdresi(metin)
        VStack(alignment: .leading, spacing: 0) {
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
                    // Yüzde yoksa çubuk görünmez, ama satırın yeri ayrılır: ızgaradaki kartlar eşit boyda (R2-32).
                    // E-kitabın notu yüzdenin altında, sağa yaslı; notsuz kart notlu satırda yeri gizlice ayırır.
                    VStack(alignment: .trailing, spacing: 4) {
                        if let gosterilen {
                            AnlayisCubugu(yuzde: gosterilen)
                                .transition(.opacity)
                        } else {
                            AnlayisCubugu(yuzde: 0)
                                .hidden()
                                .accessibilityHidden(true)
                        }
                        if let yuzdeNotu, gosterilen != nil {
                            YuzdeNotu(metin: yuzdeNotu)
                                .transition(.opacity)
                        } else if notYeriAyir || yuzdeNotu != nil {
                            YuzdeNotu(metin: "A")
                                .hidden()
                                .accessibilityHidden(true)
                        }
                    }
                }
                .padding([.top, .horizontal], 14)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(KartDugmesiBicimi(basili: $basili))
            .accessibilityLabel(erisimEtiketi(altSatir, yuzde: gosterilen, kolay: kolay.map { _ in kolaySecili }))
            .accessibilityHint("Okumak için aç")
            .accessibilityActions {
                if let kaynak {
                    Button("Kaynağı aç") { NSWorkspace.shared.open(kaynak) }
                }
                Button("Sil", action: sil)
            }
            // Web bağlantısından gelen metinde fare kartın üstünde durunca kaynağın sunucusu görünür.
            .modifier(KaynakIpucu(sunucu: kaynak?.host()))

            // Seçim yalnız kolay sayfası olan metinde görünür. Seçimli kartın satırındaki öbür kartlar yeri
            // gizlice ayırır: bir ızgara satırındaki kartlar eşit boyda (R3-32, R2-32).
            if let kolay {
                SurumSecimi(kolay: kolaySecili, asilYuzde: yuzde, kolayYuzde: kolay.anlayis.yuzde,
                            hazirlaniyor: false, bicim: .kart, sec: surumSec)
                    .padding([.horizontal, .bottom], 14)
                    .transition(.opacity)
            } else if yerAyir {
                SurumSecimi(kolay: false, asilYuzde: nil, kolayYuzde: nil, hazirlaniyor: false,
                            bicim: .kart, sec: { _ in })
                    .padding([.horizontal, .bottom], 14)
                    .hidden()
                    .accessibilityHidden(true)
            } else {
                // Seçimsiz satır: alt boşluk Plan 2'deki 14 pt'ye tamamlanır.
                Color.clear.frame(height: 2).accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: gosterilen)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: yuzdeNotu)
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: kolay != nil)
        .modifier(KartBicimi(basili: basili))
        .contextMenu {
            Button("Aç", systemImage: "book.pages", action: ac)
            if let kaynak {
                Button("Kaynağı aç", systemImage: "safari") { NSWorkspace.shared.open(kaynak) }
            }
            Divider()
            Button("Sil", systemImage: "trash", role: .destructive, action: sil)
        }
        .accessibilityElement(children: .contain)
    }

    /// `kolay`: seçimi olan kartta seçili sürüm (yüzdenin hangi sürüme ait olduğu söylenir); yoksa nil.
    private func erisimEtiketi(_ altSatir: String, yuzde: Int?, kolay: Bool?) -> String {
        var etiket = "\(metin.baslik), \(altSatir)"
        if let yuzde {
            etiket += ", %\(yuzde) anlıyorsun"
            if let yuzdeNotu { etiket += ", \(yuzdeNotu)" }
        }
        if let kolay { etiket += ", \(surumEtiketi(kolay: kolay, yuzde: nil).erisim)" }
        return etiket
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

/// Kaynak sunucusunun ipucu (`.help`); adressiz metinde ipucu yok.
private struct KaynakIpucu: ViewModifier {
    let sunucu: String?

    func body(content: Content) -> some View {
        if let sunucu {
            content.help(Text(verbatim: sunucu))
        } else {
            content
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

// MARK: - Anlayış çubuğu

/// Tuvaldeki çubuk: 8 pt yükseklik, 4 pt köşe, iz mürekkep %8, dolgu tarama yeşili; sağda 13 pt yarı
/// kalın "%x anlıyorsun". Dolgu ilk görünüşte yay ile 0'dan büyür; "Hareketi azalt"ta yalnız belirir.
private struct AnlayisCubugu: View {
    let yuzde: Int
    @Environment(\.accessibilityReduceMotion) private var hareketiAzalt
    @State private var gorundu = false

    /// Tarama yeşili `#4F9D69` (iki görünümde de aynı).
    private static let dolgu = Color(nsColor: NSColor(onaltilik: 0x4F9D69))
    private let sekil = RoundedRectangle(cornerRadius: 4, style: .continuous)

    var body: some View {
        HStack(spacing: 10) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    sekil.fill(Tema.Renk.ayirici)
                    sekil.fill(Self.dolgu)
                        .frame(width: g.size.width * CGFloat(gorundu || hareketiAzalt ? min(max(yuzde, 0), 100) : 0) / 100)
                        .opacity(gorundu ? 1 : 0)
                }
            }
            .frame(height: 8)
            Text(verbatim: "%\(yuzde) anlıyorsun")
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Tema.Renk.murekkep)
                .contentTransition(.numericText(value: Double(yuzde)))
                .lineLimit(1)
                .fixedSize()
        }
        .animation(Tema.Hareket.uygun(hareketiAzalt), value: yuzde)
        .onAppear {
            withAnimation(Tema.Hareket.uygun(hareketiAzalt)) { gorundu = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "%\(yuzde) anlıyorsun"))
    }
}

/// E-kitap yüzdesinin notu: 12 pt ikincil, tek satır (VoiceOver kartın etiketinden okur).
private struct YuzdeNotu: View {
    let metin: String

    var body: some View {
        Text(metin)
            .font(.system(size: 12))
            .foregroundStyle(Tema.Renk.ikincil)
            .lineLimit(1)
            .accessibilityHidden(true)
            .help("Yüzde, şimdiye dek çözülen bölümlerin sayfalarından hesaplanır")
    }
}

// MARK: - Kart biçimi

/// Kartın zemini ve kalkışı (kabı sarar): üstüne gelince hafifçe kalkar (`1.015` + gölge), açma düğmesi
/// basılınca içe çöker. "Hareketi azalt" açıkken ölçek değişmez; yalnız gölge ve ton değişir.
struct KartBicimi: ViewModifier {
    /// Kartın açma düğmesi basılı (`KartDugmesiBicimi` bildirir).
    let basili: Bool

    func body(content: Content) -> some View {
        KartGovdesi(etiket: content, basili: basili)
    }
}

/// Kartın açma düğmesi: kendisi çizim yapmaz, basılı olduğunu kaba bildirir (zemin ve çökme kabın).
struct KartDugmesiBicimi: ButtonStyle {
    @Binding var basili: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .onChange(of: configuration.isPressed) { _, yeni in basili = yeni }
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
            .overlay(sekil.fill(Tema.Renk.murekkep.opacity(basili ? 0.04 : 0)).allowsHitTesting(false))
            .shadow(color: Color.black.opacity(uzerinde ? 0.12 : 0.08), radius: uzerinde ? 18 : 13, y: uzerinde ? 10 : 8)
            .scaleEffect(olcek)
            .contentShape(sekil)
            .onHover { uzerinde = $0 }
            .animation(hareketiAzalt ? Tema.Hareket.solma : Tema.Hareket.yay, value: uzerinde)
            .animation(Tema.Hareket.dokunus, value: basili)
    }
}
#endif
