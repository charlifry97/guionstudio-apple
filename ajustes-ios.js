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
// Sincronización LAN: iOS pide permiso para buscar el PC en la red local, y el servidor
// del PC habla HTTP sin cifrar (solo en la red local, con código de emparejamiento)
setKey(
  'NSLocalNetworkUsageDescription',
  '<string>GuionStudio busca tu PC en la red local para sincronizar la Carpeta madre y para colaborar por wifi.</string>'
);
if (!xml.includes('<key>NSAppTransportSecurity</key>')) {
  xml = xml.replace(
    /<\/dict>\s*<\/plist>\s*$/,
    '\t<key>NSAppTransportSecurity</key>\n\t<dict>\n\t\t<key>NSAllowsArbitraryLoads</key>\n\t\t<true/>\n\t</dict>\n</dict>\n</plist>\n'
  );
}
fs.writeFileSync(plist, xml);

// Módulos nativos propios, como los de Android: GsLan (Sincronización LAN y miniaturas de Medias) y GsGoogle (Entrar con Google).
// El orden fija los identificadores del proyecto de Xcode: los nuevos van al final
const swiftFiles = ['GsLanPlugin.swift', 'MainViewController.swift', 'GsGooglePlugin.swift'];
for (const f of swiftFiles) fs.copyFileSync(path.join(__dirname, 'recursos', 'ios', f), path.join(appDir, f));
// La app arranca con MainViewController, que registra el módulo
const scene = path.join(appDir, 'SceneDelegate.swift');
if (fs.existsSync(scene)) {
  fs.writeFileSync(scene, fs.readFileSync(scene, 'utf8').replace(/rootViewController = CAPBridgeViewController\(\)/, 'rootViewController = MainViewController()'));
}
const board = path.join(appDir, 'Base.lproj', 'Main.storyboard');
if (fs.existsSync(board)) {
  fs.writeFileSync(
    board,
    fs.readFileSync(board, 'utf8').replace('customClass="CAPBridgeViewController" customModule="Capacitor"', 'customClass="MainViewController" customModule="App" customModuleProvider="target"')
  );
}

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
  // Los archivos Swift del módulo propio, en el grupo App y en la fase de compilación
  swiftFiles.forEach((f, i) => {
    if (proj.includes(`/* ${f} */`)) return;
    const ref = `6A5C0DE0${String(i * 2).padStart(16, '0')}`;
    const build = `6A5C0DE0${String(i * 2 + 1).padStart(16, '0')}`;
    proj = proj
      .replace(
        '/* Begin PBXBuildFile section */\n',
        `/* Begin PBXBuildFile section */\n\t\t${build} /* ${f} in Sources */ = {isa = PBXBuildFile; fileRef = ${ref} /* ${f} */; };\n`
      )
      .replace(
        '/* Begin PBXFileReference section */\n',
        `/* Begin PBXFileReference section */\n\t\t${ref} /* ${f} */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ${f}; sourceTree = "<group>"; };\n`
      )
      .replace(/(\n(\t+)[0-9A-F]{24} \/\* AppDelegate\.swift \*\/,)/, `$1\n$2${ref} /* ${f} */,`)
      .replace(/(\n(\t+)[0-9A-F]{24} \/\* AppDelegate\.swift in Sources \*\/,)/, `$1\n$2${build} /* ${f} in Sources */,`);
  });
  if (!proj.includes('SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD')) {
    proj = proj.replace(
      /(\n(\t+)TARGETED_DEVICE_FAMILY = "1,2";)/g,
      '$1\n$2SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = YES;',
    );
  }
  fs.writeFileSync(pbx, proj);
}
console.log('Ajustes de iOS aplicados (Archivos, nombre, icono, red local, módulos GsLan y GsGoogle, y Mac)');
