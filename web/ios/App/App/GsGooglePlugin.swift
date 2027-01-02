// Entrar con Google en iPhone, iPad y Mac (src/lib/androidBridge.ts, mobileGoogle).
// La página de Google se abre con ASWebAuthenticationSession y vuelve por el esquema del cliente
// iOS (su identificador al revés), como pide Google para apps de iOS. La ficha de renovación
// va al Llavero del dispositivo, nunca al almacenamiento de la página.
import AuthenticationServices
import Capacitor
import Foundation
import Security
import UIKit

@objc(GsGooglePlugin)
public class GsGooglePlugin: CAPPlugin, CAPBridgedPlugin, ASWebAuthenticationPresentationContextProviding {
    public let identifier = "GsGooglePlugin"
    public let jsName = "GsGoogle"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "authorize", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "secretSave", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "secretGet", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "secretClear", returnType: CAPPluginReturnPromise),
    ]

    private var session: ASWebAuthenticationSession?
    private let keychain: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "io.github.guionstudio.GuionStudio.google",
        kSecAttrAccount as String: "guionstudio",
    ]

    /** Abre Google y devuelve la dirección de vuelta, con ?code= */
    @objc func authorize(_ call: CAPPluginCall) {
        guard let raw = call.getString("url"), raw.hasPrefix("https://accounts.google.com/"), let url = URL(string: raw),
              let scheme = call.getString("scheme"), !scheme.isEmpty else {
            call.reject("Petición no válida")
            return
        }
        DispatchQueue.main.async {
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { [weak self] back, error in
                self?.session = nil
                if let back = back {
                    call.resolve(["back": back.absoluteString])
                } else {
                    call.reject(error?.localizedDescription ?? "Cancelado")
                }
            }
            session.presentationContextProvider = self
            // Con la sesión de Google que ya tenga Safari: no hace falta volver a escribir la contraseña
            session.prefersEphemeralWebBrowserSession = false
            self.session = session
            if !session.start() {
                self.session = nil
                call.reject("No se pudo abrir Google")
            }
        }
    }

    public func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        return bridge?.viewController?.view.window ?? ASPresentationAnchor()
    }

    @objc func secretSave(_ call: CAPPluginCall) {
        guard let value = call.getString("value"), let data = value.data(using: .utf8) else {
            call.reject("Sin valor")
            return
        }
        SecItemDelete(keychain as CFDictionary)
        var item = keychain
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        if status == errSecSuccess {
            call.resolve()
        } else {
            call.reject("Llavero \(status)")
        }
    }

    @objc func secretGet(_ call: CAPPluginCall) {
        var find = keychain
        find[kSecReturnData as String] = true
        find[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: AnyObject?
        if SecItemCopyMatching(find as CFDictionary, &found) == errSecSuccess,
           let data = found as? Data, let value = String(data: data, encoding: .utf8) {
            call.resolve(["value": value])
        } else {
            call.resolve([:]) // sin ficha guardada
        }
    }

    @objc func secretClear(_ call: CAPPluginCall) {
        SecItemDelete(keychain as CFDictionary)
        call.resolve()
    }
}
