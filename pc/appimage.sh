#!/bin/sh
# Empaqueta dist/MiMusica como AppImage.
set -e
rm -rf AppDir && mkdir -p AppDir/usr/bin
cp dist/MiMusica AppDir/usr/bin/
cp ipod/res/Icon@2x.png AppDir/mimusica.png
printf '[Desktop Entry]\nType=Application\nName=Mi Musica\nExec=MiMusica\nIcon=mimusica\nCategories=AudioVideo;\n' > AppDir/mimusica.desktop
printf '#!/bin/sh\nexec "$(dirname "$(readlink -f "$0")")/usr/bin/MiMusica" "$@"\n' > AppDir/AppRun
chmod +x AppDir/AppRun
curl -fsSL -o appimagetool https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage
chmod +x appimagetool
ARCH=x86_64 ./appimagetool --appimage-extract-and-run AppDir MiMusica-x86_64.AppImage
