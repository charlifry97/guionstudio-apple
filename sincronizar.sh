#!/usr/bin/env bash
# Copia el código web de GuionStudio (escritorio) a la versión para iPhone, iPad y Mac,
# le aplica los ajustes móviles y deja listo el proyecto de Xcode (web/ios/App).
# No escribe nada dentro de la carpeta del programa de escritorio.
# Funciona en Linux o en el Mac; compilar e instalar se hace en el Mac con Xcode.
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
ESCRITORIO="${ESCRITORIO:-$AQUI/../guionstudio}"
WEB="$AQUI/web"

[ -d "$ESCRITORIO/src" ] || { echo "No encuentro el programa de escritorio en $ESCRITORIO"; exit 1; }

echo "==> 1/5 Copiando el código web desde $ESCRITORIO"
rsync -a --delete "$ESCRITORIO/src/" "$WEB/src/"
rsync -a --delete "$ESCRITORIO/public/" "$WEB/public/"
cp "$ESCRITORIO/index.html" "$ESCRITORIO/tsconfig.json" "$ESCRITORIO/vite.config.ts" "$WEB/"

echo "==> 2/5 Aplicando los ajustes móviles"
if ! (cd "$WEB" && patch -p1 --forward --no-backup-if-mismatch -r - < "$AQUI/parches/movil.patch"); then
  echo
  echo "El parche móvil no encaja con el código nuevo del escritorio."
  echo "Copia de nuevo ../guionstudio-android/parches/android.patch a parches/movil.patch y vuelve a ejecutar."
  exit 1
fi
# Lo que en el código se activa «en Android» vale también en iOS (Carpeta madre en el
# dispositivo, exportar con Compartir, interfaz táctil). La sincronización LAN, que usa un
# módulo nativo solo de Android, muestra un aviso en iOS (isIOSApp en LanSyncDialog).
find "$WEB/src" \( -name '*.ts' -o -name '*.tsx' \) ! -path '*/lib/androidBridge.ts' -print0 |
  xargs -0 perl -pi -e 's/\bisAndroidApp\b/isMobileApp/g'

# web/src está en .gitignore (es una copia) y Tailwind no mira lo ignorado: se le indica
perl -0pi -e 's/\@import "tailwindcss";\n(?!\@source)/\@import "tailwindcss";\n\@source ".\/**\/*.{ts,tsx}";\n/' "$WEB/src/index.css"
grep -q '^@source' "$WEB/src/index.css" || { echo "No pude ajustar src/index.css"; exit 1; }

# Pantalla completa con márgenes seguros (notch, isla dinámica, barra de inicio):
# viewport-fit=cover, la clase gs-ios en cuanto carga la página y recursos/ios.css.
cp "$AQUI/recursos/ios.css" "$WEB/public/ios.css"
perl -0pi -e 's/initial-scale=1\.0"/initial-scale=1.0, viewport-fit=cover"/;
  s#</head>#    <script>if (window.Capacitor && window.Capacitor.getPlatform && window.Capacitor.getPlatform() === "ios") document.documentElement.classList.add("gs-ios");</script>\n    <link rel="stylesheet" href="./ios.css" />\n  </head>#' "$WEB/index.html"
grep -q 'viewport-fit=cover' "$WEB/index.html" && grep -q 'ios.css' "$WEB/index.html" || { echo "No pude ajustar index.html"; exit 1; }

echo "==> 3/5 Uniendo dependencias y versión de package.json"
node - "$ESCRITORIO/package.json" "$WEB/package.json" <<'EOF'
const fs = require('fs');
const [src, dst] = process.argv.slice(2);
const a = JSON.parse(fs.readFileSync(src, 'utf8'));
const b = JSON.parse(fs.readFileSync(dst, 'utf8'));
b.version = a.version;
b.scripts = { ...a.scripts, ...b.scripts };
for (const k of ['dependencies', 'devDependencies']) {
  const caps = Object.fromEntries(Object.entries(b[k] || {}).filter(([n]) => n.startsWith('@capacitor/')));
  b[k] = { ...(a[k] || {}), ...caps };
}
fs.writeFileSync(dst, JSON.stringify(b, null, 2) + '\n');
console.log('Versión', b.version);
EOF
VERSION="$(node -p "require('$WEB/package.json').version")"
BUILD="$(echo "$VERSION" | awk -F. '{print $1*10000 + $2*100 + $3}')"

echo "==> 4/5 Compilando la web"
cd "$WEB"
npm install --no-audit --no-fund
npm run build

echo "==> 5/5 Preparando el proyecto de Xcode"
[ -d "$WEB/ios" ] || npx cap add ios
npx cap sync ios
PBX="$WEB/ios/App/App.xcodeproj/project.pbxproj"
sed -i.bak -E "s/MARKETING_VERSION = [^;]+;/MARKETING_VERSION = $VERSION;/; s/CURRENT_PROJECT_VERSION = [^;]+;/CURRENT_PROJECT_VERSION = $BUILD;/" "$PBX" && rm -f "$PBX.bak"
node "$AQUI/ajustes-ios.js" "$WEB/ios/App/App" "$ESCRITORIO"

echo
echo "Listo: proyecto de Xcode en $WEB/ios/App (versión $VERSION, compilación $BUILD)."
echo "En el Mac: npx cap open ios  (o abre web/ios/App/App.xcodeproj) y pulsa ▶."
