import Foundation

/// `--ornek` için örnek kitaplık: tuvaldeki altı metin ("Een natte maandag" başta), resimsiz bir
/// metin, üç bölümlü bir e-kitap ("Ayşes week"), sayfa çözümleri, kartlı kelime kayıtları ve
/// `docs/tasarim/ornek-svg/` çizimleri.
/// Ağ kullanılmaz: çözümler aşağıdaki sözlükten kurulur, çizimler verilen klasörden kopyalanır.
public enum OrnekVeri {
    public enum Hata: Error, Equatable, Sendable {
        /// Sözlükte olmayan sözcük (küçük harfle).
        case cozumsuz(String)
        /// Ayrılabilen fiil ya da parçacığı sayfada bulunamadı.
        case ayrikYok(String)
        /// Çizim klasöründe olmayan SVG (uzantısız ad).
        case svgYok(String)
        /// Kurulumun beklediği örnek metin depoda yok (başlığıyla).
        case metinYok(String)
    }

    /// Sözlük girdisi: bir yüzey biçiminin lemması, türü ve (isimse) artikeli.
    public struct Giris: Equatable, Sendable {
        public var lemma: String
        public var tur: SozcukTuru
        public var artikel: Artikel?
        public var bagli: Int?
    }

    /// Ayrılabilen fiil: sayfada `fiil` yüzeyinin `kacinci` geçişi, ondan sonraki ilk `parcacik`
    /// ile bağlanır; ikisi de `lemma`yı alır (ör. "staat … op" → opstaan).
    public struct Ayrik: Equatable, Sendable {
        public var fiil: String
        public var kacinci: Int
        public var parcacik: String
        public var lemma: String

        public init(fiil: String, kacinci: Int = 1, parcacik: String, lemma: String) {
            self.fiil = fiil; self.kacinci = kacinci; self.parcacik = parcacik; self.lemma = lemma
        }
    }

    public struct OrnekMetin: Sendable {
        public let id: UUID
        public let baslik: String
        public let kaynak: MetinKaynagi
        /// Eklenme: kurulum anından bu kadar saniye önce.
        public let once: TimeInterval
        public let sayfalar: [String]
        /// Sayfa başına ayrılabilen fiiller.
        public let ayrik: [[Ayrik]]
        /// E-kitabın bölümleri (`Metin.bolumler`); bölümsüz metinlerde nil.
        public var bolumler: [MetinBolumu]? = nil
    }

    public struct OrnekKelime: Sendable {
        public let lemma: String
        public let tur: SozcukTuru
        /// `ornek-svg` klasöründeki çizimin uzantısız adı.
        public let svg: String
        public let kart: KartIcerigi
    }

    // MARK: Çözüm

    /// "yüzey>lemma:tür[:artikel]" ya da yüzey lemmayla aynıysa "lemma:tür[:artikel]"; boşlukla ayrılır.
    public static func sozluk(_ tanim: String) -> [String: Giris] {
        var s: [String: Giris] = [:]
        for g in tanim.split(whereSeparator: \.isWhitespace) {
            let ok = g.split(separator: ">", maxSplits: 1).map(String.init)
            let geri = ok.count == 2 ? ok[1] : ok[0]
            let p = geri.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard p.count >= 2, let tur = SozcukTuru(rawValue: p[1]) else { continue }
            let yuzey = ok.count == 2 ? ok[0] : p[0]
            s[yuzey] = Giris(lemma: p[0], tur: tur, artikel: p.count > 2 ? Artikel(rawValue: p[2]) : nil, bagli: nil)
        }
        return s
    }

    /// Sayfayı belirteçlere böler ve her sözcüğü (önce ayrılabilen fiiller, sonra sözlük) çözer.
    /// `i`, gerçek çözümleyicideki gibi yalnız sözcük belirteçleri arasındaki sıradır.
    public static func cozum(_ sayfa: String, sozluk: [String: Giris], ayrik: [Ayrik] = []) throws -> SayfaCozumu {
        let sozcukler = belirtecle(sayfa).filter(\.kelimeMi).map { $0.metin.lowercased() }
        var ozel: [Int: Giris] = [:]
        for a in ayrik {
            let gecisler = sozcukler.indices.filter { sozcukler[$0] == a.fiil }
            guard gecisler.count >= a.kacinci else { throw Hata.ayrikYok(a.fiil) }
            let f = gecisler[a.kacinci - 1]
            guard let p = sozcukler.indices.first(where: { $0 > f && sozcukler[$0] == a.parcacik }) else {
                throw Hata.ayrikYok(a.fiil)
            }
            ozel[f] = Giris(lemma: a.lemma, tur: .fiil, artikel: nil, bagli: p)
            ozel[p] = Giris(lemma: a.lemma, tur: .fiil, artikel: nil, bagli: nil)
        }
        return SayfaCozumu(sozcukler: try sozcukler.enumerated().map { i, s in
            guard let g = ozel[i] ?? sozluk[s] else { throw Hata.cozumsuz(s) }
            return SozcukCozumu(i: i, lemma: g.lemma, tur: g.tur, artikel: g.artikel, anlamNo: 1, bagli: g.bagli)
        })
    }

