#!/usr/bin/env python3
"""Aynı modülde çakışan üst düzey adları bulur (R4-34).

`swiftc -parse` bu hata sınıfını görmez: farklı dosyalardaki `private struct X` ile `struct X`
aynı modülde "invalid redeclaration" verir. Plan 3'ten beri Mac derlemesi koşmadığı için iki
çakışma (KelimeKarti, OrnekNotu) birikmişti.

Kullanım:  python3 -I scripts/ad-cakismasi.py [--swiftc]
Denetlenen modüller: Sources/Plaatje, Sources/PlaatjeCore, Tests/PlaatjeTests.

1. Üst düzey ad (tür, typealias, let/var, func) iki dosyada geçiyorsa ve ikisi birden
   private/fileprivate değilse çakışmadır. Aynı adlı func'lar ancak imza satırları aynıysa sayılır
   (aşırı yükleme serbesttir).
2. Aynı türün (gövde ya da extension) aynı adlı, aynı static'likte üyesi iki ayrı dosyadaysa
   çakışma adayıdır (func'larda yine imza satırı aynıysa).
3. Uygulamanın üst düzey adı PlaatjeCore'un public bir adını gölgeliyorsa, ya da uygulamanın
   bir extension üyesi PlaatjeCore'daki aynı türün public üyesiyle aynı adı taşıyorsa bildirilir.
4. --swiftc: her dosyanın üst düzey türleri boş taslak olarak yazılır ve
   `swiftc -typecheck -swift-version 6 -continue-building-after-errors` ile denetlenir; böylece
   çakışma derleyicinin kendisiyle yeniden üretilir.

Çıkış: çakışma yoksa 0, varsa 1.
"""
import collections
import os
import re
import subprocess
import sys
import tempfile

KOK = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODULLER = ["Sources/Plaatje", "Sources/PlaatjeCore", "Tests/PlaatjeTests"]


def yorumsuz(src):
    """Yorumları ve dizgi içeriklerini atar; satır sayısını korur."""
    out, i, n = [], 0, len(src)
    while i < n:
        if src.startswith("//", i):
            j = src.find("\n", i)
            i = n if j < 0 else j
            continue
        if src.startswith("/*", i):
            d, i = 1, i + 2
            while i < n and d:
                if src.startswith("/*", i):
                    d, i = d + 1, i + 2
                elif src.startswith("*/", i):
                    d, i = d - 1, i + 2
                else:
                    if src[i] == "\n":
                        out.append("\n")
                    i += 1
            continue
        m = re.match(r'(#*)"""', src[i:])
        if m:
            son = '"""' + m.group(1)
            j = src.find(son, i + len(m.group(0)))
            j = n - len(son) if j < 0 else j
            out.append('""' + "\n" * src[i:j + len(son)].count("\n"))
            i = j + len(son)
            continue
        m = re.match(r'(#*)"', src[i:])
        if m:
            h = m.group(1)
            i += len(m.group(0))
            while i < n:
                if src[i] == "\\" and not h:
                    if i + 1 < n and src[i + 1] == "(":
                        d, i = 1, i + 2
                        while i < n and d:
                            if src[i] == "(":
                                d += 1
                            elif src[i] == ")":
                                d -= 1
                            elif src[i] == '"':
                                i += 1
                                while i < n and src[i] != '"':
                                    i += 2 if src[i] == "\\" else 1
                            i += 1
                        continue
                    i += 2
                    continue
                if src.startswith('"' + h, i):
                    i += 1 + len(h)
                    break
                i += 1
            out.append('""')
            continue
        out.append(src[i])
        i += 1
    return "".join(out)


TUR = r"(?:struct|class|enum|actor|protocol|typealias|func|var|let|extension|init|subscript|case)"
NIT = (r"(?:(?:public|private|fileprivate|internal|open|final|static|nonisolated|package|"
       r"@\w+(?:\([^)]*\))?|mutating|override|convenience|required|indirect|dynamic|lazy|weak|unowned)\s+)*")
BILDIRIM = re.compile(r"^\s*" + NIT + r"(" + TUR + r")\b\s*([A-Za-z_`][\w`]*)?")
Bildirim = collections.namedtuple("Bildirim", "dosya tur ad derinlik kap erisim satir imza static")


def tara(yol):
    src = yorumsuz(open(yol, encoding="utf-8").read())
    sonuc, derinlik, yigin, bekleyen = [], 0, [], None
    for no, satir in enumerate(src.split("\n"), 1):
        m = BILDIRIM.match(satir)
        if m and derinlik == len(yigin):
            tur, ad = m.group(1), m.group(2) or ""
            on = satir[:m.start(1)]
            erisim = ("private" if re.search(r"\b(private|fileprivate)\b", on)
                      else "public" if re.search(r"\b(public|open)\b", on) else "internal")
            sonuc.append(Bildirim(yol, tur, ad, derinlik, yigin[-1][0] if yigin else None, erisim, no,
                                  re.sub(r"\b(public|private|fileprivate|internal|open)\s+", "", satir.strip()),
                                  bool(re.search(r"\b(static|class)\s", on))))
            if tur in ("struct", "class", "enum", "actor", "protocol", "extension"):
                if tur == "extension":
                    tad = re.match(r"^\s*" + NIT + r"extension\s+([\w.]+)", satir).group(1)
                else:
                    tad = (yigin[-1][0] + "." + ad) if yigin else ad
                bekleyen = tad
        for ch in satir:
            if ch == "{":
                derinlik += 1
                if bekleyen:
                    yigin.append((bekleyen, derinlik))
                    bekleyen = None
            elif ch == "}":
                if yigin and yigin[-1][1] == derinlik:
                    yigin.pop()
                derinlik -= 1
    return sonuc


