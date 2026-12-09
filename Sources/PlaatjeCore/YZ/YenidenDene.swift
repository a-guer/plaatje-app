import Foundation

/// Gönderip ayrıştırır; yalnız `.bicim` hatasında bir kez yeniden dener.
/// Diğer `YZHatasi` değerleri ve iptal olduğu gibi yayılır; bilinmeyen hatalar `.bicim` olur.
func bicimdeBirKezDene<T>(
    gonderici: MesajGonderici, istek: MesajIstegi,
    ayristir: (String) throws(YZHatasi) -> T
) async throws -> T {
    var deneme = 0
    while true {
        deneme += 1
        do {
            let yanit = try await gonderici.gonder(istek)
            return try ayristir(yanit.metin)
        } catch let h as YZHatasi {
            if h == .bicim, deneme < 2 { continue }
            throw h
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw YZHatasi.bicim
        }
    }
}
