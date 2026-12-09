#if os(macOS)
import Foundation
import Testing
@testable import Plaatje

@Suite struct SureSiniriTests {
    @Test func hizliIsSonucDoner() async {
        let r = await sureSinirli(milisaniye: 2000) { 6 * 7 }
        #expect(r == 42)
    }

    @Test func nilSonucZamanAsimindanAyrilir() async {
        // İş nil döndürdü (çözücü reddetti): dış Optional dolu, iç nil.
        let r: Int?? = await sureSinirli(milisaniye: 2000) { nil }
        #expect(r == .some(nil))
    }

    @Test func takilanIsBeklenmez() async {
        let saat = ContinuousClock()
        let basla = saat.now
        let r = await sureSinirli(milisaniye: 50) { () -> Int in
            Thread.sleep(forTimeInterval: 1.5)  // takılan çözücü
            return 1
        }
        #expect(r == nil)
        #expect(saat.now - basla < .milliseconds(1000))
    }

    @Test func takilanIsDigerleriniTutmaz() async {
        // Bir tur: biri takılı, üçü hızlı. Grup takılanı beklemeden biter.
        let saat = ContinuousClock()
        let basla = saat.now
        let sonuclar = await withTaskGroup(of: Int?.self) { grup in
            for i in 0..<4 {
                grup.addTask {
                    await sureSinirli(milisaniye: 100) { () -> Int in
                        if i == 0 { Thread.sleep(forTimeInterval: 2) }
                        return i
                    }
                }
            }
            var t: [Int?] = []
            for await r in grup { t.append(r) }
            return t
        }
        #expect(sonuclar.compactMap { $0 }.sorted() == [1, 2, 3])
        #expect(sonuclar.filter { $0 == nil }.count == 1)
        #expect(saat.now - basla < .milliseconds(1500))
    }

    @Test func sureIsBasladigindaBaslar() async {
        // Seri kuyruk önce 300 ms meşgul: iş sırada beklerken süre işlemez. Hızlı iş 200 ms
        // sınırla yine sonuç döndürür (süre kuyruğa girişte başlasaydı nil olurdu).
        let kuyruk = DispatchQueue(label: "test.seri")
        kuyruk.async { Thread.sleep(forTimeInterval: 0.3) }
        let r = await sureSinirli(milisaniye: 200, kuyruk: kuyruk) { 7 }
        #expect(r == 7)
    }
}
#endif