    public static func cozum(_ metin: OrnekMetin, sayfa: Int) throws -> SayfaCozumu {
        try cozum(metin.sayfalar[sayfa], sozluk: genelSozluk,
                  ayrik: metin.ayrik.indices.contains(sayfa) ? metin.ayrik[sayfa] : [])
    }

    // MARK: Kurulum

    /// Metinleri, çözümleri, kelime kayıtlarını, çizimleri ve parça simgelerini depoya yazar.
    /// Eksik çizim `Hata.svgYok` fırlatır (bir şey yazılmadan önce denetlenir).
    public static func kur(depo: Depo, svgKlasoru: URL, simdi: Date = Date()) async throws {
        func svg(_ ad: String) throws -> String {
            let url = svgKlasoru.appendingPathComponent("\(ad).svg")
            guard let veri = try? Data(contentsOf: url), let metin = String(data: veri, encoding: .utf8) else {
                throw Hata.svgYok(ad)
            }
            return metin
        }
        let resimler = try Dictionary(kelimeler.map { ($0.lemma, try svg($0.svg)) }, uniquingKeysWith: { a, _ in a })
        let parcalar = try Dictionary(parcaSimgeleri.map { ($0.key, try svg($0.value)) }, uniquingKeysWith: { a, _ in a })

        for m in metinler {
            try await depo.kaydet(Metin(id: m.id, baslik: m.baslik, kaynak: m.kaynak, sayfalar: m.sayfalar,
                                        eklenme: simdi.addingTimeInterval(-m.once), sonSayfa: 0,
                                        bolumler: m.bolumler))
            for s in m.sayfalar.indices {
                try await depo.cozumKaydet(try JSONEncoder().encode(try cozum(m, sayfa: s)), metin: m.id, sayfa: s)
            }
        }
        for (anahtar, metin) in parcalar {
            _ = try await depo.svgYaz(metin, ad: guvenliDosyaAdi(anahtar), klasor: "parcalar")
        }
        for k in kelimeler {
            let yol = try await depo.svgYaz(resimler[k.lemma] ?? "", ad: "\(guvenliDosyaAdi(k.lemma))-1-1")
            try await depo.kaydet(KelimeKaydi(
                id: KelimeAnahtari(lemma: k.lemma, anlamNo: 1), tur: k.tur, kart: k.kart,
                cizimler: [CizimKaydi(dosya: yol, teknik: "ornek", sahne: "ornek", tarih: simdi)],
                eklenme: simdi, turBelli: true))
        }
    }

    // MARK: Öğrenme örneği (Görev 10)

    /// Bu akşam sönük (sırası gelmiş, bu akşamın seçimi): tuvaldeki yürüyüş listesi.
    static let sonukler = ["raam", "tafel", "potlood", "kat", "brood", "bord"]
    static let tanidiklar = ["fiets", "regenjas", "leraar"]
    static let oturanlar = ["krijt", "brug"]
    static let bilinenler = ["huis", "boek"]

    /// `kur`'dan sonra: `ogrenme.json`, `tarama.json` (tahmin 3200, eşik 2000) ve `aksam.json`'u yazar.
    /// Her örnek kelimenin kaydı var; durumlar FSRS'in zamanında `iyi` çizelgesiyle kurulur (K2):
    /// sönükler iki gün önce ilk kez bakılmış ve sırası gelmiş, tanıdıklar 4 gün, oturanlar 27 gün,
    /// bilinenler 71 gün önce başlamış; diğerleri bugün ilk kez bakılmış (yeni).
    public static func ogrenmeKur(depo: Depo, simdi: Date = Date(), takvim: Calendar = .current) async throws {
        let gun: TimeInterval = 86_400
        // `bas` gün önce ilk bakış; `gunler` ilk bakıştan sonraki zamanında `iyi`ler (K2'deki çizelge:
        // 1, 3, 9, 26, 70. gün).
        func kayit(_ lemma: String, bas: Int, gunler: [Int] = []) -> OgrenmeKaydi {
            func tarih(_ g: Int) -> Date { simdi.addingTimeInterval(-Double(bas - g) * gun) }
            var k = OgrenmeKaydi(anahtar: KelimeAnahtari(lemma: lemma, anlamNo: 1))
            var fsrs = Zamanlayici.ilk(.unuttu, simdi: tarih(0), takvim: takvim)
            k.tekrarEkle(Tekrar(tarih: tarih(0), not: .unuttu, kaynak: .ilkBakis))
            for g in gunler {
                fsrs = Zamanlayici.sonraki(fsrs, not: .iyi, simdi: tarih(g), takvim: takvim)
                k.ardisikBasari += 1
                k.tekrarEkle(Tekrar(tarih: tarih(g), not: .iyi, kaynak: .gecti))
            }
            k.fsrs = fsrs
            return k
        }
        var kayitlar: [OgrenmeKaydi] = []
        for k in kelimeler {
            let l = k.lemma
            if sonukler.contains(l) { kayitlar.append(kayit(l, bas: 2)) }
            else if tanidiklar.contains(l) { kayitlar.append(kayit(l, bas: 4, gunler: [1, 3])) }
            else if oturanlar.contains(l) { kayitlar.append(kayit(l, bas: 27, gunler: [1, 3, 9, 26])) }
            else if bilinenler.contains(l) { kayitlar.append(kayit(l, bas: 71, gunler: [1, 3, 9, 26, 70])) }
            else { kayitlar.append(kayit(l, bas: 0)) }
        }
        kayitlar.sort { $0.anahtar.description < $1.anahtar.description }
        let kodlayici = Depo.kodlayici()
        // R2-19 sırası: önce geçmiş, sonra özetler.
        try await depo.dosyaKaydet(try kodlayici.encode(OgrenmeDosyasi(kayitlar: kayitlar)), .ogrenme)
        try await depo.dosyaKaydet(try kodlayici.encode(
            TaramaSonucu(tarih: simdi, tahmin: 3200, esik: 2000, bilinenler: [], atlandi: false)), .tarama)
        try await depo.dosyaKaydet(try kodlayici.encode(AksamOzeti(
            gun: Zamanlayici.gun(simdi, takvim: takvim),
            secilenler: sonukler.map { KelimeAnahtari(lemma: $0, anlamNo: 1) }, yakilanlar: [])), .aksam)
    }

