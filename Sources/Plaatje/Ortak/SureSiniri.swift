#if os(macOS)
import Dispatch
import Foundation

/// Kesilemeyen eşzamanlı bir işi süre sınırıyla çalıştırır: süre dolarsa nil döner ve iş
/// beklenmez (GCD'de kendi başına biter, sonucu atılır). İş işbirlikçi havuzda değil GCD'de
/// koşar; takılan bir çözücü Swift eşzamanlılık iş parçacıklarını tutmaz, onu bekleyen
/// TaskGroup da takılmaz.
///
/// Süre işin kendisi başladığında başlar (kuyrukta bekleme sayılmaz): kalabalık bir turda sırada
/// bekleyen hızlı bir iş zaman aşımına düşmez.
///
/// Yerel SVG çözümü (CoreSVG) için: çözücünün zaman aşımı ya da iptali yoktur.
func sureSinirli<T: Sendable>(milisaniye: Int, oncelik: DispatchQoS.QoSClass = .userInitiated,
                              kuyruk: DispatchQueue? = nil,
                              _ calis: @escaping @Sendable () -> T) async -> T? {
    await withCheckedContinuation { (devam: CheckedContinuation<T?, Never>) in
        let tek = KilitliTekSefer(devam)
        (kuyruk ?? DispatchQueue.global(qos: oncelik)).async {
            // Saat burada kurulur; süre dolum işi ayrı (eşzamanlı) kuyrukta koşar.
            DispatchQueue.global(qos: oncelik).asyncAfter(deadline: .now() + .milliseconds(milisaniye)) {
                tek.bitir(nil)
            }
            tek.bitir(calis())
        }
    }
}

/// Devamı en çok bir kez sürdürür; iki iş parçacığından yarışarak çağrılabilir.
private final class KilitliTekSefer<T: Sendable>: @unchecked Sendable {
    private let kilit = NSLock()
    private var devam: CheckedContinuation<T?, Never>?

    init(_ devam: CheckedContinuation<T?, Never>) { self.devam = devam }

    func bitir(_ deger: T?) {
        kilit.lock()
        let d = devam
        devam = nil
        kilit.unlock()
        d?.resume(returning: deger)
    }
}
#endif
