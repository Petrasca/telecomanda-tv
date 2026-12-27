import Foundation
import Observation
import TVCore
import UIKit

struct ScheduledCommand: Identifiable {
    let id: UUID
    let title: String
    let due: Date
    let task: Task<Void, Never>
}

@MainActor
@Observable
final class TVController {
    var status = ""
    private(set) var scheduled: [ScheduledCommand] = []
    @ObservationIgnored private var sockets: [UUID: SamsungSocket] = [:]

    /// Execută o comandă (vocală sau de pe buton) pe televizorul selectat sau pe toate.
    func run(_ command: VoiceCommand, selected: SavedTV?, all: [SavedTV]) async {
        let targets = command.allTVs ? all : [selected].compactMap { $0 }
        guard !targets.isEmpty else { status = "Adaugă întâi un televizor."; return }

        if let delay = command.delay {
            schedule(command.action, on: targets, after: delay)
            return
        }
        for tv in targets {
            await perform(command.action, on: tv)
        }
    }

    func perform(_ action: TVAction, on tv: SavedTV) async {
        do {
            switch action {
            case .key(let key): try await send([key], to: tv)
            case .channel(let number): try await send(RemoteKey.channel(number), to: tv)
            case .volume(let delta):
                let key: RemoteKey = delta > 0 ? .volumeUp : .volumeDown
                try await send(Array(repeating: key, count: abs(delta)), to: tv)
            case .setVolume(let value):
                try await TVHTTP.renderingControl(host: tv.host, action: "SetVolume",
                                                  argument: "<DesiredVolume>\(value)</DesiredVolume>")
            case .mute(let muted):
                // Setare explicită; KEY_MUTE doar comută, deci e planul de rezervă.
                do {
                    try await TVHTTP.renderingControl(host: tv.host, action: "SetMute",
                                                      argument: "<DesiredMute>\(muted ? 1 : 0)</DesiredMute>")
                } catch {
                    try await send([.mute], to: tv)
                }
            case .openApp(let app): try await TVHTTP.launch(app, host: tv.host)
            case .powerOff: try await powerOff(tv)
            case .powerOn: try await powerOn(tv)
            case .type(let text):
                let socket = try await socket(for: tv)
                try await socket.send(SamsungProtocol.text(text))
                try await socket.send(SamsungProtocol.endText)
            }
            status = "\(tv.name): gata"
        } catch {
            status = "\(tv.name): \(error.localizedDescription)"
        }
    }

    /// Repetă pașii învățați prin meniul TV. Pauza lasă meniul să se deseneze.
    func playSteps(_ keys: [RemoteKey], on tv: SavedTV) async {
        do {
            for key in keys {
                try await send([key], to: tv)
                try await Task.sleep(for: .seconds(1))
            }
            status = "\(tv.name): gata"
        } catch {
            status = "\(tv.name): \(error.localizedDescription)"
        }
    }

    /// KEY_POWER comută starea, deci verificăm înainte ca „oprește” să nu pornească televizorul.
    private func powerOff(_ tv: SavedTV) async throws {
        guard let info = await TVHTTP.info(host: tv.host) else { throw TVError.unreachable }
        guard info.isOn else { return }
        if tv.isFrame {
            let socket = try await socket(for: tv)
            try await socket.send(SamsungProtocol.key(.power, command: "Press"))
            try await Task.sleep(for: .seconds(3))
            try await socket.send(SamsungProtocol.key(.power, command: "Release"))
        } else {
            try await send([.power], to: tv)
        }
    }

    private func powerOn(_ tv: SavedTV) async throws {
        if let info = await TVHTTP.info(host: tv.host) {
            if !info.isOn { try await send([.power], to: tv) }
            return
        }
        guard let mac = tv.mac, !mac.isEmpty else { throw TVError.noWakeAddress }
        for _ in 0..<5 {
            Waker.wake(mac: mac, host: tv.host)
            try await Task.sleep(for: .seconds(2))
            if await TVHTTP.info(host: tv.host) != nil { return }
        }
        throw TVError.unreachable
    }

    private func socket(for tv: SavedTV) async throws -> SamsungSocket {
        let socket = sockets[tv.id] ?? SamsungSocket()
        sockets[tv.id] = socket
        if !socket.isConnected {
            status = "Conectare… dacă apare un mesaj pe TV, apasă „Permite”."
            try await socket.connect(host: tv.host, tvID: tv.id, secure: tv.tokenAuth)
        }
        return socket
    }

    private func send(_ keys: [RemoteKey], to tv: SavedTV) async throws {
        for (index, key) in keys.enumerated() {
            let socket = try await socket(for: tv)
            try await socket.send(SamsungProtocol.key(key))
            if index < keys.count - 1 { try await Task.sleep(for: .milliseconds(250)) }
        }
    }

    /// iOS suspendă aplicațiile din fundal: temporizatorul merge sigur doar cu aplicația deschisă.
    private func schedule(_ action: TVAction, on tvs: [SavedTV], after seconds: Int) {
        let due = Date.now.addingTimeInterval(TimeInterval(seconds))
        let title = (action == .powerOff ? "Oprire" : "Comandă") + " " + tvs.map(\.name).joined(separator: ", ")
        let id = UUID()
        let task = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            // Dacă aplicația a fost suspendată și s-a trecut mult de termen, nu mai executăm.
            if Date.now.timeIntervalSince(due) < 300 {
                for tv in tvs { await perform(action, on: tv) }
            } else {
                status = "Temporizatorul a expirat cât aplicația era închisă."
            }
            remove(id)
        }
        let item = ScheduledCommand(id: id, title: title, due: due, task: task)
        scheduled.append(item)
        UIApplication.shared.isIdleTimerDisabled = true
        status = "Programat. Lasă aplicația deschisă, cu ecranul aprins."
    }

    func cancel(_ item: ScheduledCommand) {
        item.task.cancel()
        remove(item.id)
    }

    private func remove(_ id: UUID) {
        scheduled.removeAll { $0.id == id }
        UIApplication.shared.isIdleTimerDisabled = !scheduled.isEmpty
    }

    func disconnectAll() {
        sockets.values.forEach { $0.close() }
    }

    func forget(_ tv: SavedTV) {
        sockets[tv.id]?.close()
        sockets[tv.id] = nil
        Keychain.write("token-\(tv.id.uuidString)", nil)
        Keychain.write("cert-\(tv.id.uuidString)", nil)
    }
}
