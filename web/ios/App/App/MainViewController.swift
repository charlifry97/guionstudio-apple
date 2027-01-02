// Vista principal de GuionStudio: la de Capacitor más los módulos propios GsLan
// (Sincronización LAN y miniaturas de Medias, ver GsLanPlugin.swift) y GsGoogle (Entrar con Google).
import Capacitor
import UIKit

class MainViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(GsLanPlugin())
        bridge?.registerPluginInstance(GsGooglePlugin())
    }
}
