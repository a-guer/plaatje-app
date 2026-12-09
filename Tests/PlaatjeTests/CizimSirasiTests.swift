#if os(macOS)
import Testing
@testable import Plaatje

@Suite struct CizimSirasiTests {
    @Test func enSonIstenenOnceAlinir() {
        var s = CizimSirasi<String>()
        let r1 = s.iste("a")
        #expect(r1)
        let r2 = s.iste("b")
        #expect(r2)
        let r3 = s.iste("c")
        #expect(r3)
        let r4 = s.al(enFazla: 2)
        #expect(r4 == ["c", "b"])
        let r5 = s.al(enFazla: 5)
        #expect(r5 == ["a"])
        let r19 = s.al(enFazla: 5)
        #expect(r19.isEmpty)
    }

    @Test func yenidenIstekOneAlir() {
        var s = CizimSirasi<String>()
        _ = s.iste("a"); _ = s.iste("b"); _ = s.iste("c")
        // "a" yeniden görünür oldu: en öne geçer, yeni iş açılmaz.
        let r6 = s.iste("a")
        #expect(!r6)
        let r7 = s.al(enFazla: 3)
        #expect(r7 == ["a", "c", "b"])
    }

    @Test func vazgecenTekIstekSiradanCikar() {
        var s = CizimSirasi<String>()
        _ = s.iste("a"); _ = s.iste("b")
        let r8 = s.vazgec("a")
        #expect(r8)
        let r9 = s.al(enFazla: 5)
        #expect(r9 == ["b"])
    }

    @Test func baskaIsteyenVarsaSiradaKalir() {
        var s = CizimSirasi<String>()
        _ = s.iste("a"); _ = s.iste("a")
        #expect(s.bekleyen("a") == 2)
        let r10 = s.vazgec("a")
        #expect(!r10)
        #expect(s.bekleyen("a") == 1)
        let r11 = s.al(enFazla: 5)
        #expect(r11 == ["a"])
    }

    @Test func surenIsVazgecilinceSilinmez() {
        var s = CizimSirasi<String>()
        _ = s.iste("a")
        let r12 = s.al(enFazla: 1)
        #expect(r12 == ["a"])
        let r13 = s.vazgec("a")
        #expect(!r13)
        #expect(!s.bos)
        // Süren işe yeni istek yeni iş açmaz.
        let r14 = s.iste("a")
        #expect(!r14)
        s.bitti("a")
        #expect(s.bos)
        #expect(s.bekleyen("a") == 0)
    }

    @Test func uygunlukSuzgeci() {
        var s = CizimSirasi<String>()
        _ = s.iste("a-44"); _ = s.iste("b-64"); _ = s.iste("c-44")
        // Aynı boyuttakiler bir tabakada çizilir: süzgeç sırayı bozmadan seçer.
        let r15 = s.al(enFazla: 5) { $0.hasSuffix("-44") }
        #expect(r15 == ["c-44", "a-44"])
        let r16 = s.al(enFazla: 5)
        #expect(r16 == ["b-64"])
    }

    @Test func yenidenDenemeOneKonur() {
        var s = CizimSirasi<String>()
        _ = s.iste("a"); _ = s.iste("b")
        let r17 = s.al(enFazla: 1)
        #expect(r17 == ["b"])
        s.yenidenSirala("b")
        #expect(s.bekleyen("b") == 1)
        let r18 = s.al(enFazla: 5)
        #expect(r18 == ["b", "a"])
    }

    @Test func bosluk() {
        var s = CizimSirasi<Int>()
        #expect(s.bos)
        _ = s.iste(1)
        #expect(!s.bos)
        _ = s.vazgec(1)
        #expect(s.bos)
    }
}
#endif
