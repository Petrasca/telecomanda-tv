import Foundation

public enum TVAction: Equatable, Sendable {
    case volume(delta: Int)
    case setVolume(Int)
    case mute(Bool)
    case key(RemoteKey)
    case channel(Int)
    case openApp(TVApp)
    case powerOff
    case powerOn
    case type(String)
}

public struct VoiceCommand: Equatable, Sendable {
    public var action: TVAction
    /// „toate televizoarele”
    public var allTVs: Bool
    /// „peste 20 de minute”, în secunde.
    public var delay: Int?

    public init(_ action: TVAction, allTVs: Bool = false, delay: Int? = nil) {
        self.action = action
        self.allTVs = allTVs
        self.delay = delay
    }
}

/// Interpretare pe reguli, locală și gratuită. Întoarce `nil` când nu e sigură.
public enum RomanianParser {
    public static func parse(_ input: String) -> VoiceCommand? {
        let folded = input.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "ro_RO"))
        var words = folded.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "+" }).map(String.init)
        guard !words.isEmpty else { return nil }

        // Dictarea de text se face înaintea oricărei alte reguli, ca textul să nu fie luat drept comandă.
        if ["scrie", "tasteaza"].contains(words[0]) {
            let text = input.split(separator: " ", maxSplits: 1).dropFirst().joined()
            return text.isEmpty ? nil : VoiceCommand(.type(text))
        }
        // „nu opri televizorul” nu trebuie să oprească nimic.
        if words.contains("nu") { return nil }

        words = foldNumbers(words)
        let delay = extractDelay(&words)
        // Dacă a rămas o referire la timp pe care n-am înțeles-o, nu executăm nimic imediat.
        let timeWords: Set = ["secunde", "secunda", "minute", "minut", "ore", "ora", "diseara", "maine", "noapte"]
        if words.contains(where: timeWords.contains) { return nil }
        let all = words.contains("toate") || words.contains("toti")
        guard let action = action(words) else { return nil }
        return VoiceCommand(action, allTVs: all, delay: delay)
    }

    private static func action(_ words: [String]) -> TVAction? {
        let set = Set(words)
        func has(_ options: String...) -> Bool { !set.isDisjoint(with: options) }
        let number = words.compactMap { Int($0) }.first

        let stop = has("opreste", "opriti", "inchide", "inchideti", "stinge", "stingeti", "taie", "opri", "inchid")
        let start = has("porneste", "porniti", "aprinde", "aprindeti", "deschide", "porni")
        let tv = has("televizorul", "televizoarele", "televizor", "tv", "tvul")
        let sound = has("sunet", "sunetul", "volum", "volumul", "sonorul", "sonor")

        if has("taci", "mute", "mut") || (stop && sound) || (has("fara") && sound) { return .mute(true) }
        if sound && (start || has("reactiveaza", "activeaza")) { return .mute(false) }

        if let app = app(words) { return .openApp(app) }

        if has("canal", "canalul", "programul", "program") {
            if has("urmator", "urmatorul", "inainte", "sus") { return .key(.channelUp) }
            if has("anterior", "anteriorul", "precedent", "precedentul", "inapoi", "jos") { return .key(.channelDown) }
            if let number, (1...9999).contains(number) { return .channel(number) }
            return nil
        }

        let quieter = has("incet", "jos", "scade", "micsoreaza", "coboara", "redu")
        let louder = has("tare", "sus", "creste", "mareste", "ridica")
        if sound || has("incet", "tare") {
            if quieter != louder {
                // „la 10” fixează volumul, „cu 10” îl modifică.
                if let number, set.contains("la") { return .setVolume(min(number, 100)) }
                let steps = min(number ?? 3, 30)
                return .volume(delta: louder ? steps : -steps)
            }
            if sound, let number { return .setVolume(min(number, 100)) }
            return nil
        }

        if tv && stop { return .powerOff }
        if tv && start { return .powerOn }

        if has("acasa", "home") { return .key(.home) }
        if has("inapoi") { return .key(.back) }
        if has("meniu", "meniul") { return .key(.menu) }
        if has("sursa", "sursele", "hdmi") { return .key(.source) }
        if has("pauza") { return .key(.pause) }
        if has("reda", "play", "continua") { return .key(.play) }
        if has("ok", "okay", "selecteaza", "confirma") { return .key(.enter) }
        if has("sus") { return .key(.up) }
        if has("jos") { return .key(.down) }
        if has("stanga") { return .key(.left) }
        if has("dreapta") { return .key(.right) }
        return nil
    }

    private static func app(_ words: [String]) -> TVApp? {
        let joined = words.joined()
        if joined.contains("netflix") { return .netflix }
        if joined.contains("youtube") || joined.contains("iutub") { return .youtube }
        if joined.contains("primevideo") || words.contains("prime") { return .prime }
        if joined.contains("disney") { return .disney }
        return nil
    }

    private static let units: [String: Int] = [
        "un": 1, "o": 1, "unu": 1, "una": 1, "doi": 2, "doua": 2, "trei": 3, "patru": 4, "cinci": 5,
        "sase": 6, "sapte": 7, "opt": 8, "noua": 9, "zece": 10, "unsprezece": 11, "doisprezece": 12,
        "treisprezece": 13, "paisprezece": 14, "cincisprezece": 15, "saisprezece": 16,
        "saptesprezece": 17, "optsprezece": 18, "nouasprezece": 19,
    ]
    private static let tens: [String: Int] = [
        "douazeci": 20, "treizeci": 30, "patruzeci": 40, "cincizeci": 50, "saizeci": 60,
        "saptezeci": 70, "optzeci": 80, "nouazeci": 90,
    ]

    /// „douăzeci și cinci” devine „25”. „o”/„un” rămân pentru extragerea duratei.
    private static func foldNumbers(_ words: [String]) -> [String] {
        var out: [String] = []
        var i = 0
        while i < words.count {
            let w = words[i]
            if let ten = tens[w] {
                if i + 2 < words.count, words[i + 1] == "si", let unit = units[words[i + 2]], unit < 10 {
                    out.append(String(ten + unit))
                    i += 3
                    continue
                }
                out.append(String(ten))
            } else if let unit = units[w], w != "o", w != "un" {
                out.append(String(unit))
            } else {
                out.append(w)
            }
            i += 1
        }
        return out
    }

    /// Scoate din frază „peste/în/după N (de) minute|secunde|ore”.
    private static func extractDelay(_ words: inout [String]) -> Int? {
        guard let start = words.firstIndex(where: { ["peste", "in", "intr", "dupa"].contains($0) }) else { return nil }
        var i = start + 1
        var amount: Double?
        if i < words.count, words[i] == "jumatate" {
            amount = 0.5
            i += 1
            if i < words.count, words[i] == "de" { i += 1 }
        } else if i < words.count, let n = Int(words[i]) {
            amount = Double(n)
            i += 1
        } else if i < words.count, ["o", "un"].contains(words[i]) {
            amount = 1
            i += 1
        } else if i < words.count, words[i] == "sfert" {
            amount = 0.25
            i += 1
            if i < words.count, words[i] == "de" { i += 1 }
        }
        if i < words.count, words[i] == "de" { i += 1 }
        guard let amount, i < words.count else { return nil }
        let unit: Double
        switch words[i] {
        case "secunde", "secunda": unit = 1
        case "minute", "minut": unit = 60
        case "ore", "ora": unit = 3600
        default: return nil
        }
        words.removeSubrange(start...i)
        return Int(amount * unit)
    }
}
