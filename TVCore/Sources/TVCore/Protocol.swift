import Foundation

/// Mesajele canalului `samsung.remote.control` (WebSocket).
public enum SamsungProtocol {
    public static func webSocketURL(host: String, appName: String, token: String?, secure: Bool) -> URL? {
        var c = URLComponents()
        c.scheme = secure ? "wss" : "ws"
        c.host = host
        c.port = secure ? 8002 : 8001
        c.path = "/api/v2/channels/samsung.remote.control"
        c.queryItems = [URLQueryItem(name: "name", value: Data(appName.utf8).base64EncodedString())]
        if secure, let token, !token.isEmpty {
            c.queryItems?.append(URLQueryItem(name: "token", value: token))
        }
        return c.url
    }

    public static func key(_ key: RemoteKey, command: String = "Click") -> String {
        remoteControl(["Cmd": command, "DataOfCmd": key.rawValue, "Option": "false", "TypeOfRemote": "SendRemoteKey"])
    }

    public static func text(_ text: String) -> String {
        remoteControl(["Cmd": Data(text.utf8).base64EncodedString(), "DataOfCmd": "base64", "TypeOfRemote": "SendInputString"])
    }

    public static var endText: String { remoteControl(["TypeOfRemote": "SendInputEnd"]) }

    private static func remoteControl(_ params: [String: String]) -> String {
        let object: [String: Any] = ["method": "ms.remote.control", "params": params]
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    public enum Event: Equatable, Sendable {
        case connected(token: String?)
        case unauthorized
        case timedOut
        case other(String)
    }

    public static func parseEvent(_ json: String) -> Event? {
        guard let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              let name = object["event"] as? String else { return nil }
        switch name {
        case "ms.channel.connect":
            let data = object["data"] as? [String: Any]
            return .connected(token: data?["token"] as? String)
        case "ms.channel.unauthorized": return .unauthorized
        case "ms.channel.timeOut": return .timedOut
        default: return .other(name)
        }
    }
}

/// Răspunsul lui `GET http://<tv>:8001/api/v2/`.
public struct DeviceInfo: Equatable, Sendable {
    public var name: String
    public var model: String
    public var powerState: String?
    public var wifiMAC: String?
    /// `true` pe televizoarele care cer token (port 8002).
    public var tokenAuth: Bool

    public init?(json data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let device = root["device"] as? [String: Any] else { return nil }
        name = (device["name"] as? String ?? root["name"] as? String ?? "Samsung TV")
            .replacingOccurrences(of: "&quot;", with: "\"")
        model = device["modelName"] as? String ?? ""
        powerState = device["PowerState"] as? String
        wifiMAC = device["wifiMac"] as? String
        tokenAuth = (device["TokenAuthSupport"] as? String) == "true"
    }

    /// Modelele vechi nu raportează `PowerState`: dacă răspund, le considerăm pornite.
    public var isOn: Bool { powerState == nil || powerState == "on" }
}

public enum WakeOnLAN {
    public static func magicPacket(mac: String) -> [UInt8]? {
        let parts = mac.split(whereSeparator: { $0 == ":" || $0 == "-" })
        let bytes = parts.compactMap { UInt8($0, radix: 16) }
        guard parts.count == 6, bytes.count == 6 else { return nil }
        return [UInt8](repeating: 0xFF, count: 6) + (0..<16).flatMap { _ in bytes }
    }
}

public enum TVApp: String, CaseIterable, Sendable {
    case netflix = "Netflix"
    case youtube = "YouTube"
    case prime = "Prime Video"
    case disney = "Disney+"

    /// ID-urile diferă între generații, așa că le încercăm pe rând.
    public var tizenIDs: [String] {
        switch self {
        case .netflix: ["3201907018807", "11101200001"]
        case .youtube: ["111299001912"]
        case .prime: ["3201910019365", "3201512006785"]
        case .disney: ["3201901017640"]
        }
    }
}