    // MARK: Okuma araçları örneği (Plan 3)

    /// Kolay sürümüyle gelen örnek metin: "Hoofdstuk 3 · Lineaire formules" (Kitaplık'ta "Asıl / Kolay"
    /// seçimi, Oku'da kolay metin).
    public static let kolayMetinKimligi = kimlik(2)

    /// `kolayMetinKimligi` metninin 0. sayfasının elle yazılmış kolay sürümü (K4): başlık paragrafı aynen,
    /// paragraf düzeni aynı, gövde okurun bildiği sık kelimelerle sade. Anlam için şart olan "vergelijking"
    /// ve "weegschaal" kalır.
    static let kolaySayfasi = """
        Hoofdstuk 3 · Lineaire formules

        Een vergelijking is net als een weegschaal. Links en rechts zijn even zwaar.

        Pak een stuk krijt en schrijf de vergelijking op het bord. Doe links en rechts hetzelfde. Dan blijven de twee kanten gelijk.

        Zo vind je stap voor stap het antwoord.
        """

    /// Örnek kitaplığın önbellekteki cümle çevirisi (K6): ilk metnin "regenjas" cümlesi. "Cümleyi çevir"
    /// örnek kitaplıkta ağsız bununla çalışır; ekran görüntüsünün hazır baloncuğu da bunu gösterir.
    public static let ceviriOrnegiCumle = "Het regent hard, maar haar gele regenjas houdt haar droog."
    public static let ceviriOrnegi = "Yağmur şiddetli yağıyor ama sarı yağmurluğu onu kuru tutuyor."

    /// `kur` ve `ogrenmeKur`'dan sonra: örnek ders kitabı sayfasının kolay sürümünü (çözümüyle) önbelleğe
    /// yazar ve metni kolay sürümde açılacak biçimde kaydeder; örnek cümle çevirisini `ceviriler.json`'a
    /// yazar. Ağ kullanılmaz.
    public static func okumaAraclariKur(depo: Depo, simdi: Date = Date()) async throws {
        guard var metin = await depo.metinler().first(where: { $0.id == kolayMetinKimligi }),
              let asil = metin.sayfalar.first else {
            throw Hata.metinYok("Hoofdstuk 3 · Lineaire formules")
        }
        let kolay = KolaySayfa(asilOzet: ozetMetni(kararliOzet(asil)), istemSurumu: KolayIstemi.surum,
                               metin: kolaySayfasi, cozum: try cozum(kolaySayfasi, sozluk: genelSozluk),
                               ayni: false, tarih: simdi)
        try await depo.kolayKaydet(try Depo.kodlayici().encode(kolay), metin: metin.id, sayfa: 0)
        metin.kolayGorunum = true
        try await depo.kaydet(metin)
        try await CeviriDefteri(depo: depo, gonderici: { nil }, saat: { simdi })
            .ekle(cumle: ceviriOrnegiCumle, ceviri: ceviriOrnegi)
    }

    // MARK: Örnek hikâye (Plan 4)

