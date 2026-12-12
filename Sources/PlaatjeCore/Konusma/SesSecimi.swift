import Foundation

public enum SesKalitesi: Int, Comparable, Sendable {
    case varsayilan = 1, gelismis = 2, premium = 3

    public static func < (a: SesKalitesi, b: SesKalitesi) -> Bool { a.rawValue < b.rawValue }

    public var ad: String {
        switch self {
        case .varsayilan: "Basit"
        case .gelismis: "Geliştirilmiş"
        case .premium: "Premium"
        }
    }
}

public struct SesBilgisi: Equatable, Identifiable, Sendable {
    public let id: String
    public let ad: String
    public let dil: String
    public let kalite: SesKalitesi

    public init(id: String, ad: String, dil: String, kalite: SesKalitesi) {
        self.id = id
        self.ad = ad
        self.dil = dil
        self.kalite = kalite
    }
}

public enum SesRehberi: Equatable, Sendable {
    case sesYok, dahaIyisiVar

    public var baslik: String {
        switch self {
        case .sesYok: "Hollandaca ses yüklü değil"
        case .dahaIyisiVar: "Daha doğal bir ses var"
        }
    }

    public var metin: String {
        switch self {
        case .sesYok: "Dinlemek için Mac'ine bir Hollandaca ses indir. Bir kez yapılır, birkaç dakika sürer."
        case .dahaIyisiVar: "Şu anki Hollandaca ses basit kalitede. Geliştirilmiş ya da Premium bir ses çok daha doğal okur."
        }
    }

    /// Başlığın yanındaki SF Symbol.
    public var simge: String {
        switch self {
        case .sesYok: "speaker.slash"
        case .dahaIyisiVar: "waveform"
        }
    }

    public var adimlar: [String] {
        ["Sistem Ayarları'nı aç",
         "Erişilebilirlik › Seslendirilen İçerik",
         "Sistem sesi › Sesleri Yönet…",
         "Nederlands (Nederland) altından bir ses indir; Premium en doğalıdır"]
    }
}

public enum SesSecimi {
    /// `nl` ile başlayan sesler: `nl-NL` önce, sonra kalite azalan, sonra ad.
    public static func hollandacaSesler(_ s: [SesBilgisi]) -> [SesBilgisi] {
        func nlNL(_ v: SesBilgisi) -> Bool { v.dil.lowercased().replacingOccurrences(of: "_", with: "-") == "nl-nl" }
        return s.filter { $0.dil.lowercased().hasPrefix("nl") }.sorted { a, b in
            if nlNL(a) != nlNL(b) { return nlNL(a) }
            if a.kalite != b.kalite { return a.kalite > b.kalite }
            return a.ad.localizedCaseInsensitiveCompare(b.ad) == .orderedAscending
        }
    }

    /// Tercih Hollandaca listedeyse o, değilse listenin ilki.
    public static func sec(_ s: [SesBilgisi], tercih: String?) -> SesBilgisi? {
        let liste = hollandacaSesler(s)
        if let tercih, let v = liste.first(where: { $0.id == tercih }) { return v }
        return liste.first
    }

    /// Hollandaca ses yoksa `.sesYok`; en iyisi basitse `.dahaIyisiVar`; değilse `nil`.
    public static func rehber(_ s: [SesBilgisi]) -> SesRehberi? {
        let liste = hollandacaSesler(s)
        guard let enIyi = liste.map(\.kalite).max() else { return .sesYok }
        return enIyi == .varsayilan ? .dahaIyisiVar : nil
    }
}

public enum KonusmaHizi: String, Codable, CaseIterable, Sendable {
    case yavas, normal

    public static let varsayilan = KonusmaHizi.yavas

    public var oran: Float {
        switch self {
        case .yavas: 0.42
        case .normal: 0.5
        }
    }

    public var ad: String {
        switch self {
        case .yavas: "Yavaş"
        case .normal: "Normal"
        }
    }
}
