#!/bin/sh
# Compila la app para iOS 6 (armv7) desde Linux: genera out/MiMusica.deb y out/MiMusica.ipa
set -e
cd "$(dirname "$0")"
mkdir -p .tools out
curl -fsSL -o .tools/tc.tar.xz https://github.com/L1ghtmann/llvm-project/releases/latest/download/iOSToolchain-x86_64.tar.xz
tar -C .tools -xf .tools/tc.tar.xz
[ -d .tools/sdks ] || git clone -q --depth 1 --filter=blob:none --sparse https://github.com/theos/sdks .tools/sdks
git -C .tools/sdks sparse-checkout set iPhoneOS9.3.sdk

# A este SDK le falta una librería que libSystem menciona: se agrega una vacía
# para que el enlazador no se corte. La app no usa nada de ella.
printf '%s\n' '---' 'archs: [ armv7, armv7s, arm64 ]' 'platform: ios' \
  'install-name: /usr/lib/system/liblaunch.dylib' 'current-version: 1' \
  'compatibility-version: 1' '...' > .tools/sdks/iPhoneOS9.3.sdk/usr/lib/system/liblaunch.tbd
BIN="$PWD/.tools/linux/iphone/bin"

APP=out/Payload/MiMusica.app
rm -rf out/Payload out/deb && mkdir -p "$APP"
SDK="$PWD/.tools/sdks/iPhoneOS9.3.sdk"
TARGET=armv7-apple-ios6.0

# Compilar y enlazar por separado: si se enlaza con -fobjc-arc, clang pide
# libarclite, que este compilador no trae y que iOS 6 no necesita para esta app.
rm -rf out/obj && mkdir -p out/obj
for f in *.m; do
  "$BIN/clang" -target $TARGET -isysroot "$SDK" -fobjc-arc -Os -Wall \
    -Wunguarded-availability -Werror=unguarded-availability -Wno-deprecated-declarations \
    -c "$f" -o "out/obj/${f%.m}.o"
done
"$BIN/clang" -target $TARGET -isysroot "$SDK" out/obj/*.o -lobjc \
  -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore \
  -framework AVFoundation -framework MediaPlayer -o "$APP/MiMusica"
cp Info.plist res/*.png "$APP/"
"$BIN/ldid" -S "$APP/MiMusica"

(cd out && rm -f MiMusica.ipa && zip -qr MiMusica.ipa Payload)

mkdir -p out/deb/DEBIAN out/deb/Applications
cp -r "$APP" out/deb/Applications/
printf 'Package: com.santi.mimusica\nName: Mi Musica\nVersion: 1.0\nArchitecture: iphoneos-arm\nMaintainer: Santi\nSection: Multimedia\nDescription: Reproductor de musica\n' > out/deb/DEBIAN/control
dpkg-deb --root-owner-group -Zgzip -b out/deb out/MiMusica.deb