    /// Tuvaldeki hikâye ("Ayşe en de vergelijking"): kareleri `panel1…4.svg`, kelimeleri örnek kelimelerden.
    /// `gun`, `olusturma` ve `altyaziCozumu` `hikayeKur`'da verilir; burada yer tutucudur.
    public static let ornekHikaye = Hikaye(
        id: kimlik(90), gun: "", olusturma: Date(timeIntervalSince1970: 0),
        baslik: "Ayşe en de vergelijking", baslikTr: "Ayşe ve denklem",
        kareler: [
            HikayeKaresi(nl: "Het regent. Ayşe fietst in haar gele regenjas naar school.",
                         tr: "Yağmur yağıyor. Ayşe sarı yağmurluğuyla bisikletle okula gidiyor.",
                         sahne: "Yağmurda sarı yağmurluklu Ayşe bisikletle okula gidiyor."),
            HikayeKaresi(nl: "Op het bord staat een vergelijking. „Wie durft?” vraagt de leraar.",
                         tr: "Tahtada bir denklem var. “Kim cesaret eder?” diye soruyor öğretmen.",
                         sahne: "Sınıfta tahtada terazi biçiminde bir denklem; öğretmen gösteriyor, Ayşe parmak kaldırıyor."),
            HikayeKaresi(nl: "Ayşe pakt het krijt. De kat denkt: is zij een genie?",
                         tr: "Ayşe tebeşiri alıyor. Kedi düşünüyor: Bu kız bir dahi mi?",
                         sahne: "Ayşe tahtada tebeşirle çözüyor, kedi şaşkın bakıyor."),
            HikayeKaresi(nl: "Opgelost! Na school belt Ayşe haar moeder op.",
                         tr: "Çözüldü! Okuldan sonra Ayşe annesini arıyor.",
                         sahne: "Ayşe okul bahçesinde telefonla annesini arıyor ve sevinçle zıplıyor."),
        ],
        kelimeler: ["fietsen", "regenjas", "bord", "vergelijking", "durven", "leraar", "krijt", "kat", "oplossen",
                    "opbellen"].map { KelimeAnahtari(lemma: $0, anlamNo: 1) },
        pencere: HikayeKurali.yakinGun)

    /// `kur`'dan sonra: örnek hikâyenin dört karesini (`panel1…4.svg`) `hikayeKaresiYolu`'na, hikâyeyi
    /// (altyazı çözümü sözlükten, bugünün günüyle) `hikaye.json`'a yazar. Okunmamıştır: kenar çubuğunda
    /// nokta görünür. Eksik kare `Hata.svgYok` fırlatır (bir şey yazılmadan önce denetlenir). Ağ kullanılmaz.
    public static func hikayeKur(depo: Depo, svgKlasoru: URL, simdi: Date = Date(),
                                 takvim: Calendar = .current) async throws {
        let kareler = try (1...HikayeKurali.kareSayisi).map { no -> String in
            let ad = "panel\(no)"
            guard let veri = try? Data(contentsOf: svgKlasoru.appendingPathComponent("\(ad).svg")),
                  let metin = String(data: veri, encoding: .utf8) else { throw Hata.svgYok(ad) }
            return metin
        }
        var h = ornekHikaye
        h.altyaziCozumu = try cozum(altyaziMetni(h), sozluk: genelSozluk,
                                    ayrik: [Ayrik(fiil: "belt", parcacik: "op", lemma: "opbellen")])
        h.gun = Zamanlayici.gun(simdi, takvim: takvim)
        h.olusturma = simdi
        for (i, svg) in kareler.enumerated() {
            _ = try await depo.svgYaz(svg, ad: "kare-\(i + 1)", klasor: hikayeKlasoru(h.id))
        }
        try await depo.dosyaKaydet(try Depo.kodlayici().encode(HikayeDosyasi(gecerli: h)), .hikaye)
    }

    // MARK: Kalabalık köy (Görev 11)

    /// Kalabalık kelimelerin sıklık listesindeki başlangıç sırası.
    static let kalabalikBaslangici = 3001
    /// Sırayla yerleştirilen türler: de yakası, het yakası, kanal, pazar.
    private static let kalabalikTurleri: [(SozcukTuru, Artikel?)] = [(.isim, .de), (.isim, .het), (.fiil, nil), (.sifat, nil)]

    /// `--ornek-kalabalik <n>` (yalnız ekran görüntüsü): `kur`'dan sonra listenin 3001. sırasından
    /// başlayan `sayi` kelimeyi sırayla de isim / het isim / fiil / sıfat olarak ekler (kart anlamı
    /// "örnek", türü belli). Çizimler depodaki örnek çizimlerden sırayla paylaşılır; `eklenme` dakika
    /// arayla geriye gider (örnek köy önde kalır). Depoda zaten olan lemma atlanır.
    public static func kalabalikKur(depo: Depo, siklik: SiklikListesi, sayi: Int, simdi: Date = Date()) async throws {
        let olan = await depo.kelimeler()
        let cizimler = Array(Set(olan.values.compactMap { $0.guncelCizim?.dosya })).sorted()
        guard !cizimler.isEmpty else { throw Hata.svgYok("örnek çizimler") }
        var n = 0
        var sira = kalabalikBaslangici
        while n < sayi, let lemma = siklik.kelime(sira: sira) {
            sira += 1
            let anahtar = KelimeAnahtari(lemma: lemma, anlamNo: 1)
            guard olan[anahtar] == nil else { continue }
            let (tur, artikel) = kalabalikTurleri[n % kalabalikTurleri.count]
            let tarih = simdi.addingTimeInterval(-Double(n + 1) * 60)
            try await depo.kaydet(KelimeKaydi(
                id: anahtar, tur: tur, kart: KartIcerigi(anlam: "örnek", aha: "", artikel: artikel),
                cizimler: [CizimKaydi(dosya: cizimler[n % cizimler.count], teknik: "ornek", sahne: "ornek",
                                      tarih: tarih)],
                eklenme: tarih, turBelli: true))
            n += 1
        }
    }

    // MARK: Metinler

