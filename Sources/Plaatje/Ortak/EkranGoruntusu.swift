#if os(macOS)
import AppKit
import PlaatjeCore
import SwiftUI

/// `--ekran <bolum> --cikti <png> [--koyu] [--yazi <pt>]` (bölüm `kart…` ise kelime kartı okuyucunun üstünde): bölümü 1280×800 pencerede (istenirse koyu görünümde) gösterir,
/// camın ve kapak resimlerinin oturması için bekler,
/// pencereyi PNG'ye yazar ve çıkar. Gerçek Liquid Glass için pencere sunucusundan `screencapture -l`
/// ile alınır; olmazsa görünümün kendi önbellek çizimine düşer.
@MainActor
enum EkranGoruntusu {
    static func al(_ bolum: Baslatma.EkranBolumu, cikti: URL, durum: UygulamaDurumu,
                   ayarlariAc: () -> Void) async {
        NSApplication.shared.setActivationPolicy(.regular)
        if Baslatma.simdiki.koyu { NSApplication.shared.appearance = NSAppearance(named: .darkAqua) }
        NSApplication.shared.activate()
        // Gerçek imleç pencerenin üstünde kalmasın: cam düğmeler fareye doğru esner (üstüne gelme
        // durumu) ve görüntüye karışır. İmleç ana ekranın sağ kenarının ortasına alınır.
        if let ekran = NSScreen.main?.frame {
            CGWarpMouseCursorPosition(CGPoint(x: ekran.maxX - 2, y: ekran.height / 2))
        }
        durum.bolum = .kitaplik
        // Örnek verinin en yeni metni (sayfa çözümü ve resimlerle); kolay durumlarında kolay sürümlü ders
        // kitabı sayfası; kitap durumlarında örnek e-kitap.
        let acilan = bolum.kolayMetinMi
            ? durum.metinler.firstIndex { $0.id == OrnekVeri.kolayMetinKimligi }
            : bolum.kitapMetniMi
            ? durum.metinler.firstIndex { $0.id == OrnekVeri.kitapKimligi }
            : durum.metinler.indices.first
        if bolum.okuMu, let i = acilan {
            let ilk = durum.metinler[i]
            // Kenar çubuğundaki oturum kutusu tuvaldeki üç kelimeyle dolu gösterilir.
            durum.bolum = .oku(ilk.id)
            // Yalnız bellekte: ekran modu örnek veriye yazmaz.
            if let s = Baslatma.simdiki.sayfa, ilk.sayfalar.indices.contains(s) { durum.metinler[i].sonSayfa = s }
            // Kitap: 2. bölümün ilk sayfası (yalnız bellekte; konum kaydı yazılmaz).
            if bolum.kitapMetniMi, let ikinci = ilk.bolumler?.dropFirst().first,
               ilk.sayfalar.indices.contains(ikinci.ilkSayfa) {
                durum.metinler[i].sonSayfa = ikinci.ilkSayfa
            }
            durum.oturumKelimeleri = ["fiets", "regenjas", "krijt"]
                .map { KelimeAnahtari(lemma: $0, anlamNo: 1) }
                .filter { durum.kelimeler[$0]?.guncelCizim != nil }
            let yazi = Baslatma.simdiki.yazi ?? OkumaOlculeri.varsayilan
            let o = Tema.okumaOlcusu(yazi)
            let olcu = OkumaOlculeri(yazi: yazi, kutu: o.kutu)
            FileHandle.standardError.write(Data(("ekran: oku yazı \(yazi) kutu \(o.kutu) boşluk \(o.bosluk) "
                + "satır \(olcu.satirYuksekligi) resim \(olcu.resim()) üst satıra pay \(olcu.ustSatiraPay(resim: olcu.resim()))\n").utf8))
        }
        if bolum.kolayMetinMi {
            let id = OrnekVeri.kolayMetinKimligi
            let asil = durum.metinAnlayislari[id]?.anlayis.yuzde
            let kolay = durum.kolayAnlayislari[id]?.anlayis.yuzde
            FileHandle.standardError.write(Data(("ekran: kolay metin \(acilan != nil ? "var" : "YOK") "
                + "görünüm \(durum.okunanMetin?.kolayGorunum == true ? "kolay" : "asıl") "
                + "zorlama \(Baslatma.simdiki.kolayZorlamasi.map { "\($0)" } ?? "yok") "
                + "yüzde asıl \(asil.map(String.init) ?? "yok") kolay \(kolay.map(String.init) ?? "yok")\n").utf8))
        }
        if bolum.kitapMetniMi {
            let kitap = durum.okunanMetin
            let no = kitap.flatMap { bolumBul($0, sayfa: $0.sonSayfa)?.no }
            FileHandle.standardError.write(Data(("ekran: kitap bölüm \(no.map(String.init) ?? "YOK")/"
                + "\(kitap?.bolumler?.count ?? 0) liste \(bolum == .okuKitapBolumler ? "açık" : "kapalı") "
                + "satır \(kitap.flatMap { bolumKonumu($0, sayfa: $0.sonSayfa) } ?? "YOK")\n").utf8))
        }
        if bolum.kitapMetniMi || bolum == .kitaplikEpubHata {
            // R4-19 notu çekimde görünsün (Görev 9 m8): kitabın son bölümü çözülmemiş gibi, yalnız bellekte.
            await durum.ekranKitapKismiGoster()
            let kitap = durum.metinler.first { $0.id == OrnekVeri.kitapKimligi }
            let a = kitap.flatMap { durum.metinAnlayislari[$0.id] }
            FileHandle.standardError.write(Data(("ekran: kitap yüzde \(a?.anlayis.yuzde.map(String.init) ?? "YOK") "
                + "çözülen \(a.map { "\($0.cozulenSayfa)/\($0.toplamSayfa)" } ?? "YOK") "
                + "not \(kitap.flatMap { kitapYuzdeNotu($0, a) } ?? "YOK")\n").utf8))
        }
        if bolum == .kitaplikEpubHata {
            // Kitaplık notu bellekte (R4-18): korumalı bir e-kitap bırakılmış gibi; dosya okunmaz.
            durum.ekranKitaplikNotuGoster(epubHataMetni(.korumali))
            FileHandle.standardError.write(Data("ekran: kitaplık notu \(durum.kitaplikNotu ?? "YOK")\n".utf8))
        }
        if let zorlama = Baslatma.simdiki.baglantiZorlamasi { baglantiyi(zorlama, durum: durum) }
        if bolum == .okuDinle { dinlemeyi(durum: durum) }
        if bolum.ceviriMi { await ceviriyi(bolum, durum: durum) }
        if bolum == .okuSesYok {
            // Hollandaca ses yok (`--sesler yok`): Dinle'ye basılmış gibi rehber katmanı açık.
            durum.sesRehberiYeri = .dinle
            FileHandle.standardError.write(Data(("ekran: ses rehberi \(durum.seslendirici.rehber.map { "\($0)" } ?? "yok") "
                + "ses \(durum.seslendirici.sesler.count)\n").utf8))
        }
        if let kelime = bolum.kartKelimesi { karti(kelime, durum: durum) }
        if bolum.hikayeMi {
            // Hikâye (Plan 4): zorlanan durum yalnız bellekte; görünümün `.task` yenilemesinden sonra da
            // `hikayeyiSurdur`/`hikayeyiDenetle` onu yeniden uygular (R4-6). `hikaye-ayarsiz` boş veriyle zorlamasız.
            durum.bolum = .hikaye
            if let z = Baslatma.simdiki.hikayeZorlamasi { durum.hikayeZorla(z) } else { durum.hikayeEkranGunlugu() }
            // Altyazı ölçüsü (tuvalde 48 pt satır, 28 pt resim): resim üst satırın yazısına değmez (pay ≥ 0).
            let ao = AltyaziGorunumu.olcu(kutu: Tema.okumaOlcusu(AltyaziGorunumu.yazi).kutu)
            let ar = ao.resim(ResimDestegi.hikaye.boyut)
            FileHandle.standardError.write(Data(("ekran: hikâye altyazı satır \(ao.satirYuksekligi) kutu \(ao.kutu) "
                + "resim \(ar) üst satıra pay \(ao.ustSatiraPay(resim: ar))\n").utf8))
        }
        if bolum == .koy {
            // Köy her zaman gecedir; `--yuruyus` ve `--koy-fare` görünümün kendisinde okunur.
            durum.bolum = .koy
            let b = Baslatma.simdiki
            FileHandle.standardError.write(Data(("ekran: köy ev \(durum.koy.count) sönük \(durum.anlik.sonukler.count) "
                + "şehir \(durum.koySehir) yürüyüş \(b.koyYuruyus ?? 0) fare \(b.koyFare ?? "yok")\n").utf8))
        }
        if bolum == .yuruyus { yuruyusu(durum: durum) }
        if bolum == .ayarlarGeriYukleOnay {
            // Onay katmanı, örnek verinin yedeğinin özetiyle (bellekte; dosya okunmaz, hiçbir şey hazırlanmaz).
            await durum.ekranGeriYuklemeOnayiGoster()
            FileHandle.standardError.write(Data(("ekran: geri yükleme onayı "
                + "\(durum.geriYuklemeOnayi.map { yedekOzetiMetni($0, takvim: .current) } ?? "YOK")\n").utf8))
        }
        if bolum == .kitaplikYedekYuklendi {
            // Açılış notu bellekte: takas yapılmaz, ayar yazılmaz.
            let guvenlik = GeriYukleme.guvenlikKlasoru(kok: durum.veriKoku)
                .appendingPathComponent("Plaatje-once-2026-12-11-093000.plaatje")
            durum.geriYuklemeSonucu = .yuklendi(guvenlikYedegi: guvenlik, ayarlar: YedekAyarlari())
            FileHandle.standardError.write(Data(("ekran: açılış notu "
                + "\(acilisNotu(durum.geriYuklemeSonucu, kurtarilan: nil)?.metin ?? "YOK")\n").utf8))
        }
        if bolum.ilkMi {
            // İlk açılış bellekte: tarama durumuna ve diske dokunulmaz.
            durum.ekranIlkKur(sonuc: bolum == .ilkSonuc)
            FileHandle.standardError.write(Data(("ekran: ilk kelime \(durum.taramaKelimeleri.count) "
                + "işaretli \(durum.taramaIsaretliler.count) tahmin \(durum.taramaSonucu?.tahmin ?? 0) "
                + "resim \(taramaResimleri(durum.kelimeler).count)\n").utf8))
        }
        let ana = anaPencere()
        if let ana {
            ana.setContentSize(bolum.pencereBoyutu)
            ana.center()
            ana.makeKeyAndOrderFront(nil)
        }
        if Baslatma.simdiki.tamEkran, let ana {
            // Tam ekran geçiş animasyonu bitsin (willEnter → didEnter); araç çubuğu gizlenmiş olmalı.
            ana.toggleFullScreen(nil)
            try? await Task.sleep(for: .milliseconds(2500))
            FileHandle.standardError.write(Data(("ekran: tam ekran \(ana.styleMask.contains(.fullScreen)) "
                + "araç çubuğu görünür \(ana.toolbar?.isVisible ?? false)\n").utf8))
        }
        if bolum.ayarlarMi { ayarlariAc() }
        let uzun = bolum.uzunPencere ? uzunPencere(durum: durum, boyut: bolum.pencereBoyutu) : nil
        // Etkin pencere: düğmeler (ör. "Okumaya dön") etkin pencere renkleriyle çizilsin.
        if let uzun {
            uzun.makeKeyAndOrderFront(nil)
            uzun.makeMain()
            NSApplication.shared.activate()
        }
        let ekran = NSScreen.main?.frame ?? .zero
        FileHandle.standardError.write(Data(("ekran: ekran \(Int(ekran.width))×\(Int(ekran.height)) pencere "
            + "\(Int((uzun ?? ana)?.frame.width ?? 0))×\(Int((uzun ?? ana)?.frame.height ?? 0))\n").utf8))
        // Görünümler yerleşsin ve resim isteklerini versin; sonra rasterleştirici boşalana kadar
        // (en çok 10 sn) beklenir, son olarak belirme animasyonu ve cam otursun.
        let saat = ContinuousClock()
        let t0 = saat.now
        try? await Task.sleep(for: .milliseconds(1200))
        let bosaldi = await SVGRasterlestirici.ortak.bostaBekle(enFazla: .seconds(10))
        let hazir = saat.now - t0
        try? await Task.sleep(for: .milliseconds(700))
        let r = SVGRasterlestirici.ortak
        FileHandle.standardError.write(Data(("ekran: resimler \(bosaldi ? "hazır" : "ZAMAN AŞIMI") "
            + "\(CizimOlcumu.ms(hazir)) ms (yöntem \(r.yontem.rawValue)) · \(r.olcum.ozet)\n").utf8))

        // Çekimden hemen önceki hikâye durumu: çekim adının söylediği durumu göstermeli (Görev 10'un denetimi).
        if bolum.hikayeMi {
            durum.hikayeEkranGunlugu()
            FileHandle.standardError.write(Data(("ekran: hikâye rehber \(durum.sesRehberiYeri.map { "\($0)" } ?? "yok") "
                + "dinlenebilir \(durum.dinlenebilir)\n").utf8))
        }

        let hedef: NSWindow? = bolum.ayarlarMi
            ? NSApplication.shared.windows.first { $0.isVisible && $0 !== ana && $0.canBecomeKey }
            : uzun ?? ana
        if bolum.ayarlarMi {
            // Sekme yüksekliği ölçülür (en çok 580 pt + pencere süsü): pencere CI ekranına sığmalı.
            FileHandle.standardError.write(Data(("ekran: ayarlar penceresi "
                + "\(Int(hedef?.frame.width ?? 0))×\(Int(hedef?.frame.height ?? 0)) içerik "
                + "\(Int(hedef?.contentLayoutRect.height ?? 0))\n").utf8))
        }
        var tamam = false
        if let hedef {
            try? FileManager.default.createDirectory(at: cikti.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            tamam = await sistemle(hedef, cikti)
            if !tamam { tamam = onbellekle(hedef, cikti) }
        }
        let ileti = tamam ? "ekran: \(bolum.rawValue) -> \(cikti.path)\n" : "ekran: \(bolum.rawValue) alınamadı\n"
        FileHandle.standardError.write(Data(ileti.utf8))
        exit(tamam ? 0 : 3)
    }

    /// `kitaplik-baglanti*`: Kitaplık'ın bağlantı alanı bir NOS haberiyle dolu; indiriliyor ya da sayfadan metin
    /// çıkmamış gibi. Yalnız bellekte (ağa çıkılmaz).
    private static func baglantiyi(_ zorlama: Baslatma.BaglantiZorlamasi, durum: UygulamaDurumu) {
        let adres = "https://nos.nl/artikel/2563412"
        guard let url = URL(string: adres) else { return }
        switch zorlama {
        case .indiriliyor: durum.ekranBaglantiGoster(alan: adres, durum: .indiriliyor(url))
        case .hata: durum.ekranBaglantiGoster(alan: adres, durum: .hata(iceAlmaNotu(.metinYok)))
        }
        FileHandle.standardError.write(Data(("ekran: bağlantı alanı \(durum.baglantiAlani) "
            + "durum \(durum.baglantiDurumu) örnek \(durum.ornekModu)\n").utf8))
    }

    /// `oku-dinle`: ilk sayfanın ikinci paragrafındaki "regenjas"tan sesli okuma başlar (sessiz motor ilk
    /// sözcüğü bildirir): vurgu "regenjas"ta, düğme "Duraklat". Yalnız bellekte.
    private static func dinlemeyi(durum: UygulamaDurumu) {
        guard let metin = durum.okunanMetin else {
            FileHandle.standardError.write(Data("ekran: dinle için metin yok\n".utf8))
            return
        }
        let sayfa = metin.sayfalar.indices.contains(metin.sonSayfa) ? metin.sonSayfa : 0
        let belirtecler = metin.sayfalar.indices.contains(sayfa) ? belirtecle(metin.sayfalar[sayfa]) : []
        if let i = belirtecler.firstIndex(where: { $0.kelimeMi && $0.metin.lowercased() == "regenjas" }) {
            durum.seslendirici.sayfayiOku(belirtecler, baslangic: i)
        }
        let d = durum.seslendirici.dinleme
        FileHandle.standardError.write(Data(("ekran: dinle \(dinleDugmesi(d.durum).ad) okunan "
            + "\(d.okunan.map { belirtecler.indices.contains($0) ? belirtecler[$0].metin : "?" } ?? "yok")\n").utf8))
    }

    /// `oku-ceviri*`: ilk sayfanın "regenjas" sözcüğüne sağ tıkla "Cümleyi çevir" denmiş gibi baloncuk bellekte
    /// açılır. Hazır çeviri örnek önbellekten okunur (ağa gidilmez); yükleniyor ve bağlantısız durumları zorlanır.
    private static func ceviriyi(_ bolum: Baslatma.EkranBolumu, durum: UygulamaDurumu) async {
        guard let metin = durum.okunanMetin else {
            FileHandle.standardError.write(Data("ekran: çeviri için metin yok\n".utf8))
            return
        }
        let sayfa = metin.sayfalar.indices.contains(metin.sonSayfa) ? metin.sonSayfa : 0
        let belirtecler = metin.sayfalar.indices.contains(sayfa) ? belirtecle(metin.sayfalar[sayfa]) : []
        guard let i = belirtecler.firstIndex(where: { $0.kelimeMi && $0.metin.lowercased() == "regenjas" }) else {
            FileHandle.standardError.write(Data("ekran: çeviri için regenjas yok\n".utf8))
            return
        }
        let ceviriDurumu: AcikCeviri.Durum
        var kaynak = "zorlama"
        switch bolum {
        case .okuCeviriYukleniyor:
            ceviriDurumu = .yukleniyor
        case .okuCeviriBaglantisiz:
            ceviriDurumu = .not(SakinNotlar.ceviri(.baglantiYok, ayarlarTamam: durum.ayarlarTamam))
        default:
            let cumleMetni = paragrafCumlesi(iceren: i, belirtecler: belirtecler)?.metin ?? ""
            let onbellekte = await durum.ceviriler.onbellekte(cumleMetni)
            kaynak = onbellekte == nil ? "ÖNBELLEKTE YOK" : "önbellek"
            ceviriDurumu = .hazir(onbellekte ?? OrnekVeri.ceviriOrnegi)
        }
        durum.ekranCeviriGoster(parca: i, belirtecler: belirtecler, durum: ceviriDurumu)
        let a = durum.acikCeviri
        FileHandle.standardError.write(Data(("ekran: çeviri \(a.map { "\($0.durum)" } ?? "yok") kaynak \(kaynak) "
            + "cümle \(a?.cumle ?? "yok") aralık \(a.map { "\($0.aralik)" } ?? "yok")\n").utf8))
    }

    /// Kelime kartını okuyucunun üstünde açar; zorlanan durum yalnız bellekte kurulur (diske yazılmaz,
    /// servise gidilmez).
    private static func karti(_ lemma: String, durum: UygulamaDurumu) {
        let a = KelimeAnahtari(lemma: lemma, anlamNo: 1)
        guard var kayit = durum.kelimeler[a] else {
            FileHandle.standardError.write(Data("ekran: kart \(lemma) örnek veride yok\n".utf8))
            return
        }
        let zorlama = Baslatma.simdiki.kartZorlamasi
        let isi = kayit.kart.map { CizimIsi.kelime(a, anlam: $0.anlam) }
        switch zorlama {
        case .gecikmeli:
            // İskeletle açılır; içerik az sonra gelir (gerçek akıştaki gibi), kart üstten sabit kalmalı.
            let tam = kayit
            kayit.kart = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(900))
                durum.kelimeler[a] = tam
                FileHandle.standardError.write(Data("ekran: kart \(lemma) içerik geldi\n".utf8))
            }
        case .iskelet, .hata, .ayarYok:
            // Yeni kelime: içerik ve resim henüz yok (hatada içerik alınamadı).
            kayit.kart = nil
            kayit.cizimler = []
        case .turBekliyor:
            // Çözümsüz sayfadan açılmış kayıt: tür yer tutucusu, çizim yok (K14).
            kayit.tur = .diger
            kayit.turBelli = nil
            kayit.cizimler = []
        case .ciziliyor:
            kayit.cizimler = []
            if let isi { durum.cizimDurumlari[isi] = .ciziliyor }
        case .cizilemedi:
            kayit.cizimler = []
            if let isi { durum.cizimDurumlari[isi] = .cizilemedi }
        case .yarin:
            kayit.cizimler = []
            if let isi { durum.cizimDurumlari[isi] = .yarin }
        case nil:
            break
        }
        durum.kelimeler[a] = kayit
        durum.kartGoster(a, tur: kayit.tur)
        if zorlama == .hata { durum.kartHatasi = .baglanti }
        if zorlama == .ayarYok {
            // M1: bağlantı hiç kurulmamış (örnek modunda zaten öyle; burada açıkça).
            durum.ayarlarTamam = false
            durum.kartHatasi = .ayarYok
        }
        let parca = kayit.kart?.parcalar.count ?? 0
        FileHandle.standardError.write(Data(("ekran: kart \(lemma) zorlama \(zorlama.map { "\($0)" } ?? "yok") "
            + "parça \(parca) resim \(kayit.guncelCizim?.dosya ?? "yok")\n").utf8))
    }

    /// Akşam yürüyüşü: örneğin bu akşamki lambaları, kartların yönü sabit (`--yuruyus-yon`, varsayılan
    /// resimden; görüntü günden bağımsız olsun). Durum makinesi yalnız bellekte ilerler: ekran modunda
    /// `yuruyusCevapla` deftere yazmaz. Her cevaptan önce kart gösterilir (gösterilmemiş kart cevap almaz).
    private static func yuruyusu(durum: UygulamaDurumu) {
        let b = Baslatma.simdiki
        let yon = b.yuruyusYonu ?? .resimden
        durum.yuruyusuBaslat()
        let kartlar = yuruyusKartlari(durum.anlik.sonukler, kelimeler: durum.kelimeler, gun: durum.anlik.bugun)
            .map { YuruyusKarti(id: $0.id, lemma: $0.lemma, artikel: $0.artikel, anlam: $0.anlam, resim: $0.resim,
                                yer: $0.yer, yon: yon) }
        durum.yuruyus = AksamYuruyusu(kartlar: kartlar)
        if b.yuruyusBitti {
            while durum.yuruyus?.bitti == false {
                durum.yuruyusGoster()
                durum.yuruyusCevapla(hatirladi: true)
            }
        } else if b.yuruyusCevap {
            // İki lamba yanık (şerit iki hâli de göstersin), üçüncü kartın cevabı açık.
            for _ in 0..<2 where durum.yuruyus?.bitti == false {
                durum.yuruyusGoster()
                durum.yuruyusCevapla(hatirladi: true)
            }
            durum.yuruyusGoster()
        }
        let y = durum.yuruyus
        FileHandle.standardError.write(Data(("ekran: yürüyüş kart \(kartlar.count) yön \(yon.rawValue) "
            + "şimdiki \(y?.simdiki?.lemma ?? "yok") gösterildi \(y?.gosterildi ?? false) "
            + "yanan \(y?.lambalar.filter { $0 }.count ?? 0) bitti \(y?.bitti ?? false)\n").utf8))
    }

    /// `kart-uzun`: CI ekranı 1280×800 pencereyi almıyor (677 pt). Okuyucu ve kart, ekranla
    /// sınırlanmayan çerçevesiz 1280×900 pencerede: tuvaldeki tam ölçüler (280 / 58 / 64) görünür.
    private static func uzunPencere(durum: UygulamaDurumu, boyut: NSSize) -> NSWindow? {
        guard case .oku(let id) = durum.bolum else { return nil }
        let p = CerceveSizPencere(contentRect: NSRect(origin: .zero, size: boyut), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
        let kok = OkuGorunumu(metinID: id)
            .environment(durum)
            .frame(width: boyut.width, height: boyut.height)
            .background { ArkaPlan(duzen: .oku).ignoresSafeArea() }
        let barindiran = NSHostingView(rootView: kok)
        barindiran.sizingOptions = []
        p.contentView = barindiran
        p.isReleasedWhenClosed = false
        let ekran = NSScreen.main?.visibleFrame ?? .zero
        p.setFrame(NSRect(x: ekran.minX, y: ekran.maxY - boyut.height, width: boyut.width, height: boyut.height),
                   display: true)
        return p
    }

    private final class CerceveSizPencere: NSWindow {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { true }
        // Ekrandan taşabilir: çerçeve ekrana sığdırılmaz.
        override func constrainFrameRect(_ r: NSRect, to screen: NSScreen?) -> NSRect { r }
    }

    private static func anaPencere() -> NSWindow? {
        NSApplication.shared.windows.first { $0.isVisible && $0.canBecomeMain }
            ?? NSApplication.shared.windows.first
    }

    /// Pencere sunucusundan, gölgesiz (`-o`), sessiz (`-x`).
    private static func sistemle(_ pencere: NSWindow, _ cikti: URL) async -> Bool {
        try? FileManager.default.removeItem(at: cikti)
        let surec = Process()
        surec.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        surec.arguments = ["-l", String(pencere.windowNumber), "-o", "-x", cikti.path]
        let bitti: Int32? = await withCheckedContinuation { devam in
            surec.terminationHandler = { s in devam.resume(returning: s.terminationStatus) }
            do { try surec.run() } catch {
                surec.terminationHandler = nil
                devam.resume(returning: nil)
            }
        }
        guard bitti == 0,
              let nitelik = try? FileManager.default.attributesOfItem(atPath: cikti.path),
              let boyut = nitelik[.size] as? NSNumber, boyut.intValue > 10_000 else { return false }
        return true
    }

    private static func onbellekle(_ pencere: NSWindow, _ cikti: URL) -> Bool {
        guard let gorunum = pencere.contentView,
              let temsil = gorunum.bitmapImageRepForCachingDisplay(in: gorunum.bounds) else { return false }
        gorunum.cacheDisplay(in: gorunum.bounds, to: temsil)
        guard let veri = temsil.representation(using: .png, properties: [:]) else { return false }
        return (try? veri.write(to: cikti)) != nil
    }
}
#endif
