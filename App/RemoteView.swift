import SwiftData
import SwiftUI
import TVCore

struct RemoteView: View {
    @Environment(TVController.self) private var controller
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \SavedTV.name) private var tvs: [SavedTV]
    @AppStorage("selectedTV") private var selectedID = ""
    @State private var voice = VoiceInput()
    @State private var showAdd = false
    @State private var showKeyboard = false
    @State private var text = ""
    @State private var presses = 0
    /// Pașii în curs de învățare pentru butonul „Căști”. nil = nu învăț.
    @State private var recording: [RemoteKey]?
    /// Pașii salvați, separat pentru fiecare televizor.
    @AppStorage("headphoneSteps") private var savedSteps = Data()

    private var selected: SavedTV? { tvs.first { $0.id.uuidString == selectedID } ?? tvs.first }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    topRow
                    dpad
                    navigationRow
                    rockers
                    appRow
                    bottomRow
                    footer
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(selected?.name ?? "Telecomandă")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu("Televizoare", systemImage: "tv") {
                        ForEach(tvs) { tv in
                            Button(tv.name) { selectedID = tv.id.uuidString }
                        }
                        if let selected {
                            Divider()
                            Button("Șterge „\(selected.name)”", role: .destructive) {
                                controller.forget(selected)
                                context.delete(selected)
                            }
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Adaugă", systemImage: "plus") { showAdd = true }
                }
            }
            .sheet(isPresented: $showAdd) { AddTVView() }
            .alert("Scrie pe televizor", isPresented: $showKeyboard) {
                TextField("Text", text: $text)
                Button("Trimite") {
                    if !text.isEmpty { run(.type(text)); text = "" }
                }
                Button("Renunță", role: .cancel) {}
            }
            .sensoryFeedback(.impact, trigger: presses)
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { controller.disconnectAll() }
            }
        }
    }

    private var topRow: some View {
        HStack {
            round("power", "Oprește", .powerOff, tint: .red)
            Spacer()
            round("rectangle.on.rectangle", "Sursă", .key(.source))
            Spacer()
            round("power", "Pornește", .powerOn, tint: .green)
        }
    }

    private var dpad: some View {
        ZStack {
            sector("chevron.up", "Sus", .up, angle: -90)
            sector("chevron.right", "Dreapta", .right, angle: 0)
            sector("chevron.down", "Jos", .down, angle: 90)
            sector("chevron.left", "Stânga", .left, angle: 180)
            Button {
                run(.key(.enter))
            } label: {
                Text("OK")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                    .frame(width: 74, height: 74)
                    .background(Theme.accent, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(PressStyle())
        }
        .frame(width: 192, height: 192)
    }

    /// Un sfert de cerc: toată zona colorată răspunde la atingere, nu doar săgeata.
    private func sector(_ icon: String, _ label: String, _ key: RemoteKey, angle: Double) -> some View {
        let shape = Sector(angle: .degrees(angle))
        let radians = angle * .pi / 180
        return Button {
            run(.key(key))
        } label: {
            ZStack {
                shape.fill(Theme.surface)
                Image(systemName: icon)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .offset(x: 68 * cos(radians), y: 68 * sin(radians))
            }
            .frame(width: 192, height: 192)
            .contentShape(shape)
        }
        .buttonStyle(SectorStyle())
        .accessibilityLabel(label)
    }

    private var navigationRow: some View {
        VStack(spacing: 10) {
            HStack {
                round("arrow.uturn.backward", "Înapoi", .key(.back))
                Spacer()
                round("house.fill", "Acasă", .key(.home))
                Spacer()
                headphonesButton
                Spacer()
                round("line.3.horizontal", "Meniu", .key(.menu))
            }
            if let steps = recording { recordingPanel(steps) }
        }
    }

    private var rockers: some View {
        HStack {
            rocker("VOL", up: ("plus", "Volum mai mare", .volume(delta: 1)),
                   down: ("minus", "Volum mai mic", .volume(delta: -1)))
            Spacer()
            VStack(spacing: 14) {
                round("speaker.slash.fill", "Fără sunet", .key(.mute))
                HStack(spacing: 12) {
                    round("play.fill", "Redă", .key(.play), size: 50)
                    round("pause.fill", "Pauză", .key(.pause), size: 50)
                }
            }
            Spacer()
            rocker("CH", up: ("chevron.up", "Canal următor", .key(.channelUp)),
                   down: ("chevron.down", "Canal anterior", .key(.channelDown)))
        }
    }

    private var headphoneKeys: [RemoteKey] {
        guard let id = selected?.id.uuidString,
              let all = try? JSONDecoder().decode([String: [String]].self, from: savedSteps) else { return [] }
        return (all[id] ?? []).compactMap(RemoteKey.init(rawValue:))
    }

    private func saveHeadphoneKeys(_ keys: [RemoteKey]) {
        guard let id = selected?.id.uuidString else { return }
        var all = (try? JSONDecoder().decode([String: [String]].self, from: savedSteps)) ?? [:]
        all[id] = keys.map(\.rawValue)
        savedSteps = (try? JSONEncoder().encode(all)) ?? Data()
    }

    private var headphonesButton: some View {
        Button {
            guard recording == nil else { return }
            let keys = headphoneKeys
            if keys.isEmpty {
                recording = []
            } else if let selected {
                presses += 1
                Task { await controller.playSteps(keys, on: selected) }
            }
        } label: {
            Image(systemName: "headphones")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 58, height: 58)
                .background(recording == nil ? Theme.surface : Theme.accent, in: Circle())
        }
        .buttonStyle(PressStyle())
        .disabled(selected == nil)
        .contextMenu {
            Button("Învață din nou", systemImage: "arrow.clockwise") { recording = [] }
        }
        .accessibilityLabel("Căști")
    }

    private func recordingPanel(_ steps: [RemoteKey]) -> some View {
        VStack(spacing: 8) {
            Text("Învăț căștile: \(steps.count) pași. Mergi cu săgețile până la ele și apasă OK.")
                .font(.footnote)
                .multilineTextAlignment(.center)
            HStack(spacing: 24) {
                Button("Renunță", role: .cancel) { recording = nil }
                Button("Salvează") {
                    saveHeadphoneKeys(steps)
                    recording = nil
                }
                .bold()
                .disabled(steps.isEmpty)
            }
        }
        .foregroundStyle(.white)
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18))
    }

    private var appRow: some View {
        HStack(spacing: 8) {
            ForEach(TVApp.allCases, id: \.self) { app in
                Button {
                    run(.openApp(app))
                } label: {
                    Text(app.rawValue)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Theme.surface, in: Capsule())
                }
                .buttonStyle(PressStyle())
            }
        }
    }

    private var bottomRow: some View {
        ZStack {
            microphone
            HStack {
                Spacer()
                Button {
                    showKeyboard = true
                } label: {
                    Image(systemName: "keyboard")
                        .font(.title3)
                        .foregroundStyle(.white)
                        .frame(width: 58, height: 58)
                        .background(Theme.surface, in: Circle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Scrie pe televizor")
            }
        }
    }

    private var microphone: some View {
        Button {
            Task {
                if voice.isListening {
                    let said = await voice.stop()
                    if let command = RomanianParser.parse(said) {
                        await controller.run(command, selected: selected, all: tvs)
                    } else {
                        controller.status = "N-am înțeles: „\(said)”"
                    }
                } else {
                    await voice.start()
                }
            }
        } label: {
            Image(systemName: voice.isListening ? "stop.fill" : "mic.fill")
                .font(.title)
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(voice.isListening ? Color.red : Theme.accent, in: Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(voice.isListening ? "Oprește ascultarea" : "Comandă vocală")
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if voice.isListening {
                Text(voice.transcript.isEmpty ? "Te ascult…" : voice.transcript)
                Text(voice.onDevice ? "Procesare pe iPhone" : "Procesare pe serverele Apple")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(controller.scheduled) { item in
                HStack {
                    Text(item.title)
                    Text(item.due, style: .timer).monospacedDigit()
                    Spacer()
                    Button("Anulează") { controller.cancel(item) }
                }
            }
            Text(voice.error ?? controller.status)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private func round(_ icon: String, _ label: String, _ action: TVAction,
                       tint: Color = .white, size: CGFloat = 58) -> some View {
        Button {
            run(action)
        } label: {
            Image(systemName: icon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(Theme.surface, in: Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }

    private func rocker(_ title: String, up: (String, String, TVAction),
                        down: (String, String, TVAction)) -> some View {
        VStack(spacing: 0) {
            half(up)
            Text(title)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            half(down)
        }
        .frame(width: 66)
        .background(Theme.surface, in: Capsule())
    }

    private func half(_ item: (String, String, TVAction)) -> some View {
        Button {
            run(item.2)
        } label: {
            Image(systemName: item.0)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 66, height: 62)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(item.1)
    }

    private func run(_ action: TVAction) {
        presses += 1
        if recording != nil, case .key(let key) = action { recording?.append(key) }
        Task { await controller.run(VoiceCommand(action), selected: selected, all: tvs) }
    }
}

private enum Theme {
    static let background = Color(red: 0.04, green: 0.04, blue: 0.05)
    static let surface = Color(white: 0.14)
    static let accent = Color(red: 0.16, green: 0.48, blue: 1.0)
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Sfert de inel centrat pe unghiul dat, cu un spațiu egal față de vecini și de butonul OK.
private struct Sector: Shape {
    let angle: Angle

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner: CGFloat = 41
        let gap: CGFloat = 4
        let outerHalf = Angle.degrees(45) - .radians(gap / 2 / outer)
        let innerHalf = Angle.degrees(45) - .radians(gap / 2 / inner)
        var path = Path()
        path.addArc(center: center, radius: outer,
                    startAngle: angle - outerHalf, endAngle: angle + outerHalf, clockwise: false)
        path.addArc(center: center, radius: inner,
                    startAngle: angle + innerHalf, endAngle: angle - innerHalf, clockwise: true)
        path.closeSubpath()
        return path
    }
}

/// Luminează doar zona apăsată, fără să o micșoreze.
private struct SectorStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? 0.18 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct AddTVView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var saved: [SavedTV]
    @State private var discovery = Discovery()
    @State private var manualIP = ""

    var body: some View {
        NavigationStack {
            List {
                Section(discovery.isScanning ? "Caut televizoare…" : "Televizoare găsite") {
                    ForEach(discovery.found) { tv in
                        Button {
                            add(tv)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(tv.info.name)
                                Text("\(tv.info.model) · \(tv.host)").font(.caption)
                            }
                        }
                    }
                    if !discovery.isScanning && discovery.found.isEmpty {
                        Text("Nimic găsit. Verifică Wi-Fi-ul și permisiunea „Rețea locală”.")
                    }
                }
                Section("Adaugă după IP") {
                    TextField("192.168.1.20", text: $manualIP)
                        .keyboardType(.decimalPad)
                    Button("Caută la acest IP") {
                        // Tastatura românească pune virgulă în loc de punct.
                        let ip = manualIP.replacingOccurrences(of: ",", with: ".")
                        Task { await discovery.check(ip) }
                    }
                }
            }
            .navigationTitle("Adaugă televizor")
            .toolbar { Button("Închide") { dismiss() } }
            .task { await discovery.scan() }
        }
    }

    private func add(_ tv: FoundTV) {
        if let existing = saved.first(where: { $0.host == tv.host || ($0.mac != nil && $0.mac == tv.info.wifiMAC) }) {
            existing.host = tv.host
        } else {
            context.insert(SavedTV(host: tv.host, info: tv.info))
        }
        dismiss()
    }
}