    private static func kimlik(_ n: Int) -> UUID {
        UUID(uuidString: String(format: "7D3F1C2A-%04d-4000-8000-%012d", n, n))!
    }

    private static let gun: TimeInterval = 86_400

    /// Örnek e-kitap (Plan 4): "Ayşes week", üç bölüm (`oku-kitap*` çekimleri).
    public static let kitapKimligi = kimlik(8)

    /// En yeni önce (Kitaplık sırası). İlk altısı tuvaldeki kitaplık; yedincisi çözümlü ama resimsiz; sonuncusu
    /// örnek e-kitap (en eski: `oku` çekimlerinin açtığı ilk metin değişmez).
    public static let metinler: [OrnekMetin] = [
        natteMaandag,
        OrnekMetin(
            id: kimlik(2), baslik: "Hoofdstuk 3 · Lineaire formules", kaynak: .dosya, once: gun,
            sayfalar: [
                "Hoofdstuk 3 · Lineaire formules\n\nEen vergelijking is net een weegschaal. Wat links staat, weegt even veel als wat rechts staat.\n\nPak een potlood en schrijf de vergelijking op het bord. Doe aan beide kanten hetzelfde, dan blijft de weegschaal in balans.\n\nZo ontdek je stap voor stap de oplossing.",
            ],
            ayrik: []),
        OrnekMetin(
            id: kimlik(3), baslik: "Brief van school: ouderavond", kaynak: .yapistirma, once: 2 * gun,
            sayfalar: [
                "Brief van school: ouderavond\n\nBeste ouders,\n\nVolgende week donderdag is er een ouderavond. De leraar vertelt dan hoe het gaat met uw kind in de klas. U kunt ook het nieuwe boek voor rekenen bekijken.\n\nWe beginnen om zeven uur in het lokaal met het grote raam, naast de ingang.\n\nMet vriendelijke groet,\nhet team van De Regenboog",
            ],
            ayrik: []),
        OrnekMetin(
            id: kimlik(4), baslik: "Nieuwe brug: veiliger naar school", kaynak: .baglanti, once: 4 * gun,
            sayfalar: [
                "Nieuwe brug: veiliger naar school\n\nSinds de nieuwe brug over het kanaal open is, gaan steeds meer kinderen met de fiets naar school. De route is nu veel veiliger.\n\n„Vroeger bracht ik mijn zoon met de auto,” vertelt een moeder. „Nu pakt hij elke ochtend zelf zijn fiets. Van ons huis naar school is het maar tien minuten.”",
            ],
            ayrik: []),
        OrnekMetin(
            id: kimlik(5), baslik: "Gesprek bij de huisarts", kaynak: .dosya, once: 6 * gun,
            sayfalar: [
                "Gesprek bij de huisarts\n\n„Goedemorgen. Wat kan ik voor u doen?”\n\n„Ik ben al drie dagen ziek. Ik heb koorts en mijn hoofd doet pijn.”\n\n„Gaat u maar even op de tafel liggen, dan luister ik naar uw longen.”\n\n„Moet ik naar het ziekenhuis?”\n\n„Nee, dat is niet nodig. Drink veel water en blijf een paar dagen thuis. Wordt het niet beter, bel me dan op.”",
            ],
            ayrik: [[Ayrik(fiil: "bel", parcacik: "op", lemma: "opbellen")]]),
        OrnekMetin(
            id: kimlik(6), baslik: "Recept: Hollandse pannenkoeken", kaynak: .baglanti, once: 12 * gun,
            sayfalar: [
                "Recept: Hollandse pannenkoeken\n\nPannenkoeken zijn een feestelijk ontbijt, maar ook lekker als avondeten. Leg eerst alles op de tafel.\n\nMeng de bloem met de melk en twee eieren tot een glad beslag. Laat het beslag tien minuten rusten.\n\nBak de pannenkoeken in een hete pan met een beetje boter. Eet ze met stroop, suiker of een snee brood erbij.",
            ],
            ayrik: []),
        weerbericht,
        ornekKitap,
    ]

    private static let natteMaandag = OrnekMetin(
        id: kimlik(1), baslik: "Een natte maandag", kaynak: .yapistirma, once: 600,
        sayfalar: [
            "Een natte maandag\n\nOp maandagochtend fietst Ayşe naar school. Het regent hard, maar haar gele regenjas houdt haar droog.\n\nIn de klas staat een vergelijking op het bord. De leraar houdt een stuk krijt omhoog. „Wie durft?” vraagt hij.\n\nAyşe staat op, pakt het krijt en lost de vergelijking in drie stappen op. De kat van de school kijkt verbaasd toe.\n\nNa de les belt ze haar moeder op. „Ik heb hem opgelost!” roept ze.",
            "Thuis zet haar moeder brood en thee op de tafel. Ayşe pakt een potlood en een boek, want morgen is er weer een toets.\n\nMaar ’s avonds voelt ze zich een beetje ziek. Ze kijkt door het raam naar de regen en denkt aan de kat van school.",
        ],
        ayrik: [[
            Ayrik(fiil: "staat", kacinci: 2, parcacik: "op", lemma: "opstaan"),
            Ayrik(fiil: "lost", parcacik: "op", lemma: "oplossen"),
            Ayrik(fiil: "kijkt", parcacik: "toe", lemma: "toekijken"),
            Ayrik(fiil: "belt", parcacik: "op", lemma: "opbellen"),
        ], []])

