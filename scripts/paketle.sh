#!/usr/bin/env bash
# Plaatje.app ve Plaatje-<sürüm>.dmg üretir (yalnız macOS 26; CI'da macos-26 makinesi).
# Sürüm depo kökündeki VERSION dosyasından gelir (scripts/surum.sh); başka yerde yazılmaz.
# Kullanım: scripts/paketle.sh      Çıktı: paket/Plaatje.app, paket/Plaatje-<sürüm>.dmg
set -euo pipefail

KOK="$(cd "$(dirname "$0")/.." && pwd)"
cd "$KOK"
SURUM="$(scripts/surum.sh)"
echo "Sürüm: $SURUM"

CIKTI="$KOK/paket"
APP="$CIKTI/Plaatje.app"
rm -rf "$CIKTI"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Simge PNG'leri depoda hazır (scripts/simge-uret.sh): CI'da Homebrew/librsvg gerekmez.
# SVG değişip PNG'ler yenilenmediyse burada durur.
shasum -a 256 -c --quiet paket-simge/kaynak.sha256 \
  || { echo "Simge PNG'leri bayat: scripts/simge-uret.sh çalıştır ve commit'le" >&2; exit 1; }

# 1. Derle: evrensel ikili (Apple Silicon + Intel). CI hangi mimaride çalışırsa
#    çalışsın dmg her iki Mac'te de yerel çalışır. Kaynak paketi yerel derlemeden alınır.
for ARCH in arm64 x86_64; do
  swift build -c release --product Plaatje --arch "$ARCH"
done
BIN="$(swift build -c release --show-bin-path)"
lipo -create \
  "$(swift build -c release --arch arm64 --show-bin-path)/Plaatje" \
  "$(swift build -c release --arch x86_64 --show-bin-path)/Plaatje" \
  -output "$APP/Contents/MacOS/Plaatje"
lipo -info "$APP/Contents/MacOS/Plaatje"

# 2. Paket kaynakları: yazı tipleri ve OFL lisansları (SwiftPM kaynak paketinden)
FONTS="$(find "$BIN/Plaatje_Plaatje.bundle" -type d -name Fonts | head -n 1)"
[ -n "$FONTS" ] || { echo "Fonts klasörü kaynak paketinde bulunamadı" >&2; exit 1; }
cp -R "$FONTS" "$APP/Contents/Resources/Fonts"

