# CliampTV

Retro terminal-muziekspeler voor de Apple TV, zelf spelend in Swift — geen afstandsbediening
van een andere machine.

Gebouwd naar het patroon van [chiaki-tvos](https://github.com/Piggy90/chiaki-tvos):
XcodeGen-project, ongetekende IPA uit GitHub Actions, installeren/tekenen met atvloadly.

## Bronnen (v0.1.0)

- **Radio** — vaste lijst live streams (NPO, Sky, Classic FM, BBC 6, Lofi Girl).
- **Lokaal** — audiobestanden in de app-map op de Apple TV.
- **Jellyfin** — eigen server op het thuisnetwerk (standaard `192.168.1.135:8096`).
  Token invoeren volgt in een instellingenscherm; zonder token toont de app een melding.

## Bediening

Siri Remote: pijltjes = bewegen, select = openen/speel-pauze, menu = terug naar de prompt.
Now Playing (tab 3, via de strip onderin het beginscherm in een volgende versie bereikbaar):
vorige, play/pauze, volgende, shuffle, herhaal.

## Bouwen

Lokaal (Mac): `brew install xcodegen && xcodegen generate && open CliampTV.xcodeproj`

CI: push een tag `v*` of run workflow **tvOS** handmatig. Artefact heet `CliampTV.ipa`.

## Licentie

Persoonlijk project. Het terminal-gevoel volgt Cliamp (MIT-achtige speler op de laptop).
