import Testing
@testable import PlaatjeCore

/// Kitaplık ızgarası (R3-32): `GridItem(.adaptive(minimum: 270), spacing: 18)`'in sütun sayısı ve
/// "Asıl / Kolay" seçim satırının yalnız seçimli kart bulunan satırlarda ayrılması.
@Suite struct IzgaraTests {
    @Test func sutunSayisiUyarlanabilirIzgaraylaAyni() {
        func s(_ g: Double) -> Int { izgaraSutunSayisi(genislik: g, enAz: 270, aralik: 18) }
        // Ölçülmemiş ya da geçersiz genişlikte tek sütun.
        #expect(s(0) == 1)
        #expect(s(-5) == 1)
        #expect(s(.nan) == 1)
        #expect(s(.infinity) == 1)
        #expect(s(200) == 1)
        // n sütun: n·270 + (n−1)·18 genişlikten itibaren.
        #expect(s(557) == 1)
        #expect(s(558) == 2)
        #expect(s(845.9) == 2)
        #expect(s(846) == 3)
        #expect(s(1134) == 4)
        #expect(izgaraSutunSayisi(genislik: 600, enAz: 0, aralik: 18) == 1)
    }

    @Test func secimYeriSatirBasinaAyrilir() {
        // Hiç seçim yok: hiçbir kart yer ayırmaz (Plan 2'deki gibi).
        #expect(secimYeriAyrilir([false, false, false, false], sutun: 2) == [false, false, false, false])
        #expect(secimYeriAyrilir([], sutun: 3) == [])
        // Seçimli kartın satırındaki bütün kartlar ayırır; öbür satırlar ayırmaz.
        #expect(secimYeriAyrilir([false, true, false, false, false], sutun: 2) == [true, true, false, false, false])
        #expect(secimYeriAyrilir([false, false, false, false, true], sutun: 3) == [false, false, false, true, true])
        #expect(secimYeriAyrilir([true, false, false, false, false, false, false], sutun: 3)
                == [true, true, true, false, false, false, false])
        // Tek sütunda her kart kendi satırıdır.
        #expect(secimYeriAyrilir([false, true, false], sutun: 1) == [false, true, false])
        #expect(secimYeriAyrilir([false, true, false], sutun: 0) == [false, true, false])
        // Sütun sayısı kart sayısından büyük: tek satır.
        #expect(secimYeriAyrilir([false, true], sutun: 4) == [true, true])
    }
}
