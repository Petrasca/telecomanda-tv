# Telecomandă TV (MVP)

Telecomandă iPhone pentru televizoare Samsung (Tizen), prin Wi-Fi. Fără server, fără abonament, fără API plătit.

## Starea reală

Testată pe un iPhone 18 Pro (iOS 27) cu un televizor Samsung: asociere, volum, comenzi vocale,
pornire, oprire și YouTube. Designul nou și tastatura de pe ecran nu au fost încă încercate pe televizor.
`TVCore` are teste automate: `cd TVCore && swift test`.

## Ce îți trebuie

- Un Mac cu Xcode care suportă iOS 27.
- Un Apple ID. Contul gratuit ajunge pentru teste, dar aplicația expiră după 7 zile și trebuie reinstalată.
  Pentru TestFlight și App Store: Apple Developer Program, 99 USD pe an.

## Instalare

1. Deschide `TelecomandaTV.xcodeproj`.
2. Target > Signing & Capabilities: alege Team-ul tău și schimbă Bundle Identifier în ceva unic.
3. Conectează iPhone-ul, activează Developer Mode (Setări > Intimitate și securitate) și apasă Run.
4. La prima pornire acceptă „Rețea locală”.

Proiectul se poate regenera din `project.yml` cu XcodeGen.

## Pe televizor

Numele meniurilor diferă între generații.

- iPhone-ul și televizorul pe aceeași rețea (nu pe rețeaua de oaspeți).
- General > External Device Manager > Device Connection Manager: Access Notification „First time only”.
- General > Network > Expert Settings > Power On with Mobile: pornit.
- La prima comandă apare un dialog pe TV. Apasă „Permite”.
- Modelul exact: Settings > Support > About This TV. Sau îl vezi în aplicație la detectare.

## Verificare rapidă de pe orice calculator

Deschide în browser `http://IP-TELEVIZOR:8001/api/v2/`. Dacă primești JSON cu `modelName`,
televizorul vorbește protocolul. `TokenAuthSupport: "true"` înseamnă port 8002 cu token.

## Ordinea testelor

1. Detectare (sau IP manual).
2. Asociere și volum. **Aici e riscul cel mai mare:** certificatul self-signed pe 8002.
   Există un raport pe forumul Apple că iOS 26 nu mai face handshake TLS cu unele dispozitive locale
   (https://developer.apple.com/forums/thread/803127). Nu știu dacă afectează Samsung.
3. Navigare, canale, aplicații, text.
4. Oprire, apoi pornire din standby după 1 minut și după câteva ore.
5. Microfon. Vezi dacă scrie „pe iPhone” sau „pe serverele Apple”.

## Limite cunoscute

- API-ul este neoficial. Samsung îl poate schimba printr-un update.
- „Oprește peste 20 de minute” merge doar cu aplicația deschisă. iOS suspendă aplicațiile din fundal.
- Modelele vechi nu raportează dacă sunt pornite. La ele „oprește” poate porni un TV aflat în standby.
- Pornirea depinde de model și setări. Broadcast-ul Wake-on-LAN cere pe iOS un entitlement de la Apple.
- Aplicațiile se deschid după ID-uri colectate de comunitate.
- Televizoarele din 2015 sau mai vechi și modelele din 2014-2015 cu protocol criptat nu sunt acoperite.
- Schimbarea IP-ului: adaugă din nou televizorul (se actualizează după adresa MAC).
- Pentru App Store: nu pune „Samsung” în numele aplicației sau în iconiță.

## Comenzi vocale

„Mai tare”, „Dă volumul mai încet”, „Pune volumul la 20”, „Oprește sunetul”, „Deschide YouTube”,
„Canalul următor”, „Pune canalul 12”, „Oprește televizorul peste 20 de minute”,
„Oprește toate televizoarele”, „Acasă”, „Înapoi”, „Scrie ...”.

## Surse pentru protocol

- https://github.com/xchwarze/samsung-tv-ws-api (LGPL-3.0)
- https://github.com/HelgeSverre/couch-remote (MIT)
- https://github.com/iamnbutler/open-tv-remote (MIT)
- https://github.com/yuri-rod/smart-tv-remote-swift (MIT)

Codul de aici e scris separat, folosind aceste proiecte ca documentație de protocol.
