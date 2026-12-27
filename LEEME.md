# GuionStudio para iPhone, iPad y Mac

Esta carpeta convierte el programa de escritorio (`../guionstudio`) en una app de Apple con
[Capacitor](https://capacitorjs.com). El código del editor es el mismo; aquí solo están los
ajustes para iOS y el proyecto de Xcode.

## Qué hace falta

- Un **Mac** con **Xcode** (gratis en la App Store). Xcode solo existe para macOS: compilar e
  instalar no se puede hacer desde Linux.
- Una **cuenta de Apple** (la normal, gratuita) para firmar la app e instalarla en tu propio
  iPhone o iPad. Con la cuenta gratuita la app caduca a los 7 días y hay que volver a pulsar ▶
  en Xcode; con el programa de desarrolladores de Apple (de pago) dura un año y se puede
  publicar en la App Store o TestFlight.
- **Node.js** 20 o más reciente en el Mac (`brew install node`).

## Forma rápida: proyecto ya preparado

En [Releases](https://github.com/charlifry97/guionstudio-apple/releases/latest) descarga
`GuionStudio-Apple-<versión>-Xcode.zip`, descomprímelo en el Mac y abre
`web/ios/App/App.xcodeproj`. No hace falta Node ni nada más: sigue en
«Instalar en el iPhone o iPad» (paso 2).

## Preparar el proyecto desde el código

Necesita el programa de escritorio al lado, en `../guionstudio`:

```bash
git clone https://github.com/charlifry97/GuionStudio.git guionstudio
git clone https://github.com/charlifry97/guionstudio-apple.git
cd guionstudio-apple
```

Después, desde esta carpeta (en Linux o en el Mac):

```bash
./sincronizar.sh
```

Copia el código del escritorio, le aplica los ajustes móviles (`parches/movil.patch`, el mismo
que usa Android), compila la web y deja listo el proyecto de Xcode en `web/ios/App` con la
versión del `package.json` del escritorio. Repítelo cada vez que cambie el programa de
escritorio.

## Instalar en el iPhone o iPad

1. En el Mac: `cd web && npx cap open ios` (o abre `web/ios/App/App.xcodeproj`).
2. En Xcode, elige el proyecto **App** › pestaña **Signing & Capabilities** › **Team**: tu cuenta
   de Apple (añádela en Xcode › Settings › Accounts si no aparece). Si avisa de que el
   identificador `com.carlos.guionstudio` ya está en uso, cámbialo por otro (por ejemplo
   `com.tunombre.guionstudio`).
3. Conecta el iPhone con el cable, desbloquéalo y elige **Confiar**. Elígelo arriba en Xcode,
   como destino.
4. Pulsa **▶**. La primera vez, en el iPhone: Ajustes › General › VPN y gestión de dispositivos ›
   tu cuenta › **Confiar**. En iOS 16 o más reciente activa también Ajustes › Privacidad y
   seguridad › **Modo de desarrollador**.

También puedes probarla sin dispositivo en el **simulador** de iPhone o iPad que trae Xcode.

## Usarla en el Mac

Lo más sencillo es la versión de escritorio para Mac: el `.dmg` de
[GuionStudio](https://github.com/charlifry97/GuionStudio/releases/latest), que se instala sin Xcode.
Si prefieres esta app de iPad en el Mac:

Hay dos maneras; la primera no necesita cambiar nada:

- **App de iPad en un Mac con Apple Silicon (M1 o posterior)** — recomendada. El proyecto ya lo
  permite (`SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD`). En Xcode elige como destino
  **My Mac (Designed for iPad)** y pulsa ▶. En el Mac, sin pantalla táctil, GuionStudio usa la
  misma interfaz que en el PC.
- **Mac Catalyst** (también para Mac con Intel): en Xcode, proyecto **App** › **General** ›
  **Supported Destinations** › **+** › **Mac (Mac Catalyst)**. No está probado: si algún
  complemento de Capacitor no compila con Catalyst, usa la primera opción.

## Dónde están los archivos

Todo se guarda en la carpeta Documentos de la app:

- iPhone / iPad: app **Archivos** › **En mi iPhone** (o En mi iPad) › **GuionStudio** ›
  **GuionStudio**. Ahí están los proyectos `.guion`, lo exportado (PDF, Word…) y la
  **Carpeta madre** de cada proyecto (`<proyecto>/Carpeta madre`).
- Mac: en Finder, la app aparece con sus documentos dentro de
  `~/Library/Containers/…/Data/Documents/GuionStudio`.

Para pasar archivos entre el PC y el iPhone: copia la carpeta del proyecto con la app Archivos,
iCloud Drive, AirDrop o un cable.

## Sincronización LAN

Igual que en Android: en el PC abre Carpeta madre › Sincronización LAN; en el iPhone, iPad o
Mac, menú › Sincronización LAN › Buscar. El iPhone puede ser el punto de acceso personal al
que se conecta el PC. La primera vez iOS pide permiso para buscar en la **red local**: acéptalo
(si lo rechazaste, actívalo en Ajustes › Privacidad y seguridad › Red local › GuionStudio).

La hace el módulo nativo `recursos/ios/GsLanPlugin.swift` (equivalente a `GsLanPlugin.java` de
Android), que también genera las miniaturas ligeras de Medias.

## Estado

- **No probada en un dispositivo Apple real**: se ha comprobado la web simulando iOS en el
  navegador (guardar, exportar, Carpeta madre, interfaz de móvil y de PC, márgenes del notch,
  pantalla de Sincronización LAN), pero falta compilar en un Mac y probar en un iPhone, un iPad
  y un Mac de verdad. Si Xcode muestra algún error al compilar, abre un issue con el mensaje.

## Archivos de esta carpeta

| Archivo | Para qué |
| --- | --- |
| `sincronizar.sh` | Copia el escritorio, aplica los ajustes y prepara Xcode |
| `empaquetar.sh` | Crea el zip del proyecto de Xcode listo para Releases |
| `parches/movil.patch` | Ajustes móviles (copia de `../guionstudio-android/parches/android.patch`) |
| `ajustes-ios.js` | Info.plist (app Archivos, nombre), icono, arranque y permiso para Mac |
| `recursos/ios/*.swift` | Módulo nativo: Sincronización LAN y miniaturas de Medias |
| `recursos/ios.css` | Márgenes seguros del notch, isla dinámica y barra de inicio |
| `recursos/AppIcon-1024.png`, `recursos/Splash-2732.png` | Icono y pantalla de arranque |
| `web/` | Proyecto de Capacitor; `web/ios/App` es el proyecto de Xcode |
