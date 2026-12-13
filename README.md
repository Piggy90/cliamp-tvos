# CliampTV

Retro terminal-muziekspeler voor de Apple TV, zelf spelend in Swift — geen afstandsbediening
van een andere machine.

Gebouwd naar het patroon van [chiaki-tvos](https://github.com/Piggy90/chiaki-tvos):
XcodeGen-project, ongetekende IPA uit GitHub Actions, installeren/tekenen met atvloadly.

## Bronnen (v0.1.0)

- **Radio** — tien vaste stations met logo (Radio 10, Qmusic, Veronica, NPO Radio 2,
  Sublime, Sky Radio, NPO 3FM, NPO Radio 5, Classic FM, Nightride FM).
- **Lokaal** — audiobestanden in de app-map op de Apple TV.
- **Jellyfin** — eigen server op het thuisnetwerk. Serveradres en token vul je in
  via Instellingen in de app; ze blijven alleen op de Apple TV bewaard.

## Bediening

Siri Remote: pijltjes = bewegen, select = openen/speel-pauze, menu = terug naar de prompt.
Now Playing (tab 3, via de strip onderin het beginscherm in een volgende versie bereikbaar):
vorige, play/pauze, volgende, shuffle, herhaal.

## Bouwen

Lokaal (Mac): `brew install xcodegen && xcodegen generate && open CliampTV.xcodeproj`

CI: push een tag `v*` of run workflow **tvOS** handmatig. Artefact heet `CliampTV.ipa`.

## Licentie

Persoonlijk project. Het terminal-gevoel volgt Cliamp (MIT-achtige speler op de laptop).
