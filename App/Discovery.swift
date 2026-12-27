import Foundation
import Network
import Observation
import TVCore

struct FoundTV: Identifiable {
    var id: String { host }
    let host: String
    let info: DeviceInfo
}

/// Bonjour (`_samsungmsf._tcp`) plus scanarea subrețelei /24 pe portul 8001.
/// SSDP ar cere entitlement-ul de multicast, aprobat separat de Apple, așa că îl evităm.
@MainActor
@Observable
final class Discovery {
    private(set) var found: [FoundTV] = []
    private(set) var isScanning = false
    @ObservationIgnored private var browser: NWBrowser?

    func scan() async {
        isScanning = true
        defer { isScanning = false }
        startBonjour()
        defer { browser?.cancel() }
        // Lăsăm timp pentru dialogul „Rețea locală” înainte de scanare.
        try? await Task.sleep(for: .seconds(2))

        guard let ip = Self.wifiAddress() else { return }
        let prefix = ip.split(separator: ".").dropLast().joined(separator: ".")
        let hosts = (1...254).map { "\(prefix).\($0)" }.filter { $0 != ip }
        for start in stride(from: 0, to: hosts.count, by: 40) {
            if Task.isCancelled { return }
            await withTaskGroup(of: Void.self) { group in
                for host in hosts[start..<min(start + 40, hosts.count)] {
                    group.addTask { await self.check(host) }
                }
            }
        }
    }

    func check(_ host: String) async {
        guard let info = await TVHTTP.info(host: host), !found.contains(where: { $0.host == host }) else { return }
        found.append(FoundTV(host: host, info: info))
    }

    private func startBonjour() {
        let browser = NWBrowser(for: .bonjour(type: "_samsungmsf._tcp", domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self else { return }
            let endpoints = results.map(\.endpoint)
            Task { @MainActor in
                for endpoint in endpoints { self.resolve(endpoint) }
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    /// Deschidem scurt o conexiune ca să aflăm IP-ul serviciului.
    private func resolve(_ endpoint: NWEndpoint) {
        let parameters = NWParameters.tcp
        (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        let connection = NWConnection(to: endpoint, using: parameters)
        connection.stateUpdateHandler = { [weak self] state in
            guard let self, case .ready = state else { return }
            if case .hostPort(let host, _)? = connection.currentPath?.remoteEndpoint {
                let ip = String("\(host)".split(separator: "%")[0])
                Task { @MainActor in await self.check(ip) }
            }
            connection.cancel()
        }
        connection.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { connection.cancel() }
    }

    /// Adresa IPv4 a interfeței Wi-Fi (en0).
    static func wifiAddress() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var pointer = list
        while let current = pointer {
            let interface = current.pointee
            pointer = interface.ifa_next
            guard let address = interface.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  String(cString: interface.ifa_name) == "en0" else { continue }
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &buffer, socklen_t(buffer.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { continue }
            return String(cString: buffer)
        }
        return nil
    }
}
