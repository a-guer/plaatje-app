// Uygulama simgesini sistemin gördüğü gibi (Assets.car / .icns; NSWorkspace) 128, 64 ve 32 pikselde
// PNG'ye yazar: Dock ve Finder boyutlarında temiz mi diye bakmak için (CI ekran görüntüleriyle).
// Kullanım: swift scripts/simge-onizle.swift <Plaatje.app> <çıktı klasörü>
import AppKit

let argumanlar = CommandLine.arguments
guard argumanlar.count == 3 else {
    FileHandle.standardError.write(Data("kullanım: simge-onizle.swift <uygulama.app> <klasör>\n".utf8))
    exit(2)
}
let simge = NSWorkspace.shared.icon(forFile: argumanlar[1])
let klasor = URL(fileURLWithPath: argumanlar[2], isDirectory: true)
try FileManager.default.createDirectory(at: klasor, withIntermediateDirectories: true)
for piksel in [128, 64, 32] {
    guard let temsil = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: piksel, pixelsHigh: piksel, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }
    temsil.size = NSSize(width: piksel, height: piksel)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: temsil)
    simge.draw(in: NSRect(x: 0, y: 0, width: piksel, height: piksel), from: .zero, operation: .copy, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    guard let png = temsil.representation(using: .png, properties: [:]) else { exit(1) }
    try png.write(to: klasor.appendingPathComponent("simge-\(piksel).png"))
    print("simge-\(piksel).png")
}
