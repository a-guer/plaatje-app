import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

private let izinliOgeler: Set<String> = [
    "svg", "g", "path", "circle", "ellipse", "rect", "line", "polyline", "polygon", "defs", "clipPath", "use",
]

private let izinliOznitelikler: Set<String> = [
    "viewBox", "xmlns", "d", "cx", "cy", "r", "rx", "ry", "x", "y", "x1", "y1", "x2", "y2", "width", "height",
    "points", "fill", "stroke", "stroke-width", "stroke-linecap", "stroke-linejoin", "stroke-dasharray",
    "opacity", "fill-opacity", "stroke-opacity", "fill-rule", "transform", "id", "clip-path", "href", "xlink:href",
]

private let enBuyukGirdi = 200 * 1024
/// Çıktıdaki en çok `<use>` sayısı. Hedefi `<use>` içeremediği için (bkz. `Temizleyici`) iş
/// en çok `enCokUse × hedef boyu` olur: doğrusal, üstel yelpaze yok. Örnek çizimlerde 0.
let enCokUse = 64
/// Çıktıdaki en çok öğe (kök dahil). Örnek çizimlerin en büyüğünün çok üstünde; çizim işine
/// üst sınır koyar (`<use>` ve clip-path başvuruları bu öğelerle çarpılır).
let enCokOge = 2000
private let svgAdAlani = "http://www.w3.org/2000/svg"

private func ascii(_ c: Character, _ kume: (UInt8) -> Bool) -> Bool {
    c.isASCII && kume(c.asciiValue!)
}
private func harf(_ b: UInt8) -> Bool { (65...90).contains(b) || (97...122).contains(b) }
private func rakam(_ b: UInt8) -> Bool { (48...57).contains(b) }
private func onaltilik(_ b: UInt8) -> Bool { rakam(b) || (65...70).contains(b) || (97...102).contains(b) }

/// Boya olmayan (url içermeyen) değer dilbilgisi: none, currentColor, transparent, #hex, renk adı, rgb()/rgba().
private func duzBoya(_ ham: String) -> Bool {
    let d = ham.trimmingCharacters(in: .whitespaces).lowercased()
    guard !d.isEmpty else { return false }
    if d.hasPrefix("#") {
        let h = d.dropFirst()
        return [3, 4, 6, 8].contains(h.count) && h.allSatisfy { ascii($0, onaltilik) }
    }
    for onek in ["rgba(", "rgb("] where d.hasPrefix(onek) {
        guard d.hasSuffix(")") else { return false }
        let ic = d.dropFirst(onek.count).dropLast()
        return ic.allSatisfy { $0 == "." || $0 == "%" || $0 == "," || $0 == " " || ascii($0, rakam) }
    }
    return d.allSatisfy { ascii($0, harf) }  // none, currentcolor, transparent ve renk adları
}

/// Düz kimlik: harf, rakam, `_ . : -`. `#%61` gibi kodlu ya da boşluklu parçalar çözücüye göre
/// farklı öğeye gidebilir; bunlar bağlantı sayılmaz.
private func duzKimlik<S: StringProtocol>(_ k: S) -> Bool {
    !k.isEmpty && k.allSatisfy { ascii($0) { harf($0) || rakam($0) || $0 == 95 || $0 == 46 || $0 == 58 || $0 == 45 } }
}

/// `fill`/`stroke`/`clip-path` değeri: boya | url(#kimlik) [boşluk boya]. CSS kaçışları baştan elenir.
private func boyaGecerli(_ deger: String) -> Bool {
    let d = deger.trimmingCharacters(in: .whitespaces)
    guard d.lowercased().hasPrefix("url(") else { return duzBoya(d) }
    guard let kapa = d.firstIndex(of: ")") else { return false }
    let kimlik = d[d.index(d.startIndex, offsetBy: 4)..<kapa]
    guard kimlik.hasPrefix("#"), duzKimlik(kimlik.dropFirst()) else { return false }
    let kalan = d[d.index(after: kapa)...]
    if kalan.isEmpty { return true }
    guard kalan.first == " " else { return false }
    return duzBoya(String(kalan))
}

