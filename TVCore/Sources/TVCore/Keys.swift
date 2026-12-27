/// Codurile de taste Samsung (Tizen). Sunt neoficiale, preluate din proiectele open-source.
public enum RemoteKey: String, Sendable, CaseIterable {
    case power = "KEY_POWER"
    case home = "KEY_HOME"
    case menu = "KEY_MENU"
    case source = "KEY_SOURCE"
    case back = "KEY_RETURN"
    case exit = "KEY_EXIT"
    case up = "KEY_UP"
    case down = "KEY_DOWN"
    case left = "KEY_LEFT"
    case right = "KEY_RIGHT"
    case enter = "KEY_ENTER"
    case volumeUp = "KEY_VOLUP"
    case volumeDown = "KEY_VOLDOWN"
    case mute = "KEY_MUTE"
    case channelUp = "KEY_CHUP"
    case channelDown = "KEY_CHDOWN"
    case play = "KEY_PLAY"
    case pause = "KEY_PAUSE"
    case stop = "KEY_STOP"
    case rewind = "KEY_REWIND"
    case fastForward = "KEY_FF"
    case d0 = "KEY_0", d1 = "KEY_1", d2 = "KEY_2", d3 = "KEY_3", d4 = "KEY_4"
    case d5 = "KEY_5", d6 = "KEY_6", d7 = "KEY_7", d8 = "KEY_8", d9 = "KEY_9"

    /// Tastele pentru un număr de canal, urmate de ENTER.
    public static func channel(_ number: Int) -> [RemoteKey] {
        let digits: [RemoteKey] = [.d0, .d1, .d2, .d3, .d4, .d5, .d6, .d7, .d8, .d9]
        return String(max(0, number)).compactMap { $0.wholeNumberValue.map { digits[$0] } } + [.enter]
    }
}