    private static let weerbericht = OrnekMetin(
        id: kimlik(7), baslik: "Weerbericht voor het weekend", kaynak: .yapistirma, once: 400 * gun,
        sayfalar: [
            "Weerbericht voor het weekend\n\nZaterdag blijft het grijs en koud, met af en toe een bui. Zondag schijnt de zon en wordt het iets warmer. Neem voor de zekerheid toch een paraplu mee.",
        ],
        ayrik: [[Ayrik(fiil: "neem", parcacik: "mee", lemma: "meenemen")]])

    /// Örnek e-kitap: sayfaları ve ayrık fiilleri "Een natte maandag"ın iki sayfasından ve "Weerbericht voor
    /// het weekend"in sayfasından; her sayfa bir bölümün başı.
    private static let ornekKitap = OrnekMetin(
        id: kitapKimligi, baslik: "Ayşes week", kaynak: .epub, once: 500 * gun,
        sayfalar: natteMaandag.sayfalar + weerbericht.sayfalar, ayrik: natteMaandag.ayrik + weerbericht.ayrik,
        bolumler: [MetinBolumu(baslik: "Maandag", ilkSayfa: 0), MetinBolumu(baslik: "Thuis", ilkSayfa: 1),
                   MetinBolumu(baslik: "Het weekend", ilkSayfa: 2)])

    /// Örnek metinlerin bütün sözcükleri (küçük harfle yüzey biçimi). Ayrılabilen fiillerin
    /// ayrık geçişleri `OrnekMetin.ayrik`tadır.
    public static let genelSozluk: [String: Giris] = sozluk("""
        een:islev natte>nat:sifat maandag:isim:de op:islev maandagochtend:isim:de fietst>fietsen:fiil
        ayşe:ozelAd naar:islev school:isim:de het:islev regent>regenen:fiil hard:sifat maar:islev
        haar:islev gele>geel:sifat regenjas:isim:de houdt>houden:fiil droog:sifat in:islev de:islev
        klas:isim:de staat>staan:fiil vergelijking:isim:de bord:isim:het leraar:isim:de stuk:isim:het
        krijt:isim:het omhoog:zarf wie:islev durft>durven:fiil vraagt>vragen:fiil hij:islev pakt>pakken:fiil
        en:islev drie:sayi stappen>stap:isim:de kat:isim:de van:islev verbaasd:sifat na:islev les:isim:de
        ze:islev moeder:isim:de ik:islev heb>hebben:fiil hem:islev opgelost>oplossen:fiil roept>roepen:fiil
        thuis:zarf zet>zetten:fiil brood:isim:het thee:isim:de tafel:isim:de potlood:isim:het boek:isim:het
        want:islev morgen:zarf is>zijn:islev er:islev weer:zarf toets:isim:de s>des:islev avonds>avond:isim:de
        voelt>voelen:fiil zich:islev beetje:zarf ziek:sifat kijkt>kijken:fiil door:islev raam:isim:het
        regen:isim:de denkt>denken:fiil aan:islev

        hoofdstuk:isim:het lineaire>lineair:sifat formules>formule:isim:de net:zarf weegschaal:isim:de
        wat:islev links:zarf weegt>wegen:fiil even:zarf veel:zarf als:islev rechts:zarf pak>pakken:fiil
        schrijf>schrijven:fiil doe>doen:fiil beide:islev kanten>kant:isim:de hetzelfde:islev dan:zarf
        blijft>blijven:fiil balans:isim:de zo:zarf ontdek>ontdekken:fiil je:islev stap:isim:de voor:islev
        oplossing:isim:de

        brief:isim:de ouderavond:isim:de beste>best:sifat ouders>ouder:isim:de volgende>volgend:sifat
        week:isim:de donderdag:isim:de vertelt>vertellen:fiil hoe:islev gaat>gaan:fiil met:islev uw:islev
        kind:isim:het u:islev kunt>kunnen:fiil ook:zarf nieuwe>nieuw:sifat rekenen:isim:het bekijken:fiil
        we:islev beginnen:fiil om:islev zeven:sayi uur:isim:het lokaal:isim:het grote>groot:sifat
        naast:islev ingang:isim:de vriendelijke>vriendelijk:sifat groet:isim:de team:isim:het
        regenboog:ozelAd

        brug:isim:de veiliger>veilig:sifat sinds:islev over:islev kanaal:isim:het open:sifat gaan:fiil
        steeds:zarf meer:zarf kinderen>kind:isim:het fiets:isim:de route:isim:de nu:zarf vroeger:zarf
        bracht>brengen:fiil mijn:islev zoon:isim:de auto:isim:de elke>elk:islev ochtend:isim:de zelf:islev
        zijn:islev ons:islev huis:isim:het tien:sayi minuten>minuut:isim:de

        gesprek:isim:het bij:islev huisarts:isim:de goedemorgen:diger kan>kunnen:fiil doen:fiil
        ben>zijn:islev al:zarf dagen>dag:isim:de koorts:isim:de hoofd:isim:het doet>doen:fiil pijn:isim:de
        liggen:fiil luister>luisteren:fiil longen>long:isim:de moet>moeten:fiil ziekenhuis:isim:het
        nee:islev dat:islev niet:islev nodig:sifat drink>drinken:fiil water:isim:het blijf>blijven:fiil
        paar:islev wordt>worden:fiil beter>goed:sifat me:islev

        recept:isim:het hollandse>hollands:sifat pannenkoeken>pannenkoek:isim:de feestelijk:sifat
        ontbijt:isim:het lekker:sifat avondeten:isim:het leg>leggen:fiil eerst:zarf alles:islev
        meng>mengen:fiil bloem:isim:de melk:isim:de twee:sayi eieren>ei:isim:het tot:islev glad:sifat
        beslag:isim:het laat>laten:fiil rusten:fiil bak>bakken:fiil hete>heet:sifat pan:isim:de
        boter:isim:de eet>eten:fiil stroop:isim:de suiker:isim:de of:islev snee:isim:de erbij:zarf

        weerbericht:isim:het weekend:isim:het zaterdag:isim:de grijs:sifat koud:sifat af:zarf toe:zarf
        bui:isim:de zondag:isim:de schijnt>schijnen:fiil zon:isim:de iets:zarf warmer>warm:sifat
        zekerheid:isim:de toch:zarf paraplu:isim:de

        zwaar:sifat blijven:fiil gelijk:sifat vind>vinden:fiil antwoord:isim:het

        zij:islev genie:isim:het
        """)