def modul(yol):
    hepsi = []
    for dp, _, fs in os.walk(os.path.join(KOK, yol)):
        for f in sorted(fs):
            if f.endswith(".swift"):
                hepsi += tara(os.path.join(dp, f))
    return hepsi


def cakisir(grup):
    if len({b.dosya for b in grup}) < 2:
        return False
    if all(b.erisim == "private" for b in grup):
        return False
    if all(b.tur in ("func", "init", "subscript") for b in grup):
        imzalar = [re.sub(r"\s+", " ", b.imza.split("{")[0]).strip() for b in grup]
        return len(set(imzalar)) < len(imzalar)
    return True


def goster(b):
    return f"  {os.path.relpath(b.dosya, KOK)}:{b.satir}: {b.imza[:120]}"


def main():
    bulgular = []
    tablo = {m: modul(m) for m in MODULLER}
    for m, hepsi in tablo.items():
        ust = collections.defaultdict(list)
        uye = collections.defaultdict(list)
        # Dosyaya özel türlerin üyeleri yalnız kendi dosyalarında görünür.
        ozel = {(b.dosya, b.ad) for b in hepsi if b.derinlik == 0 and b.erisim == "private"
                and b.tur in ("struct", "class", "enum", "actor", "protocol")}
        for b in hepsi:
            if b.derinlik == 0 and b.tur != "extension" and b.ad:
                ust[b.ad].append(b)
            elif b.derinlik > 0 and b.kap and b.tur != "case" and b.ad:
                kap = b.kap + "@" + b.dosya if (b.dosya, b.kap.split(".")[0]) in ozel else b.kap
                uye[(kap, b.ad, b.static)].append(b)
        for ad, grup in sorted(ust.items()):
            if cakisir(grup):
                bulgular.append(f"{m}: üst düzey '{ad}' çakışıyor\n" + "\n".join(map(goster, grup)))
        for (kap, ad, _), grup in sorted(uye.items()):
            if cakisir(grup):
                bulgular.append(f"{m}: {kap.split('@')[0]}.{ad} iki dosyada\n" + "\n".join(map(goster, grup)))
    cekirdek = {b.ad for b in tablo["Sources/PlaatjeCore"]
                if b.derinlik == 0 and b.erisim == "public" and b.tur != "extension"}
    for b in tablo["Sources/Plaatje"]:
        if b.derinlik == 0 and b.tur != "extension" and b.ad in cekirdek and b.tur != "func":
            bulgular.append(f"Sources/Plaatje: '{b.ad}' PlaatjeCore'daki public adı gölgeliyor\n" + goster(b))
    cekirdekUye = collections.defaultdict(list)
    for b in tablo["Sources/PlaatjeCore"]:
        if b.derinlik > 0 and b.kap and b.erisim == "public" and b.tur != "case":
            cekirdekUye[(b.kap, b.ad, b.static)].append(b)
    for b in tablo["Sources/Plaatje"]:
        if b.derinlik > 0 and b.kap and b.ad and (b.kap, b.ad, b.static) in cekirdekUye and b.ad not in ("body", "id"):
            grup = cekirdekUye[(b.kap, b.ad, b.static)] + [b]
            if b.tur not in ("func", "init", "subscript") or cakisir(grup):
                bulgular.append(f"Sources/Plaatje: {b.kap}.{b.ad} PlaatjeCore'da da var\n" + "\n".join(map(goster, grup)))

    if "--swiftc" in sys.argv:
        for m, hepsi in tablo.items():
            with tempfile.TemporaryDirectory() as td:
                dosyalar = collections.defaultdict(list)
                for b in hepsi:
                    if b.derinlik == 0 and b.tur in ("struct", "class", "enum", "actor", "protocol", "typealias"):
                        on = "private " if b.erisim == "private" else ""
                        dosyalar[b.dosya].append(f"{on}typealias {b.ad} = Int" if b.tur == "typealias"
                                                 else f"{on}{b.tur} {b.ad} {{}}")
                yollar = []
                for k, (d, satirlar) in enumerate(sorted(dosyalar.items())):
                    p = os.path.join(td, f"{k:03d}_{os.path.basename(d)}")
                    open(p, "w").write("\n".join(satirlar) + "\n")
                    yollar.append(p)
                if not yollar:
                    continue
                r = subprocess.run(["swiftc", "-typecheck", "-swift-version", "6",
                                    "-continue-building-after-errors"] + yollar,
                                   capture_output=True, text=True)
                hatalar = sorted({s.replace(td + "/", "") for s in r.stderr.splitlines()
                                  if s.startswith(td) and "error:" in s})
                print(f"swiftc taslak ({m}, {len(yollar)} dosya): çıkış {r.returncode}")
                if r.returncode:
                    bulgular.append(f"{m}: swiftc taslak denetimi\n" + "\n".join("  " + h for h in hatalar))

    for b in bulgular:
        print(b)
    print("çakışma yok" if not bulgular else f"{len(bulgular)} çakışma")
    return 1 if bulgular else 0


if __name__ == "__main__":
    sys.exit(main())
