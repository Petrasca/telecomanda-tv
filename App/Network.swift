import CryptoKit
import Foundation
import TVCore

enum TVError: LocalizedError {
    case unreachable, unauthorized, noAnswerOnTV, noWakeAddress, appNotFound, volumeUnsupported

    var errorDescription: String? {
        switch self {
        case .unreachable: "Televizorul nu răspunde. E pornit și pe același Wi-Fi?"
        case .unauthorized: "Televizorul a refuzat accesul. Verifică Device Connection Manager în setările TV."
        case .noAnswerOnTV: "N-ai apăsat „Permite” pe televizor la timp."
        case .noWakeAddress: "Nu știu adresa MAC, deci nu pot porni televizorul."
        case .appNotFound: "Aplicația nu a putut fi deschisă pe acest model."
        case .volumeUnsupported: "Modelul nu permite setarea directă a volumului."
        }
    }
}

/// Televizorul are certificat self-signed. Îl acceptăm doar pe adrese locale și îl memorăm
/// la prima conectare (trust on first use). Dacă se schimbă, refuzăm.
final class PinningDelegate: NSObject, URLSessionDelegate, Sendable {
    private let key: String

    init(tvID: UUID) { key = "cert-\(tvID.uuidString)" }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = space.serverTrust, Self.isLocal(space.host),
              let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first
        else { return completionHandler(.performDefaultHandling, nil) }

        let digest = SHA256.hash(data: SecCertificateCopyData(leaf) as Data)
        let fingerprint = digest.map { String(format: "%02x", $0) }.joined()
        if let pinned = Keychain.read(key), pinned != fingerprint {
            return completionHandler(.cancelAuthenticationChallenge, nil)
        }
        Keychain.write(key, fingerprint)
        completionHandler(.useCredential, URLCredential(trust: trust))
    }

    static func isLocal(_ host: String) -> Bool {
        let p = host.split(separator: ".").compactMap { Int($0) }
        guard p.count == 4 else { return false }
        return p[0] == 10 || (p[0] == 192 && p[1] == 168) || (p[0] == 172 && (16...31).contains(p[1]))
    }
}

/// O conexiune WebSocket către un televizor.
@MainActor
final class SamsungSocket {
    private var session: URLSession?
    private var task: URLSessionWebSocketTask?
    private(set) var isConnected = false

    func connect(host: String, tvID: UUID, secure: Bool) async throws {
        close()
        let tokenKey = "token-\(tvID.uuidString)"
        let token = Keychain.read(tokenKey)
        guard let url = SamsungProtocol.webSocketURL(host: host, appName: "Telecomanda TV", token: token, secure: secure)
        else { throw TVError.unreachable }

        let session = URLSession(configuration: .ephemeral, delegate: PinningDelegate(tvID: tvID), delegateQueue: nil)
        let task = session.webSocketTask(with: url)
        self.session = session
        self.task = task
        task.resume()

        // Fără token, televizorul afișează dialogul de permisiune: așteptăm mai mult.
        let timeout = Task {
            try await Task.sleep(for: .seconds(token == nil ? 45 : 8))
            task.cancel()
        }
        defer { timeout.cancel() }

        do {
            while true {
                guard case .string(let text) = try await task.receive() else { continue }
                switch SamsungProtocol.parseEvent(text) {
                case .connected(let newToken):
                    if let newToken { Keychain.write(tokenKey, newToken) }
                    isConnected = true
                    listen(task)
                    return
                case .unauthorized:
                    Keychain.write(tokenKey, nil)
                    throw TVError.unauthorized
                case .timedOut:
                    throw TVError.noAnswerOnTV
                default:
                    continue
                }
            }
        } catch {
            close()
            throw error as? TVError ?? TVError.unreachable
        }
    }

    /// Citim în continuare ca să aflăm când cade conexiunea.
    private func listen(_ task: URLSessionWebSocketTask) {
        Task { [weak self] in
            while (try? await task.receive()) != nil {}
            if self?.task === task { self?.close() }
        }
    }

    func send(_ message: String) async throws {
        guard let task, isConnected else { throw TVError.unreachable }
        try await task.send(.string(message))
    }

    func close() {
        isConnected = false
        task?.cancel(with: .goingAway, reason: nil)
        session?.invalidateAndCancel()
        task = nil
        session = nil
    }
}

/// HTTP simplu, fără asociere: informații (8001), aplicații (8001), volum UPnP (9197).
enum TVHTTP {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 2
        config.timeoutIntervalForResource = 3
        return URLSession(configuration: config)
    }()

    static func info(host: String) async -> DeviceInfo? {
        guard let url = URL(string: "http://\(host):8001/api/v2/"),
              let (data, _) = try? await session.data(from: url) else { return nil }
        return DeviceInfo(json: data)
    }

    static func launch(_ app: TVApp, host: String) async throws {
        for id in app.tizenIDs {
            guard let url = URL(string: "http://\(host):8001/api/v2/applications/\(id)") else { continue }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            if let (_, response) = try? await session.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200 { return }
        }
        throw TVError.appNotFound
    }

    static func renderingControl(host: String, action: String, argument: String) async throws {
        guard let url = URL(string: "http://\(host):9197/upnp/control/RenderingControl1") else { return }
        let service = "urn:schemas-upnp-org:service:RenderingControl:1"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("text/xml; charset=\"utf-8\"", forHTTPHeaderField: "Content-Type")
        request.setValue("\"\(service)#\(action)\"", forHTTPHeaderField: "SOAPACTION")
        request.httpBody = Data("""
        <?xml version="1.0"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" \
        s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body><u:\(action) xmlns:u="\(service)">\
        <InstanceID>0</InstanceID><Channel>Master</Channel>\(argument)</u:\(action)></s:Body></s:Envelope>
        """.utf8)
        guard let (_, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { throw TVError.volumeUnsupported }
    }
}

/// Magic packet UDP. Broadcast-ul cere pe iOS un entitlement special, așa că trimitem și direct la IP.
enum Waker {
    static func wake(mac: String, host: String) {
        guard let packet = WakeOnLAN.magicPacket(mac: mac) else { return }
        for target in [host, "255.255.255.255"] {
            let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            guard fd >= 0 else { continue }
            defer { close(fd) }
            var yes: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = UInt16(9).bigEndian
            guard inet_pton(AF_INET, target, &address.sin_addr) == 1 else { continue }
            _ = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(fd, packet, packet.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
    }
}