    // MARK: Kelimeler

    /// Parça anahtarı → çizim adı (`parcalar/<anahtar>.svg` olarak yazılır).
    public static let parcaSimgeleri: [String: String] = [
        "ziek": "ziek", "huis": "huis", "op": "op", "bellen": "bellen", "ont": "ont", "bijt": "bijten",
    ]

    private static func isim(_ lemma: String, _ artikel: Artikel, cogul: String?, svg: String? = nil,
                             _ anlam: String, aha: String, parcalar: [Parca] = [], aile: [String] = [],
                             ornek: (String, String)) -> OrnekKelime {
        OrnekKelime(lemma: lemma, tur: .isim, svg: svg ?? lemma, kart: KartIcerigi(
            anlam: anlam, aha: aha, artikel: artikel, cogul: cogul, parcalar: parcalar, aile: aile,
            ornek: Ornek(nl: ornek.0, tr: ornek.1)))
    }

    private static func diger(_ lemma: String, _ tur: SozcukTuru, svg: String? = nil, _ anlam: String, aha: String,
                              parcalar: [Parca] = [], aile: [String] = [], ornek: (String, String),
                              ayrilabilir: [String] = []) -> OrnekKelime {
        OrnekKelime(lemma: lemma, tur: tur, svg: svg ?? lemma, kart: KartIcerigi(
            anlam: anlam, aha: aha, parcalar: parcalar, aile: aile,
            ornek: Ornek(nl: ornek.0, tr: ornek.1), ayrilabilir: ayrilabilir))
    }