/// `clip-path` değeri: "none" (boş hedef) ya da yalnız `url(#kimlik)`; boya ya da başka biçim nil.
private func kirpmaHedefi(_ deger: String) -> String? {
    let d = deger.trimmingCharacters(in: .whitespaces)
    if d == "none" { return "" }
    guard d.hasPrefix("url(#"), d.hasSuffix(")") else { return nil }
    let kimlik = d.dropFirst(5).dropLast()
    return duzKimlik(kimlik) ? String(kimlik) : nil
}

private func kacir(_ s: String) -> String {
    var o = ""
    for ch in s {
        switch ch {
        case "&": o += "&amp;"
        case "<": o += "&lt;"
        case ">": o += "&gt;"
        case "\"": o += "&quot;"
        default: o.append(ch)
        }
    }
    return o
}

private final class Temizleyici: NSObject, XMLParserDelegate {
    var cikti = ""
    var aciklikBekliyor = false  // son yazılan başlangıç etiketinin ">" kapanışı henüz yazılmadı
    var yigin: [String] = []  // ayrıştırıcının hata kurtarmasına güvenmeyiz: kendi öğe yığınımız
    var atlamaDerinligi: Int?  // atılan alt ağacın kök derinliği (yığın boyu)
    var kokKapandi = false
    var kokGordu = false
    var viewBoxVar = false
    var gecersiz = false
    // <use> sınırı: sayı, hedefler ve alt ağacında (kendisi dahil) <use> bulunan kimlikler.
    var useSayisi = 0
    var useHedefleri: [String] = []
    var useIcerenKimlikler = Set<String>()
    var yazilanlar: [(kimlik: String?, useVar: Bool)] = []  // çıktıya yazılan açık öğeler
    var ogeSayisi = 0
    // Açık <clipPath> alt ağacının kök derinliği. clipPath başvuran her öğe için yeniden
    // çizilir; içinde <use> (red) ve clip-path (atılır) olursa zincirle iş katlanır.
    var kirpmaDerinligi: Int?
    // clip-path yalnız bir <clipPath> öğesine gidebilir. Hedef sonradan tanımlanabildiği için
    // yazılan her clip-path özniteliğinin çıktıdaki yeri (UTF-8 bayt aralığı) ve hedefi tutulur;
    // ayrıştırma bitince hedefi çıktıdaki bir clipPath olmayanlar çıkarılır.
    var kirpmaBasvurulari: [(bas: Int, uzunluk: Int, hedef: String?)] = []
    var kirpmaKimlikleri = Set<String>()
    var digerKimlikler = Set<String>()  // clipPath olmayan öğelerin kimlikleri (çift kimlik = belirsiz hedef)

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String]) {
        yigin.append(elementName)
        if atlamaDerinligi != nil { return }
        let kok = !kokGordu
        kokGordu = true
        guard izinliOgeler.contains(elementName) else {
            if kok { gecersiz = true; parser.abortParsing() }
            else { atlamaDerinligi = yigin.count }
            return
        }
        if kok && elementName != "svg" { gecersiz = true; parser.abortParsing(); return }
        if aciklikBekliyor { cikti += ">" }
        cikti += "<" + elementName
        if kok {
            cikti += " xmlns=\"\(svgAdAlani)\""
            if let vb = attributeDict["viewBox"], !vb.isEmpty { viewBoxVar = true }
        }
        let use = elementName == "use"
        if elementName == "clipPath" && kirpmaDerinligi == nil { kirpmaDerinligi = yigin.count }
        let kirpmaIcinde = kirpmaDerinligi != nil
        if use && kirpmaIcinde { gecersiz = true; parser.abortParsing(); return }
        ogeSayisi += 1
        if ogeSayisi > enCokOge { gecersiz = true; parser.abortParsing(); return }
        if use {
            useSayisi += 1
            if useSayisi > enCokUse { gecersiz = true; parser.abortParsing(); return }
        }
        var kimlik: String?
        // `xmlns:xlink` yazılmadığından `xlink:href` SVG 2'deki `href` olarak yazılır; ikisi birden varsa
        // `href` kazanır (yinelenen öznitelik XML'i bozar).
        let hrefVar = attributeDict["href"] != nil
        for ad0 in attributeDict.keys.sorted() {
            guard izinliOznitelikler.contains(ad0), let deger = attributeDict[ad0] else { continue }
            if ad0 == "xlink:href" && hrefVar { continue }
            let ad = ad0 == "xlink:href" ? "href" : ad0
            if ad == "xmlns" { continue }
            if (ad == "href" || ad == "xlink:href") && !(deger.hasPrefix("#") && duzKimlik(deger.dropFirst())) { continue }
            if deger.contains("\\") { continue }
            if (ad == "fill" || ad == "stroke" || ad == "clip-path") && !boyaGecerli(deger) { continue }
            if ad == "id" && !duzKimlik(deger) { continue }  // yalnız başvurulabilir düz kimlikler
            if ad == "clip-path" && kirpmaIcinde { continue }  // clipPath içinde zincir yok
            if ad == "id" { kimlik = deger }
            if use && (ad == "href" || ad == "xlink:href") { useHedefleri.append(String(deger.dropFirst())) }
            let yazilan = " \(ad)=\"\(kacir(deger))\""
            if ad == "clip-path" {
                guard let hedef = kirpmaHedefi(deger) else { continue }
                kirpmaBasvurulari.append((cikti.utf8.count, yazilan.utf8.count, hedef.isEmpty ? nil : hedef))
            }
            cikti += yazilan
        }
        if let kimlik {
            if elementName == "clipPath" { kirpmaKimlikleri.insert(kimlik) } else { digerKimlikler.insert(kimlik) }
        }
        yazilanlar.append((kimlik, use))
        aciklikBekliyor = true
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?) {
        guard yigin.last == elementName else {
            gecersiz = true; parser.abortParsing(); return
        }
        let derinlik = yigin.count
        yigin.removeLast()
        if derinlik == 1 { kokKapandi = true }
        if let a = atlamaDerinligi {
            if derinlik == a { atlamaDerinligi = nil }
            return
        }
        if derinlik == kirpmaDerinligi { kirpmaDerinligi = nil }
        if let oge = yazilanlar.popLast(), oge.useVar {
            if let k = oge.kimlik { useIcerenKimlikler.insert(k) }
            if !yazilanlar.isEmpty { yazilanlar[yazilanlar.count - 1].useVar = true }
        }
        if aciklikBekliyor { cikti += "/>"; aciklikBekliyor = false }
        else { cikti += "</\(elementName)>" }
    }
}

