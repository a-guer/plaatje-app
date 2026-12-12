import Testing
import Foundation
@testable import PlaatjeCore

@Suite struct KararliOzetTests {
    @Test func ozetVektorleri() {
        #expect(kararliOzet("") == 0xcbf2_9ce4_8422_2325)
        #expect(kararliOzet("a") == 0xaf63_dc4c_8601_ec8c)
    }

    @Test func veriVeMetinAyni() {
        #expect(kararliOzet(Data("één".utf8)) == kararliOzet("één"))
        #expect(kararliOzet(Data()) == kararliOzet(""))
        #expect(ozetMetni(0xaf63dc4c8601ec8c) == "af63dc4c8601ec8c")
        #expect(ozetMetni(1) == "0000000000000001")
        #expect(ozetMetni(kararliOzet("a")) == "af63dc4c8601ec8c")
    }

    @Test func uretecSabit() {
        var a = SabitUretec(tohum: 42)
        var b = SabitUretec(tohum: 42)
        var c = SabitUretec(tohum: 43)
        let x = (0..<5).map { _ in a.next() }
        let y = (0..<5).map { _ in b.next() }
        let z = (0..<5).map { _ in c.next() }
        #expect(x == y)
        #expect(x != z)
    }
}
