import Foundation
import Testing
@testable import TVCore

@Suite struct ParserTests {
    @Test(arguments: [
        ("Dă volumul mai încet.", VoiceCommand(.volume(delta: -3))),
        ("Deschide YouTube.", VoiceCommand(.openApp(.youtube))),
        ("Schimbă pe următorul canal.", VoiceCommand(.key(.channelUp))),
        ("Oprește televizorul peste 20 de minute.", VoiceCommand(.powerOff, delay: 1200)),
        ("Oprește toate televizoarele din casă.", VoiceCommand(.powerOff, allTVs: true)),
        ("Mai tare", VoiceCommand(.volume(delta: 3))),
        ("Dă mai tare cu cinci", VoiceCommand(.volume(delta: 5))),
        ("Pune volumul la douăzeci și cinci", VoiceCommand(.setVolume(25))),
        ("Oprește sunetul", VoiceCommand(.mute(true))),
        ("Pornește sunetul", VoiceCommand(.mute(false))),
        ("Pune canalul 12", VoiceCommand(.channel(12))),
        ("Canalul anterior", VoiceCommand(.key(.channelDown))),
        ("Pornește televizorul", VoiceCommand(.powerOn)),
        ("Închide televizorul în jumătate de oră", VoiceCommand(.powerOff, delay: 1800)),
        ("Stinge televizorul într-o oră", VoiceCommand(.powerOff, delay: 3600)),
        ("Stinge televizorul la ora 11", nil as VoiceCommand?),
        ("Oprește televizorul peste câteva minute", nil as VoiceCommand?),
        ("Stinge televizorul peste o oră", VoiceCommand(.powerOff, delay: 3600)),
        ("Du-te înapoi", VoiceCommand(.key(.back))),
        ("Scrie Vocea României", VoiceCommand(.type("Vocea României"))),
        ("Nu opri televizorul", nil as VoiceCommand?),
        ("Ce faci?", nil as VoiceCommand?),
    ] as [(String, VoiceCommand?)])
    func phrases(_ phrase: String, _ expected: VoiceCommand?) {
        #expect(RomanianParser.parse(phrase) == expected)
    }
}

@Suite struct ProtocolTests {
    @Test func secureURLCarriesNameAndToken() {
        let url = SamsungProtocol.webSocketURL(host: "192.168.1.20", appName: "TV", token: "123", secure: true)
        #expect(url?.absoluteString == "wss://192.168.1.20:8002/api/v2/channels/samsung.remote.control?name=VFY%3D&token=123"
            || url?.absoluteString == "wss://192.168.1.20:8002/api/v2/channels/samsung.remote.control?name=VFY=&token=123")
    }

    @Test func keyMessage() {
        #expect(SamsungProtocol.key(.volumeUp) == #"{"method":"ms.remote.control","params":{"Cmd":"Click","DataOfCmd":"KEY_VOLUP","Option":"false","TypeOfRemote":"SendRemoteKey"}}"#)
    }

    @Test func events() {
        #expect(SamsungProtocol.parseEvent(#"{"event":"ms.channel.connect","data":{"token":"42"}}"#) == .connected(token: "42"))
        #expect(SamsungProtocol.parseEvent(#"{"event":"ms.channel.unauthorized"}"#) == .unauthorized)
    }

    @Test func deviceInfo() {
        let json = #"{"device":{"name":"[TV] Living","modelName":"QE55Q80A","PowerState":"standby","wifiMac":"aa:bb:cc:dd:ee:ff","TokenAuthSupport":"true"}}"#
        let info = DeviceInfo(json: Data(json.utf8))
        #expect(info?.tokenAuth == true)
        #expect(info?.isOn == false)
        #expect(info?.model == "QE55Q80A")
    }

    @Test func magicPacket() {
        #expect(WakeOnLAN.magicPacket(mac: "aa:bb:cc:dd:ee:ff")?.count == 102)
        #expect(WakeOnLAN.magicPacket(mac: "aa:bb") == nil)
    }

    @Test func channelDigits() {
        #expect(RemoteKey.channel(12) == [.d1, .d2, .enter])
    }
}