/// Modelin ürettiği SVG'yi beyaz listeyle yeniden yazar; güvenilmeyen girdi için.
public func svgTemizle(_ ham: String) throws(YZHatasi) -> String {
    guard ham.utf8.count <= enBuyukGirdi, let veri = ham.data(using: .utf8) else { throw .bicim }
    // DTD/varlık tanımı gerekmez; üstel genişleme saldırılarına karşı baştan reddet.
    if ham.contains("<!DOCTYPE") || ham.contains("<!ENTITY") { throw .bicim }
    let ayristirici = XMLParser(data: veri)
    ayristirici.shouldProcessNamespaces = false
    ayristirici.shouldResolveExternalEntities = false
    let t = Temizleyici()
    ayristirici.delegate = t
    let tamam = ayristirici.parse()
    guard tamam, !t.gecersiz, t.kokGordu, t.kokKapandi, t.yigin.isEmpty, t.viewBoxVar, !t.cikti.isEmpty else { throw .bicim }
    // Hedefi (kendisi ya da alt ağacı) <use> içeren <use>: iç içe başvuru, döngü ya da yelpaze.
    // Aynı kimlik birden çok öğedeyse biri bile <use> içeriyorsa reddedilir.
    if t.useHedefleri.contains(where: t.useIcerenKimlikler.contains) { throw .bicim }
    // Hedefi çıktıdaki bir <clipPath> olmayan clip-path öznitelikleri çıkarılır (sondan başa).
    var baytlar = Array(t.cikti.utf8)
    var degisti = false
    for b in t.kirpmaBasvurulari.reversed() {
        guard let hedef = b.hedef,
              !t.kirpmaKimlikleri.contains(hedef) || t.digerKimlikler.contains(hedef) else { continue }
        baytlar.removeSubrange(b.bas..<(b.bas + b.uzunluk))
        degisti = true
    }
    return degisti ? String(decoding: baytlar, as: UTF8.self) : t.cikti
}