# 2b. Örnek kitaplığın çizimleri ve örnek hikâyenin dört karesi (panel1-4.svg; --ornek, ağsız deneme):
#     docs/tasarim/ornek-svg -> Resources/Ornek. Kareler eksikse örnek hikâye kurulamaz: paket durur.
mkdir -p "$APP/Contents/Resources/Ornek"
cp docs/tasarim/ornek-svg/*.svg "$APP/Contents/Resources/Ornek/"
for N in 1 2 3 4; do
  [ -s "$APP/Contents/Resources/Ornek/panel$N.svg" ] || { echo "Örnek hikâye karesi yok: panel$N.svg" >&2; exit 1; }
done
echo "Örnek çizimler: $(ls "$APP/Contents/Resources/Ornek" | wc -l | tr -d ' ')"

# 2c. Sıklık listesi (CC BY-SA 4.0) ve lisansı: veri/siklik -> Resources/Siklik. Yoksa ya da boşsa durur.
for D in nl-siklik.txt LISANS.md; do
  [ -s "veri/siklik/$D" ] || { echo "veri/siklik/$D yok ya da boş" >&2; exit 1; }
done
mkdir -p "$APP/Contents/Resources/Siklik"
cp veri/siklik/nl-siklik.txt veri/siklik/LISANS.md "$APP/Contents/Resources/Siklik/"
echo "Sıklık listesi: $(grep -vc '^#' "$APP/Contents/Resources/Siklik/nl-siklik.txt") kelime"

# 3. Simge: SVG -> iconset -> icns
ICONSET="$CIKTI/AppIcon.iconset"
mkdir -p "$ICONSET"
cp paket-simge/iconset/*.png "$ICONSET/"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

# 3b. macOS 26 simgesi: aynı çizimden Icon Composer paketi (AppIcon.icon) -> actool -> Assets.car.
#     Sistem maskeyi, cam kenarı ve gölgeyi kendisi ekler. actool reddederse yalnız .icns kalır.
KATMAN="Sources/Plaatje/Resources/SimgeKatmanlari"
ICON="$CIKTI/AppIcon.icon"
CAR="$CIKTI/car"
mkdir -p "$ICON/Assets" "$CAR"
cp "$KATMAN/icon.json" "$ICON/icon.json"
cp paket-simge/katman/kagit.png paket-simge/katman/resim.png paket-simge/katman/harf.png "$ICON/Assets/"
SIMGE_ADI_SATIRI=""
if xcrun actool "$ICON" --compile "$CAR" \
     --output-format human-readable-text --notices --warnings --errors \
     --output-partial-info-plist "$CAR/kismi-info.plist" \
     --app-icon AppIcon --include-all-app-icons \
     --enable-on-demand-resources NO --development-region tr \
     --target-device mac --platform macosx --minimum-deployment-target 26.0 \
   && [ -f "$CAR/Assets.car" ]; then
  cp "$CAR/Assets.car" "$APP/Contents/Resources/Assets.car"
  SIMGE_ADI_SATIRI="<key>CFBundleIconName</key><string>AppIcon</string>"
  echo "actool: Assets.car hazır"
  ls -la "$CAR"
  cat "$CAR/kismi-info.plist" || true
  xcrun assetutil --info "$CAR/Assets.car" | head -n 40 || true
else
  echo "::warning::actool AppIcon.icon derleyemedi; yalnız AppIcon.icns kullanılıyor"
fi
rm -rf "$ICON" "$CAR"

# 4. Info.plist
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleIdentifier</key>
	<string>app.plaatje.mac</string>
	<key>CFBundleName</key>
	<string>Plaatje</string>
	<key>CFBundleDisplayName</key>
	<string>Plaatje</string>
	<key>CFBundleExecutable</key>
	<string>Plaatje</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${SURUM}</string>
	<key>CFBundleVersion</key>
	<string>${GITHUB_RUN_NUMBER:-1}</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	${SIMGE_ADI_SATIRI}
	<key>CFBundleDevelopmentRegion</key>
	<string>tr</string>
	<key>CFBundleLocalizations</key>
	<array>
		<string>tr</string>
	</array>
	<key>LSMinimumSystemVersion</key>
	<string>26.0</string>
	<key>LSApplicationCategoryType</key>
	<string>public.app-category.education</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
	<!-- Yedek dosyası (.plaatje): sürümlü JSON (K2); Veri sekmesinin kaydetme ve açma panelleri bu türü kullanır. -->
	<key>UTExportedTypeDeclarations</key>
	<array>
		<dict>
			<key>UTTypeIdentifier</key>
			<string>app.plaatje.yedek</string>
			<key>UTTypeConformsTo</key>
			<array>
				<string>public.json</string>
			</array>
			<key>UTTypeDescription</key>
			<string>Plaatje yedeği</string>
			<key>UTTypeTagSpecification</key>
			<dict>
				<key>public.filename-extension</key>
				<array>
					<string>plaatje</string>
				</array>
			</dict>
		</dict>
	</array>
	<key>NSAppTransportSecurity</key>
	<dict>
		<!--
		CLIProxy kullanıcının tailnet'inde düz HTTP ile çalışır (ör. http://100.64.0.10:8318).
		Apple belgesine göre NSAllowsLocalNetworking, ATS'nin nitelenmemiş adlara, .local adlarına ve
		IPv4/IPv6 IP adreslerine bağlantıya izin vermesini sağlar; NSAllowsArbitraryLoads gerekmez.
		Uygulamanın ağ trafiği: CLIProxy (tailnet içi IP adresi; NSAllowsLocalNetworking) ve Kitaplık'taki
		web içe alma. Web içe alma yalnız https kullanır: http:// bağlantıları önce https olarak denenir,
		olmazsa sakin bir not çıkar (R3-43). ATS gevşetilmez (NSAllowsArbitraryLoads yok).
		WKWebView temizlenmiş SVG'yi nil baseURL ile yükler.
		-->
		<key>NSAllowsLocalNetworking</key>
		<true/>
		<!-- macOS 14+ IP aralığı istisnası: Tailscale adresleri (100.64.0.0/10) için ek güvence. -->
		<key>NSExceptionDomains</key>
		<dict>
			<key>100.64.0.0/10</key>
			<dict>
				<key>NSExceptionAllowsInsecureHTTPLoads</key>
				<true/>
			</dict>
		</dict>
	</dict>
</dict>
</plist>
PLIST
plutil -lint "$APP/Contents/Info.plist"
PLIST_SURUM="$(plutil -extract CFBundleShortVersionString raw -o - "$APP/Contents/Info.plist")"
[ "$PLIST_SURUM" = "$SURUM" ] || { echo "CFBundleShortVersionString '$PLIST_SURUM' ≠ VERSION '$SURUM'" >&2; exit 1; }
echo "CFBundleShortVersionString: $PLIST_SURUM"

# 5. İmza (ad hoc) ve doğrulama
codesign --force --deep -s - "$APP"
codesign --verify --deep --strict "$APP"

# 6. DMG: uygulama ve Applications kısayolu
SAHNE="$CIKTI/dmg"
mkdir -p "$SAHNE"
cp -R "$APP" "$SAHNE/"
ln -s /Applications "$SAHNE/Applications"
hdiutil create -volname Plaatje -srcfolder "$SAHNE" -ov -format UDZO "$CIKTI/Plaatje-${SURUM}.dmg"
rm -rf "$SAHNE"

echo "Hazır: $APP"
echo "Hazır: $CIKTI/Plaatje-${SURUM}.dmg"
