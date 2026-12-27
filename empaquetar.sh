#!/usr/bin/env bash
# Crea GuionStudio-Apple-<versión>-Xcode.zip: el proyecto de Xcode ya preparado, con la web
# compilada y los complementos nativos que usa. Quien lo descarga solo necesita un Mac con
# Xcode: descomprimir, abrir App.xcodeproj y pulsar ▶ (sin Node ni el código del escritorio).
# Ejecuta antes ./sincronizar.sh.
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
WEB="$AQUI/web"
VERSION="$(node -p "require('$WEB/package.json').version")"
[ -d "$WEB/ios/App/App/public" ] || { echo "Falta la web compilada: ejecuta ./sincronizar.sh"; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
DEST="$TMP/GuionStudio-Apple-$VERSION"
mkdir -p "$DEST/web/node_modules/@capacitor"

rsync -a --exclude build --exclude DerivedData --exclude xcuserdata --exclude Pods \
  "$WEB/ios" "$DEST/web/"
for plugin in filesystem share; do
  rsync -a --exclude '*.md' "$WEB/node_modules/@capacitor/$plugin" "$DEST/web/node_modules/@capacitor/"
done
cp "$WEB/package.json" "$WEB/capacitor.config.json" "$DEST/web/"
cp "$AQUI/COPYING" "$DEST/"

cat > "$DEST/LEEME.txt" <<EOF
GuionStudio $VERSION para iPhone, iPad y Mac — proyecto de Xcode listo

Necesitas un Mac con Xcode (gratis en la App Store) y tu cuenta de Apple.

1. Abre web/ios/App/App.xcodeproj con Xcode (la primera vez descarga sus paquetes).
2. Proyecto «App» › Signing & Capabilities › Team: elige tu cuenta de Apple.
   Si dice que el identificador ya está en uso, cámbialo (p. ej. com.tunombre.guionstudio).
3. Elige el destino arriba y pulsa ▶:
   - Tu iPhone o iPad conectado con el cable (la primera vez, en el iPhone: Ajustes ›
     General › VPN y gestión de dispositivos › Confiar, y activa el Modo de desarrollador).
   - «My Mac (Designed for iPad)» en un Mac con chip de Apple (M1 o posterior): en el Mac
     GuionStudio se ve con la interfaz de PC.
   - Un simulador de iPhone o iPad.

Con la cuenta gratuita la app caduca a los 7 días: vuelve a pulsar ▶ en Xcode.
Tus proyectos: app Archivos › En mi iPhone › GuionStudio.
Más información: https://github.com/charlifry97/guionstudio-apple
EOF

OUT="$AQUI/GuionStudio-Apple-$VERSION-Xcode.zip"
rm -f "$OUT"
(cd "$TMP" && zip -qr -X "$OUT" "GuionStudio-Apple-$VERSION")
echo "Listo: $OUT ($(du -h "$OUT" | cut -f1))"
