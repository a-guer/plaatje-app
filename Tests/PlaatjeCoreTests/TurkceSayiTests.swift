import Testing
@testable import PlaatjeCore

@Suite struct TurkceSayiTests {
    @Test func binlikVeYuvarlama() {
        #expect(binlik(3200) == "3.200")
        #expect(binlik(20000) == "20.000")
        #expect(binlik(950) == "950")
        #expect(tahminGosterimi(3249) == 3200)
        #expect(tahminGosterimi(347) == 350)
        #expect(tahminGosterimi(42) == 42)
    }

    @Test func yuzdeEkleri() {
        let beklenen: [(Int, String)] = [
            (93, "'ünü"), (71, "'ini"), (88, "'ini"), (100, "'ünü"), (40, "'ını"), (60, "'ını"),
            (26, "'sını"), (50, "'sini"), (9, "'unu"), (30, "'unu"), (0, "'ını"),
        ]
        for (n, ek) in beklenen { #expect(yuzdeBelirtmeEki(n) == ek, "\(n)") }
    }
}
