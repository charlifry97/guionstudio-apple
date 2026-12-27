// Equivalente para iPhone, iPad y Mac de GsLanPlugin.java (GuionStudio para Android).
// Mismo nombre en JavaScript («GsLan») y mismos métodos, así el código web es el mismo:
//  - scan / request / download / upload / manifest / deviceName: Sincronización LAN con el PC
//    (busca el PC en las redes del dispositivo, incluido su punto de acceso personal, y pasa
//    los archivos de la Carpeta madre en streaming con avisos «progress»).
//  - thumbnail: miniaturas ligeras para la cuadrícula de Medias.
import AVFoundation
import Capacitor
import CryptoKit
import Foundation
import ImageIO
import UIKit

@objc(GsLanPlugin)
public class GsLanPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "GsLanPlugin"
    public let jsName = "GsLan"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "scan", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "request", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "download", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "upload", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "manifest", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "deviceName", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "thumbnail", returnType: CAPPluginReturnPromise),
    ]

    private let work = DispatchQueue(label: "guionstudio.lan", qos: .userInitiated, attributes: .concurrent)

    private func background(_ call: CAPPluginCall, _ task: @escaping () throws -> Void) {
        work.async {
            do {
                try task()
            } catch {
                call.reject(error.localizedDescription)
            }
        }
    }

    private struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    // MARK: Buscar PCs

    @objc func scan(_ call: CAPPluginCall) {
        let port = call.getInt("port") ?? 47831
        background(call) {
            var candidates: [String] = []
            var seen = Set<String>()
            var own = Set<String>()
            var networks: [String] = []
            for net in Self.localNetworks() {
                own.insert(Self.ipString(net.ip))
                let prefix = max(24, min(30, net.prefix))
                let mask: UInt32 = prefix == 0 ? 0 : UInt32.max << UInt32(32 - prefix)
                let base = net.ip & mask
                let size = UInt32(1) << UInt32(32 - prefix)
                networks.append("\(Self.ipString(base))/\(prefix) (\(net.name))")
                for i in 1..<(size - 1) {
                    let host = Self.ipString(base + i)
                    if seen.insert(host).inserted { candidates.append(host) }
                }
            }
            candidates.removeAll { own.contains($0) }

            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 1.5
            config.timeoutIntervalForResource = 2.5
            config.waitsForConnectivity = false
            let session = URLSession(configuration: config)
            let lock = NSLock()
            var hosts: [[String: Any]] = []
            let group = DispatchGroup()
            let slots = DispatchSemaphore(value: 64)
            for host in candidates {
                slots.wait()
                group.enter()
                guard let url = URL(string: "http://\(host):\(port)/gs-sync/hola") else {
                    slots.signal()
                    group.leave()
                    continue
                }
                session.dataTask(with: url) { data, response, _ in
                    defer {
                        slots.signal()
                        group.leave()
                    }
                    guard (response as? HTTPURLResponse)?.statusCode == 200, let data = data,
                          let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                          json["app"] as? String == "GuionStudio" else { return }
                    var h: [String: Any] = [
                        "ip": host,
                        "name": json["name"] as? String ?? host,
                        "id": json["id"] as? String ?? host,
                    ]
                    if let author = json["author"] as? String { h["author"] = author }
                    lock.lock()
                    hosts.append(h)
                    lock.unlock()
                }.resume()
            }
            _ = group.wait(timeout: .now() + 20)
            session.invalidateAndCancel()
            lock.lock()
            let found = hosts
            lock.unlock()
            call.resolve(["hosts": found, "networks": networks])
        }
    }

    private struct LocalNetwork {
        let name: String
        let ip: UInt32
        let prefix: Int
    }

    /// Redes IPv4 privadas del dispositivo: wifi (en0), punto de acceso personal (bridge100),
    /// cable o wifi en el Mac (en1…). Sin datos móviles ni VPN.
    private static func localNetworks() -> [LocalNetwork] {
        var result: [LocalNetwork] = []
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return result }
        defer { freeifaddrs(list) }
        for item in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(item.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & IFF_LOOPBACK == 0,
                  let addr = item.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
                  let maskAddr = item.pointee.ifa_netmask else { continue }
            let name = String(cString: item.pointee.ifa_name)
            if ["pdp_ip", "utun", "ipsec", "llw", "awdl", "anpi"].contains(where: { name.hasPrefix($0) }) { continue }
            let ip = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            let mask = maskAddr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            let isPrivate = ip >> 24 == 10 || ip >> 20 == 0xAC1 || ip >> 16 == 0xC0A8
            if !isPrivate { continue }
            result.append(LocalNetwork(name: name, ip: ip, prefix: mask.nonzeroBitCount))
        }
        return result
    }

    private static func ipString(_ v: UInt32) -> String {
        "\((v >> 24) & 255).\((v >> 16) & 255).\((v >> 8) & 255).\(v & 255)"
    }

    // MARK: Peticiones al PC

    private static func makeRequest(_ method: String, _ urlText: String?, _ headers: JSObject?, timeout: TimeInterval) throws -> URLRequest {
        guard let text = urlText, let url = URL(string: text) else { throw Failure(message: "Dirección no válida") }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = method
        for (key, value) in headers ?? [:] {
            if let text = value as? String { request.setValue(text, forHTTPHeaderField: key) }
        }
        return request
    }

    private static let plainSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 120
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    @objc func request(_ call: CAPPluginCall) {
        background(call) {
            var request = try Self.makeRequest(call.getString("method") ?? "GET", call.getString("url"), call.getObject("headers"), timeout: 120)
            if let body = call.getString("body") { request.httpBody = Data(body.utf8) }
            let done = DispatchSemaphore(value: 0)
            var reply: (Data?, URLResponse?, Error?) = (nil, nil, nil)
            Self.plainSession.dataTask(with: request) { data, response, error in
                reply = (data, response, error)
                done.signal()
            }.resume()
            done.wait()
            if let error = reply.2 { throw error }
            call.resolve([
                "status": (reply.1 as? HTTPURLResponse)?.statusCode ?? 0,
                "body": String(data: reply.0 ?? Data(), encoding: .utf8) ?? "",
            ])
        }
    }

    @objc func download(_ call: CAPPluginCall) {
        background(call) {
            guard let path = call.getString("path") else { throw Failure(message: "Falta la ruta") }
            let target = URL(fileURLWithPath: path)
            let request = try Self.makeRequest("GET", call.getString("url"), call.getObject("headers"), timeout: 60)
            let id = call.getString("id") ?? target.lastPathComponent
            let transfer = Transfer(plugin: self, id: id)
            transfer.onDownloaded = { [unowned transfer] location, response in
                // Hay que mover el archivo antes de salir de este método: luego se borra
                let status = response?.statusCode ?? 0
                guard status == 200 else {
                    transfer.body = (try? Data(contentsOf: location)) ?? Data()
                    return
                }
                let fm = FileManager.default
                let folder = target.deletingLastPathComponent()
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                let temporary = folder.appendingPathComponent(".\(target.lastPathComponent).gs-lan")
                try? fm.removeItem(at: temporary)
                try fm.moveItem(at: location, to: temporary)
                // Se conserva la fecha de modificación del original (la total decide por ella)
                if let text = response?.value(forHTTPHeaderField: "X-GS-Mtime"), let ms = Double(text.trimmingCharacters(in: .whitespaces)) {
                    try? fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: ms / 1000)], ofItemAtPath: temporary.path)
                }
                if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
                try fm.moveItem(at: temporary, to: target)
            }
            let result = try transfer.run { session in session.downloadTask(with: request) }
            call.resolve(result)
        }
    }

    @objc func upload(_ call: CAPPluginCall) {
        background(call) {
            guard let path = call.getString("path") else { throw Failure(message: "Falta la ruta") }
            let source = URL(fileURLWithPath: path)
            let attributes = try FileManager.default.attributesOfItem(atPath: source.path)
            var request = try Self.makeRequest("PUT", call.getString("url"), call.getObject("headers"), timeout: 120)
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            let mtime = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            request.setValue(String(Int64(mtime * 1000)), forHTTPHeaderField: "X-GS-Mtime")
            let transfer = Transfer(plugin: self, id: call.getString("id") ?? source.lastPathComponent)
            transfer.expected = (attributes[.size] as? NSNumber)?.int64Value ?? -1
            let result = try transfer.run { session in session.uploadTask(with: request, fromFile: source) }
            call.resolve(result)
        }
    }

    fileprivate func progress(_ id: String, _ bytes: Int64, _ total: Int64) {
        notifyListeners("progress", data: ["id": id, "bytes": Double(bytes), "total": Double(total)])
    }

    /// Una descarga o subida con avisos de progreso (como mucho cada 60 ms)
    private final class Transfer: NSObject, URLSessionDataDelegate, URLSessionDownloadDelegate {
        weak var plugin: GsLanPlugin?
        let id: String
        var expected: Int64 = -1
        var body = Data()
        var onDownloaded: ((URL, HTTPURLResponse?) throws -> Void)?
        private var failure: Error?
        private var lastReport = Date.distantPast
        private let done = DispatchSemaphore(value: 0)

        init(plugin: GsLanPlugin, id: String) {
            self.plugin = plugin
            self.id = id
        }

        func run(_ make: (URLSession) -> URLSessionTask) throws -> [String: Any] {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 120
            config.waitsForConnectivity = false
            let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
            let task = make(session)
            plugin?.progress(id, 0, expected)
            task.resume()
            done.wait()
            session.finishTasksAndInvalidate()
            if let failure = failure { throw failure }
            let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
            let total = max(task.countOfBytesReceived, task.countOfBytesSent)
            plugin?.progress(id, total, expected < 0 ? total : expected)
            return ["status": status, "body": status == 200 && onDownloaded != nil ? "" : String(data: body, encoding: .utf8) ?? ""]
        }

        private func report(_ bytes: Int64, _ total: Int64) {
            let now = Date()
            guard now.timeIntervalSince(lastReport) >= 0.06 else { return }
            lastReport = now
            plugin?.progress(id, bytes, total)
        }

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
            if totalBytesExpectedToWrite > 0 { expected = totalBytesExpectedToWrite }
            report(totalBytesWritten, totalBytesExpectedToWrite)
        }

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
            do {
                try onDownloaded?(location, downloadTask.response as? HTTPURLResponse)
            } catch {
                failure = error
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                        totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
            report(totalBytesSent, totalBytesExpectedToSend > 0 ? totalBytesExpectedToSend : expected)
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            body.append(data)
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            if let error = error, failure == nil { failure = error }
            done.signal()
        }
    }

    // MARK: Contenido de la Carpeta madre

    @objc func manifest(_ call: CAPPluginCall) {
        background(call) {
            guard let path = call.getString("path") else { throw Failure(message: "Falta la ruta") }
            var files: [[String: Any]] = []
            var dirs: [String] = []
            try Self.walk(URL(fileURLWithPath: path), "", &files, &dirs)
            call.resolve(["files": files, "dirs": dirs])
        }
    }

    private static func walk(_ folder: URL, _ prefix: String, _ files: inout [[String: Any]], _ dirs: inout [String]) throws {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        guard let children = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys) else { return }
        for child in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let name = child.lastPathComponent
            if name.hasPrefix(".") { continue }
            let values = try child.resourceValues(forKeys: Set(keys))
            if values.isSymbolicLink == true { continue }
            let rel = prefix.isEmpty ? name : "\(prefix)/\(name)"
            if values.isDirectory == true {
                dirs.append(rel)
                try walk(child, rel, &files, &dirs)
            } else if values.isRegularFile == true {
                let mtime = values.contentModificationDate?.timeIntervalSince1970 ?? 0
                files.append([
                    "path": rel,
                    "size": Double(values.fileSize ?? 0),
                    "sha1": try sha1(of: child),
                    "mtime": (mtime * 1000).rounded(),
                ])
            }
        }
    }

    private static func sha1(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = Insecure.SHA1()
        while true {
            let chunk = handle.readData(ofLength: 1 << 16)
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func sha1(text: String) -> String {
        Insecure.SHA1.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    @objc func deviceName(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            call.resolve(["name": UIDevice.current.name])
        }
    }

    // MARK: Miniaturas de Medias
    // Imagen pequeña (lado mayor = size) en la caché de la app, con clave ruta + fecha +
    // tamaño; como mucho dos se generan a la vez.

    private let thumbs: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 2
        queue.qualityOfService = .utility
        return queue
    }()
    private static let thumbMaxFiles = 800
    private static let videoExtensions: Set<String> = ["mp4", "m4v", "webm", "mov", "mkv", "ogv", "avi"]

    @objc func thumbnail(_ call: CAPPluginCall) {
        let path = call.getString("path") ?? ""
        let size = max(64, min(512, call.getInt("size") ?? 256))
        thumbs.addOperation {
            do {
                let fm = FileManager.default
                let source = URL(fileURLWithPath: path)
                guard let attributes = try? fm.attributesOfItem(atPath: path), attributes[.type] as? FileAttributeType == .typeRegular else {
                    call.reject("El archivo ya no existe")
                    return
                }
                let mtime = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
                let length = (attributes[.size] as? NSNumber)?.int64Value ?? 0
                let key = Self.sha1(text: "\(path)|\(mtime)|\(length)|\(size)")
                let caches = try fm.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let dir = caches.appendingPathComponent("thumbs", isDirectory: true)
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                let out = dir.appendingPathComponent("\(key).jpg")
                if !fm.fileExists(atPath: out.path) {
                    let isVideo = Self.videoExtensions.contains(source.pathExtension.lowercased())
                    guard let image = isVideo ? Self.videoThumbnail(source, size) : Self.imageThumbnail(source, size) else {
                        call.reject("Sin miniatura")
                        return
                    }
                    let temporary = dir.appendingPathComponent(".\(key).tmp")
                    guard let dest = CGImageDestinationCreateWithURL(temporary as CFURL, "public.jpeg" as CFString, 1, nil) else {
                        throw Failure(message: "No se pudo crear la miniatura")
                    }
                    CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
                    guard CGImageDestinationFinalize(dest) else { throw Failure(message: "No se pudo guardar la miniatura") }
                    try? fm.removeItem(at: out)
                    try fm.moveItem(at: temporary, to: out)
                    Self.pruneThumbnails(dir)
                }
                call.resolve(["path": out.path])
            } catch {
                call.reject(error.localizedDescription)
            }
        }
    }

    /// Lee la foto ya reducida y girada según su EXIF, sin decodificarla entera
    private static func imageThumbnail(_ source: URL, _ size: Int) -> CGImage? {
        guard let image = CGImageSourceCreateWithURL(source as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: size,
        ]
        return CGImageSourceCreateThumbnailAtIndex(image, 0, options as CFDictionary)
    }

    private static func videoThumbnail(_ source: URL, _ size: Int) -> CGImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: source))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: size, height: size)
        return try? generator.copyCGImage(at: CMTime(seconds: 0.5, preferredTimescale: 600), actualTime: nil)
    }

    private static func pruneThumbnails(_ dir: URL) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]),
              files.count > thumbMaxFiles else { return }
        let dated = files.filter { $0.pathExtension == "jpg" }.map { url -> (URL, Date) in
            (url, (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
        }
        for (url, _) in dated.sorted(by: { $0.1 < $1.1 }).prefix(max(0, dated.count - thumbMaxFiles)) {
            try? fm.removeItem(at: url)
        }
    }
}
