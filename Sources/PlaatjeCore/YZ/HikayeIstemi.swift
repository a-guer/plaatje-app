import Foundation

/// Sonnet'in yazdığı, henüz yerleşmemiş hikâye.
public struct HikayeTaslagi: Equatable, Sendable {
    public let baslik: String
    public let baslikTr: String
    public let kareler: [HikayeKaresi]
    /// Altyazılarda kullanılan liste numaraları: 1 tabanlı, ilk geçiş sırasıyla, tekrarsız.
    public let kullanilan: [Int]

    public init(baslik: String, baslikTr: String, kareler: [HikayeKaresi], kullanilan: [Int]) {
        self.baslik = baslik; self.baslikTr = baslikTr; self.kareler = kareler; self.kullanilan = kullanilan
    }
}

/// Günün hikâyesinin metni (Plan 4, K5): Sonnet dört kareyi, altyazıları ve sahne tariflerini yazar.
public enum HikayeIstemi {
    /// Bir altyazının en çok karakteri (satır sonları boşluğa çevrildikten sonra).
    static let enUzunAltyazi = 240
    /// Başlığın en çok karakteri; uzunu kesilir.
    static let enUzunBaslik = 60

    public static let sistem = """
    Sen Hollandaca öğrenen Türk bir yetişkin için dört karelik, sıcak ve komik bir günlük çizgi hikâye yazarsın.
    Ana karakter hep Ayşe: Hollanda'da yaşayan, meraklı ve biraz sakar bir kadın; kısa koyu saçlı, sarı yağmurluklu. Ayşe her hikâyede aynı kişidir.

    Kullanıcı numaralı bir kelime listesi verir: öğrencinin son günlerde resimleriyle tanıştığı kelimeler.
    Kurallar:
    - Listedeki kelimelerin en az dördünü, olabildiğince çoğunu doğal biçimde kullan. Çekimli biçimler serbesttir (fietsen → fietst).
    - nl: karenin altyazısı; A2 düzeyinde Hollandaca, bir ya da iki kısa cümle, en çok 18 sözcük. Listedekiler dışında yalnız çok yaygın kelimeler kullan.
    - tr: altyazının doğal Türkçe çevirisi.
    - sahne: çizer için karenin Türkçe tarifi, bir ya da iki cümle: Ayşe ne yapıyor, nerede, hangi nesneler görünüyor. Yazı, tabela ya da konuşma balonu isteme.
    - kelimeler: bu karenin altyazısında geçen liste numaraları.
    - baslik: Hollandaca kısa başlık, en çok 40 karakter. baslikTr: başlığın Türkçesi.
    - Dördüncü kare küçük, gülümseten bir sonla biter.
    Yalnızca şemaya uyan JSON döndür.
    """

    public static let sema: JSONDegeri = {
        func yazi(_ s: String) -> JSONDegeri { .yazi(s) }
        func gerekli(_ a: [String]) -> JSONDegeri { .dizi(a.map(yazi)) }
        let metin = JSONDegeri.nesne(["type": yazi("string")])
        let kare = JSONDegeri.nesne([
            "type": yazi("object"),
            "properties": .nesne([
                "nl": metin,
                "tr": metin,
                "sahne": metin,
                "kelimeler": .nesne(["type": yazi("array"), "items": .nesne(["type": yazi("integer")])]),
            ]),
            "required": gerekli(["nl", "tr", "sahne", "kelimeler"]),
            "additionalProperties": .mantik(false),
        ])
        // Kare sayısı şemada değil ayrıştırmada denetlenir (K5): minItems/maxItems yok.
        return .nesne([
            "type": yazi("object"),
            "properties": .nesne([
                "baslik": metin,
                "baslikTr": metin,
                "kareler": .nesne(["type": yazi("array"), "items": kare]),
            ]),
            "required": gerekli(["baslik", "baslikTr", "kareler"]),
            "additionalProperties": .mantik(false),
        ])
    }()

    /// İstemdeki tür adı (Türkçe).
    public static func turAdi(_ t: SozcukTuru) -> String {
        switch t {
        case .isim: "isim"
        case .fiil: "fiil"
        case .sifat: "sıfat"
        case .zarf: "zarf"
        case .islev, .ozelAd, .sayi, .diger: "diğer"
        }
    }

    public static func istek(secim: HikayeSecimi) -> MesajIstegi {
        let satirlar = secim.kelimeler.enumerated().map { i, k in
            "\(i + 1). \(k.anahtar.lemma) (\(turAdi(k.tur))\(k.artikel.map { ", \($0.rawValue)" } ?? "")): \(k.anlam)"
        }
        return MesajIstegi(
            model: "claude-sonnet-5-5", maxTokens: 8000, system: sistem,
            kullanici: "Kelimeler:\n" + satirlar.joined(separator: "\n"),
            dusunme: false, efor: "medium", jsonSema: sema, zamanAsimi: .seconds(120))
    }

    private struct Yanit: Decodable {
        struct Kare: Decodable { let nl: String; let tr: String; let sahne: String; let kelimeler: [Int] }
        let baslik: String
        let baslikTr: String
        let kareler: [Kare]
    }

    private static func kirp(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// K5: tam `kareSayisi` kare; boş olmayan `nl` ve `sahne`; `nl` satır sonları boşluğa çevrilmiş ve en çok
    /// `enUzunAltyazi` karakter; boş olmayan başlık (en çok `enUzunBaslik` karakter tutulur); aralık dışı
    /// numaralar atıldıktan sonra en az `min(4, kelimeSayisi)` farklı numara. Tutmazsa `.bicim`.
    public static func ayristir(_ metin: String, kelimeSayisi: Int) throws(YZHatasi) -> HikayeTaslagi {
        let yanit: Yanit
        do {
            yanit = try JSONDecoder().decode(Yanit.self, from: Data(metin.utf8))
        } catch {
            throw .bicim
        }
        let baslik = kirp(yanit.baslik)
        guard !baslik.isEmpty, yanit.kareler.count == HikayeKurali.kareSayisi else { throw .bicim }

        var kareler: [HikayeKaresi] = []
        var kullanilan: [Int] = []
        for k in yanit.kareler {
            let nl = kirp(String(k.nl.map { $0.isNewline ? " " : $0 }))
            let sahne = kirp(k.sahne)
            guard !nl.isEmpty, nl.count <= enUzunAltyazi, !sahne.isEmpty else { throw .bicim }
            kareler.append(HikayeKaresi(nl: nl, tr: kirp(k.tr), sahne: sahne))
            for n in k.kelimeler where n >= 1 && n <= kelimeSayisi && !kullanilan.contains(n) {
                kullanilan.append(n)
            }
        }
        guard kullanilan.count >= min(HikayeKurali.enAzKelime, kelimeSayisi) else { throw .bicim }
        return HikayeTaslagi(baslik: kirp(String(baslik.prefix(enUzunBaslik))), baslikTr: kirp(yanit.baslikTr),
                             kareler: kareler, kullanilan: kullanilan)
    }

    /// Hikâyeyi yazdırır; biçim hatası bir kez yeniden denenir. Diğer hatalar ve iptal olduğu gibi yayılır.
    public static func getir(secim: HikayeSecimi, gonderici: MesajGonderici) async throws -> HikayeTaslagi {
        let sayi = secim.kelimeler.count
        return try await bicimdeBirKezDene(gonderici: gonderici, istek: istek(secim: secim)) {
            (m: String) throws(YZHatasi) in try ayristir(m, kelimeSayisi: sayi)
        }
    }
}
