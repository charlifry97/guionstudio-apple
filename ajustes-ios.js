// Ajustes del proyecto de Xcode que Capacitor no hace solo:
// - La carpeta Documentos de la app (donde vive Documentos/GuionStudio/<proyecto>/Carpeta madre)
//   aparece en la app Archivos de iPhone, iPad y Mac.
// - Nombre visible «GuionStudio» e icono de la app.
// Uso: node ajustes-ios.js <web/ios/App/App> <carpeta del escritorio>
const fs = require('fs');
const path = require('path');

const [appDir] = process.argv.slice(2);
const plist = path.join(appDir, 'Info.plist');
let xml = fs.readFileSync(plist, 'utf8');

/** Pone (o cambia) una clave del Info.plist */
function setKey(key, valueXml) {
  const re = new RegExp(`<key>${key}</key>\\s*<[^>]+?(?:/>|>[^<]*</[a-z]+>)`);
  if (re.test(xml)) xml = xml.replace(re, `<key>${key}</key>\n\t${valueXml}`);
  else xml = xml.replace(/<\/dict>\s*<\/plist>\s*$/, `\t<key>${key}</key>\n\t${valueXml}\n</dict>\n</plist>\n`);
}

setKey('CFBundleDisplayName', '<string>GuionStudio</string>');
setKey('UIFileSharingEnabled', '<true/>');
setKey('LSSupportsOpeningDocumentsInPlace', '<true/>');
// La app abre y guarda sus propios archivos; no usa la red salvo la página local
setKey('ITSAppUsesNonExemptEncryption', '<false/>');
fs.writeFileSync(plist, xml);

// Icono: Capacitor usa un único PNG de 1024 px
const iconSet = path.join(appDir, 'Assets.xcassets', 'AppIcon.appiconset');
const icon = path.join(__dirname, 'recursos', 'AppIcon-1024.png');
if (fs.existsSync(iconSet) && fs.existsSync(icon)) {
  const contents = JSON.parse(fs.readFileSync(path.join(iconSet, 'Contents.json'), 'utf8'));
  const name = contents.images?.find((i) => i.filename)?.filename ?? 'AppIcon-512@2x.png';
  fs.copyFileSync(icon, path.join(iconSet, name));
}
// Pantalla de arranque: el icono sobre el color del papel, en lugar del logo de Capacitor
const splashSet = path.join(appDir, 'Assets.xcassets', 'Splash.imageset');
const splash = path.join(__dirname, 'recursos', 'Splash-2732.png');
if (fs.existsSync(splashSet) && fs.existsSync(splash)) {
  for (const f of fs.readdirSync(splashSet)) if (f.endsWith('.png')) fs.copyFileSync(splash, path.join(splashSet, f));
}

// Mac con Apple Silicon: la app de iPad se puede instalar y abrir en el Mac
// («Designed for iPad»). Ahí lleva la interfaz de PC (src/lib/device.ts).
const pbx = path.join(appDir, '..', 'App.xcodeproj', 'project.pbxproj');
if (fs.existsSync(pbx)) {
  let proj = fs.readFileSync(pbx, 'utf8');
  if (!proj.includes('SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD')) {
    proj = proj.replace(
      /(\n(\t+)TARGETED_DEVICE_FAMILY = "1,2";)/g,
      '$1\n$2SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = YES;',
    );
    fs.writeFileSync(pbx, proj);
  }
}
console.log('Ajustes de iOS aplicados (Archivos, nombre, icono y Mac)');
