// Vista principal de GuionStudio: la de Capacitor más el módulo propio GsLan
// (Sincronización LAN y miniaturas de Medias, ver GsLanPlugin.swift).
import Capacitor
import UIKit

class MainViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(GsLanPlugin())
    }
}