    /// Çizimli ve kartlı kelimeler. ziekenhuis, fiets ve opbellen ekran görüntüsü hedefleridir
    /// (Görev 12'deki kart içerikleriyle aynı).
    public static let kelimeler: [OrnekKelime] = [
        isim("fiets", .de, cogul: "fietsen", "bisiklet",
             aha: "Hollanda'da herkesin bir \"fiets\"i var; resimdeki iki tekerleği hatırla.",
             ornek: ("Mijn fiets staat voor de deur.", "Bisikletim kapının önünde duruyor.")),
        diger("fietsen", .fiil, svg: "fiets", "bisiklete binmek",
              aha: "\"fiets\" bisiklet; sonuna -en gelince bisikletle gitmek olur.",
              ornek: ("Wij fietsen elke dag naar school.", "Her gün okula bisikletle gidiyoruz.")),
        isim("regenjas", .de, cogul: "regenjassen", "yağmurluk",
             aha: "Hollandaca yağmurluğa düz Türkçeyle \"yağmur ceketi\" der: regen + jas.",
             ornek: ("Neem je regenjas mee, het gaat regenen.", "Yağmurluğunu yanına al, yağmur yağacak.")),
        isim("raam", .het, cogul: "ramen", "pencere",
             aha: "Resimdeki çerçeveli camı hatırla: raam, evin gözüdür.",
             ornek: ("Doe het raam even open.", "Pencereyi biraz aç.")),
        isim("kat", .de, cogul: "katten", "kedi",
             aha: "Kısa ve keskin, İngilizcedeki \"cat\" gibi: kat.",
             ornek: ("De kat slaapt op de bank.", "Kedi kanepede uyuyor.")),
        isim("leraar", .de, cogul: "leraren", "öğretmen",
             aha: "\"leren\" öğrenmek demek; leraar öğreten kişidir.",
             ornek: ("De leraar legt de les uit.", "Öğretmen dersi anlatıyor.")),
        isim("bord", .het, cogul: "borden", "tahta",
             aha: "Sınıftaki yeşil tahta: bord. Aynı kelime yemek tabağı için de kullanılır.",
             ornek: ("Schrijf je naam op het bord.", "Adını tahtaya yaz.")),
        isim("krijt", .het, cogul: nil, "tebeşir",
             aha: "Tahtada gıcırdayan tebeşiri düşün: krijt.",
             ornek: ("Het krijt is bijna op.", "Tebeşir neredeyse bitti.")),
        isim("potlood", .het, cogul: "potloden", "kurşun kalem",
             aha: "\"lood\" kurşun demek: potlood, içi kurşunlu kalemdir.",
             ornek: ("Mag ik je potlood even lenen?", "Kalemini biraz ödünç alabilir miyim?")),
        diger("ziek", .sifat, "hasta",
              aha: "Resimdeki ateşli yüzü hatırla: ziek.",
              ornek: ("Ik ben ziek en blijf vandaag thuis.", "Hastayım, bugün evde kalıyorum.")),
        diger("opbellen", .fiil, "telefon etmek",
              aha: "Zili (bellen) yukarı (op) kaldır: Hollandaca telefon açmak böyle kurulur.",
              parcalar: [Parca(anahtar: "op", metin: "op", anlam: "yukarı"),
                         Parca(anahtar: "bellen", metin: "bellen", anlam: "zil çalmak")],
              aile: ["opstaan", "aanbellen"],
              ornek: ("Ik bel je morgen op.", "Seni yarın ararım."),
              ayrilabilir: ["ik bel op", "ik belde op"]),
        isim("ziekenhuis", .het, cogul: "ziekenhuizen", "hastane",
             aha: "Hollandaca hastaneye düz Türkçeyle \"hastalar evi\" der. Resimdeki evi hatırla, kelime kendiliğinden gelir.",
             parcalar: [Parca(anahtar: "ziek", metin: "zieken", anlam: "hastalar"),
                        Parca(anahtar: "huis", metin: "huis", anlam: "ev")],
             aile: ["huiswerk", "warenhuis", "ziekenwagen"],
             ornek: ("Haar oma ligt al een week in het ziekenhuis.", "Büyükannesi bir haftadır hastanede yatıyor.")),
        isim("brood", .het, cogul: "broden", "ekmek",
             aha: "İngilizcedeki \"bread\" ile akraba: brood.",
             ornek: ("Wij eten brood met kaas.", "Peynirli ekmek yiyoruz.")),
        isim("vergelijking", .de, cogul: "vergelijkingen", "denklem",
             aha: "\"gelijk\" eşit demek; vergelijking iki yanı eşitleyen şeydir.",
             ornek: ("Los de vergelijking op.", "Denklemi çöz.")),
        diger("durven", .fiil, "cesaret etmek",
              aha: "Elini kaldıran çocuğu hatırla: durven, korkmadan yapmaktır.",
              ornek: ("Durf jij het te vragen?", "Sormaya cesaretin var mı?")),
        diger("oplossen", .fiil, "çözmek",
              aha: "Düğümü yukarı (op) doğru gevşet (lossen): sorun çözülür.",
              ornek: ("Zij lost de som snel op.", "Problemi hızla çözüyor."),
              ayrilabilir: ["ik los op", "ik loste op"]),
        isim("tafel", .de, cogul: "tafels", "masa",
             aha: "Türkçedeki \"tabla\" ile aynı kökten: tafel.",
             ornek: ("Het eten staat op tafel.", "Yemek masada.")),
        isim("boek", .het, cogul: "boeken", "kitap",
             aha: "İngilizcedeki \"book\" ile aynı kök: boek.",
             ornek: ("Ik lees een boek over Nederland.", "Hollanda hakkında bir kitap okuyorum.")),
        isim("brug", .de, cogul: "bruggen", "köprü",
             aha: "İngilizcedeki \"bridge\" ile akraba: brug.",
             ornek: ("We fietsen over de brug.", "Köprünün üstünden bisikletle geçiyoruz.")),
        isim("huis", .het, cogul: "huizen", "ev",
             aha: "İngilizcedeki \"house\" gibi: huis.",
             ornek: ("Ons huis heeft een rode deur.", "Evimizin kırmızı bir kapısı var.")),
        isim("ontbijt", .het, cogul: "ontbijten", "kahvaltı",
             aha: "Gecenin orucundan ilk ısırıkla ayrılırsın: \"ont + bijt\".",
             parcalar: [Parca(anahtar: "ont", metin: "ont", anlam: "ayrılma"),
                        Parca(anahtar: "bijt", metin: "bijt", anlam: "ısırık")],
             aile: ["ontdekken", "bijten", "ontwaken"],
             ornek: ("Wat eet jij bij het ontbijt?", "Kahvaltıda ne yersin?")),
        diger("ontdekken", .fiil, "keşfetmek",
              aha: "Örtüyü (dek) kaldır (ont): altındakini keşfedersin.",
              ornek: ("Kinderen ontdekken graag nieuwe dingen.", "Çocuklar yeni şeyler keşfetmeyi sever.")),
    ]
}
