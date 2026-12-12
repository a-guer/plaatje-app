import Foundation
import Testing
@testable import PlaatjeCore

@Suite struct ZamanlayiciTests {
    private let takvim: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return c
    }()

    private func an(_ y: Int, _ ay: Int, _ g: Int, _ sa: Int = 12, _ dk: Int = 0) -> Date {
        takvim.date(from: DateComponents(year: y, month: ay, day: g, hour: sa, minute: dk))!
    }

    private func yakin(_ a: Double, _ b: Double, _ tol: Double = 0.001) -> Bool {
        abs(a - b) <= tol
    }

    @Test func ilkUnuttu() {
        let d = Zamanlayici.ilk(.unuttu, simdi: an(2026, 12, 11, 10), takvim: takvim)
        #expect(d.stabilite == 0.212)
        #expect(yakin(d.zorluk, 6.4133))
        #expect(d.siradaki == an(2026, 12, 12, 4))
    }

    @Test func ilkZorluklarKirpilmis() {
        #expect(yakin(Zamanlayici.ilkZorluk(1), 6.4133))
        #expect(yakin(Zamanlayici.ilkZorluk(2), 5.1122))
        #expect(yakin(Zamanlayici.ilkZorluk(3), 2.1181))
        #expect(Zamanlayici.ilkZorluk(4) == 1)
    }

    @Test func zamanindaIyiDizisi() {
        var d = Zamanlayici.ilk(.unuttu, simdi: an(2026, 12, 11, 10), takvim: takvim)
        let stabilite = [1.8868, 6.2637, 17.3448, 43.7026, 101.8116]
        let zorluk = [6.4079, 6.4025, 6.3971, 6.3917, 6.3863]
        let aralik = [2, 6, 17, 44, 102]
        for i in 0..<5 {
            let simdi = d.siradaki.addingTimeInterval(6 * 3600)
            if i == 0 {
                #expect(yakin(Zamanlayici.hatirlama(d, simdi: simdi, takvim: takvim), 0.7662))
            }
            d = Zamanlayici.sonraki(d, not: .iyi, simdi: simdi, takvim: takvim)
            #expect(yakin(d.stabilite, stabilite[i]), "stabilite \(i): \(d.stabilite)")
            #expect(yakin(d.zorluk, zorluk[i]), "zorluk \(i): \(d.zorluk)")
            #expect(Zamanlayici.aralik(stabilite: d.stabilite) == aralik[i])
        }
    }

    @Test func unutmaDusurur() {
        let son = an(2026, 12, 11, 10)
        let d = FSRSDurumu(stabilite: 43.7026, zorluk: 6.3917, sonTekrar: son, siradaki: an(2027, 1, 24, 4))
        let simdi = takvim.date(byAdding: .day, value: 44, to: son)!
        #expect(yakin(Zamanlayici.hatirlama(d, simdi: simdi, takvim: takvim), 0.8995))
        let y = Zamanlayici.sonraki(d, not: .unuttu, simdi: simdi, takvim: takvim)
        #expect(yakin(y.stabilite, 2.6802))
        #expect(yakin(y.zorluk, 8.8050))
        #expect(Zamanlayici.aralik(stabilite: y.stabilite) == 3)
    }

    @Test func zorAzArtirir() {
        let son = an(2026, 12, 11, 10)
        let d = Zamanlayici.ilk(.unuttu, simdi: son, takvim: takvim)
        let y = Zamanlayici.sonraki(d, not: .zor, simdi: an(2026, 12, 12, 10), takvim: takvim)
        #expect(yakin(y.stabilite, 1.2192))
        #expect(yakin(y.zorluk, 7.6100))
    }

    @Test func erkenIyi() {
        let son = an(2026, 12, 11, 10)
        let d = FSRSDurumu(stabilite: 17.3448, zorluk: 6.3971, sonTekrar: son, siradaki: an(2026, 12, 28, 4))
        let simdi = takvim.date(byAdding: .day, value: 13, to: son)!
        #expect(yakin(Zamanlayici.hatirlama(d, simdi: simdi, takvim: takvim), 0.9186))
        let y = Zamanlayici.sonraki(d, not: .iyi, simdi: simdi, takvim: takvim)
        #expect(yakin(y.stabilite, 38.9586))
    }

    @Test func gunSiniriSabahDortte() {
        #expect(Zamanlayici.gun(an(2026, 12, 11, 0, 30), takvim: takvim) == "2026-12-10")
        #expect(Zamanlayici.gun(an(2026, 12, 11, 3, 59), takvim: takvim) == "2026-12-10")
        #expect(Zamanlayici.gun(an(2026, 12, 11, 4, 0), takvim: takvim) == "2026-12-11")
    }

    @Test func yazSaatiGunleriDortSiniri() {
        #expect(Zamanlayici.gun(an(2026, 3, 29, 3, 30), takvim: takvim) == "2026-03-28")
        #expect(Zamanlayici.gun(an(2026, 3, 29, 4, 30), takvim: takvim) == "2026-03-29")
        #expect(Zamanlayici.gun(an(2026, 10, 25, 3, 30), takvim: takvim) == "2026-10-24")
        #expect(Zamanlayici.gun(an(2026, 10, 25, 4, 30), takvim: takvim) == "2026-10-25")
    }

    @Test func saatGeriGidinceGecenGunSifir() {
        let bugun = an(2026, 12, 11, 10)
        let yarin = an(2026, 12, 12, 10)
        #expect(Zamanlayici.gunFarki(yarin, bugun, takvim: takvim) == 0)
        let d = Zamanlayici.ilk(.unuttu, simdi: yarin, takvim: takvim)
        #expect(Zamanlayici.hatirlama(d, simdi: bugun, takvim: takvim) <= 1)
    }

    @Test func yazSaatiGecisi() {
        #expect(Zamanlayici.gunFarki(an(2026, 3, 28, 12), an(2026, 3, 30, 12), takvim: takvim) == 2)
    }

    @Test func yaklasti() {
        let son = an(2026, 12, 11, 10)
        let d = FSRSDurumu(stabilite: 17.0, zorluk: 5, sonTekrar: son, siradaki: an(2026, 12, 28, 4))
        #expect(Zamanlayici.aralik(stabilite: 17.0) == 17)
        let g11 = takvim.date(byAdding: .day, value: 11, to: son)!
        let g12 = takvim.date(byAdding: .day, value: 12, to: son)!
        #expect(!Zamanlayici.yaklastiMi(d, simdi: g11, takvim: takvim))
        #expect(Zamanlayici.yaklastiMi(d, simdi: g12, takvim: takvim))
    }

    @Test func aralikSonluOlmayanDegerdeCokmez() {
        #expect(Zamanlayici.aralik(stabilite: .nan) == 1)
        #expect(Zamanlayici.aralik(stabilite: .infinity) == Zamanlayici.enUzunAralik)
        #expect(Zamanlayici.aralik(stabilite: -.infinity) == 1)
        #expect(Zamanlayici.aralik(stabilite: 1e300) == Zamanlayici.enUzunAralik)
        #expect(Zamanlayici.aralik(stabilite: -5) == 1)
        #expect(Zamanlayici.aralik(stabilite: 40_000) == Zamanlayici.enUzunAralik)
    }

    @Test func bozukStabiliteyleSonrakiCokmez() {
        let son = an(2026, 12, 11, 10)
        let simdi = an(2026, 12, 20, 10)
        for s in [0.0, -3, 1e300, .nan, .infinity] {
            for z in [5.0, .nan, -.infinity, 1e300] {
                let d = FSRSDurumu(stabilite: s, zorluk: z, sonTekrar: son, siradaki: son)
                for not in [Not.unuttu, .zor, .iyi] {
                    let y = Zamanlayici.sonraki(d, not: not, simdi: simdi, takvim: takvim)
                    #expect(y.stabilite.isFinite && y.stabilite > 0, "s \(s) z \(z) \(not): \(y.stabilite)")
                    #expect(y.zorluk >= 1 && y.zorluk <= 10, "s \(s) z \(z) \(not): \(y.zorluk)")
                    #expect(y.siradaki > simdi)
                }
                _ = Zamanlayici.yaklastiMi(d, simdi: simdi, takvim: takvim)
            }
        }
    }

    @Test func bozukDurumCozulurkenTemizlenir() throws {
        let json = #"""
        [{"stabilite": -4, "zorluk": 1e300, "sonTekrar": 0, "siradaki": 0},
         {"stabilite": 1e300, "zorluk": -2, "sonTekrar": 0, "siradaki": 0},
         {"stabilite": 0, "zorluk": 0, "sonTekrar": 0, "siradaki": 0},
         {"stabilite": 12.5, "zorluk": 4.25, "sonTekrar": 0, "siradaki": 0}]
        """#
        let d = try JSONDecoder().decode([FSRSDurumu].self, from: Data(json.utf8))
        #expect(d[0].stabilite == FSRSDurumu.varsayilanStabilite && d[0].zorluk == 10)
        #expect(d[1].stabilite == Double(Zamanlayici.enUzunAralik) && d[1].zorluk == 1)
        #expect(d[2].stabilite == FSRSDurumu.varsayilanStabilite && d[2].zorluk == 1)
        #expect(d[3].stabilite == 12.5 && d[3].zorluk == 4.25)
        // Yazılan değer aynen geri okunur.
        let geri = try JSONDecoder().decode(FSRSDurumu.self, from: JSONEncoder().encode(d[3]))
        #expect(geri == d[3])
    }

    @Test func sonrakiGunSiniri() {
        #expect(Zamanlayici.sonrakiGunBaslangici(an(2026, 12, 11, 10), takvim: takvim) == an(2026, 12, 12, 4))
        #expect(Zamanlayici.sonrakiGunBaslangici(an(2026, 12, 11, 4, 0), takvim: takvim) == an(2026, 12, 12, 4))
        #expect(Zamanlayici.sonrakiGunBaslangici(an(2026, 12, 11, 3, 59), takvim: takvim) == an(2026, 12, 11, 4))
        #expect(Zamanlayici.sonrakiGunBaslangici(an(2026, 12, 10, 23), takvim: takvim) == an(2026, 12, 11, 4))
        // Ay ve yıl sonu.
        #expect(Zamanlayici.sonrakiGunBaslangici(an(2026, 12, 31, 20), takvim: takvim) == an(2027, 1, 1, 4))
    }

    @Test func sonrakiGunSiniriYazSaatiGunleri() {
        // Amsterdam: 29 Mart 2026 02:00 → 03:00 (bir saat yok), 25 Ekim 2026 03:00 → 02:00 (bir saat iki kez).
        let mart = Zamanlayici.sonrakiGunBaslangici(an(2026, 3, 28, 22), takvim: takvim)
        #expect(mart == an(2026, 3, 29, 4))
        #expect(mart.timeIntervalSince(an(2026, 3, 28, 22)) == 5 * 3600)
        let martGece = Zamanlayici.sonrakiGunBaslangici(an(2026, 3, 29, 1, 30), takvim: takvim)
        #expect(martGece.timeIntervalSince(an(2026, 3, 29, 1, 30)) == 1.5 * 3600)
        let ekim = Zamanlayici.sonrakiGunBaslangici(an(2026, 10, 24, 22), takvim: takvim)
        #expect(ekim == an(2026, 10, 25, 4))
        #expect(ekim.timeIntervalSince(an(2026, 10, 24, 22)) == 7 * 3600)
        let ekimGece = Zamanlayici.sonrakiGunBaslangici(an(2026, 10, 25, 1), takvim: takvim)
        #expect(ekimGece.timeIntervalSince(an(2026, 10, 25, 1)) == 4 * 3600)
    }

    @Test func sonrakiGunSiniriGunAnahtariniDegistirir() {
        // Geçiş haftalarında her 20 dakikada: sınır ileride, tam 04:00, ve gün anahtarı tam orada değişir.
        for bas in [an(2026, 3, 26, 0), an(2026, 10, 22, 0)] {
            for adim in 0..<(6 * 24 * 3) {
                let t = bas.addingTimeInterval(Double(adim) * 20 * 60)
                let s = Zamanlayici.sonrakiGunBaslangici(t, takvim: takvim)
                #expect(s > t)
                #expect(s.timeIntervalSince(t) <= 25 * 3600)
                #expect(takvim.component(.hour, from: s) == 4 && takvim.component(.minute, from: s) == 0)
                #expect(Zamanlayici.gun(s.addingTimeInterval(-1), takvim: takvim) == Zamanlayici.gun(t, takvim: takvim))
                #expect(Zamanlayici.gun(s, takvim: takvim) != Zamanlayici.gun(t, takvim: takvim))
            }
        }
    }

    @Test func siradaMiGunSiniriylaKarsilastirir() {
        let d = Zamanlayici.ilk(.unuttu, simdi: an(2026, 12, 11, 10), takvim: takvim)
        #expect(!Zamanlayici.siradaMi(d, simdi: an(2026, 12, 12, 3, 0), takvim: takvim))
        #expect(Zamanlayici.siradaMi(d, simdi: an(2026, 12, 12, 4, 0), takvim: takvim))
    }
}
