<p align="center">
  <img src="docs/banner.png" alt="CliampTV — retro terminal music player for Apple TV" width="100%">
</p>

<p align="center">
  <strong>Radio with station logos, your own Jellyfin library, local files —<br>
  all in a monospace terminal look, controlled entirely with the Siri Remote.</strong>
</p>

<p align="center">
  <img alt="tvOS 17+" src="https://img.shields.io/badge/tvOS-17%2B-000000?style=flat-square">
  <img alt="iOS 17+" src="https://img.shields.io/badge/iOS-17%2B-000000?style=flat-square">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-5.0-F05138?style=flat-square">
  <img alt="Latest release" src="https://img.shields.io/github/v/release/Piggy90/cliamp-tvos?style=flat-square">
  <img alt="Downloads" src="https://img.shields.io/github/downloads/Piggy90/cliamp-tvos/total?style=flat-square">
  <img alt="License: modified MIT (personal use)" src="https://img.shields.io/badge/license-modified%20MIT-lightgrey?style=flat-square">
</p>

<p align="center">
  <a href="#screenshots">Screenshots</a> ·
  <a href="#features">Features</a> ·
  <a href="#controls">Controls</a> ·
  <a href="#install-sideload">Install</a> ·
  <a href="#faq">FAQ</a> ·
  <a href="#build">Build</a> ·
  <a href="#project-layout">Project layout</a> ·
  <a href="#license">License</a>
</p>

## Screenshots

<p align="center">
  <img src="docs/shot-home.png" alt="CliampTV home screen with Radio, Jellyfin and Settings cards" width="31%">
  <img src="docs/shot-radio.png" alt="Radio list with station logos" width="31%">
  <img src="docs/shot-nowplaying.png" alt="Now Playing with spectrum visualizer bars" width="31%">
</p>

## Features

- **Radio** — ten built-in live stations (Radio 10, Qmusic, Radio Veronica,
  NPO Radio 2, Sublime, Sky Radio, NPO 3FM, NPO Radio 5, Classic FM, Nightride FM),
  each with its own logo in the list and in Now Playing.
- **Radio Browser** — search and browse roughly 68,000 stations from
  [radio-browser.info](https://www.radio-browser.info) by name, genre tag or
  country, with favicons as artwork.
- **Jellyfin** — your own music server. Enter server address and token in the app
  (Settings); they stay only on the Apple TV. Album art is loaded from the album
  image, with the track cover as fallback.
- **Local files** — audio files in the app's Documents folder, with title, artist,
  album and embedded cover read from the file itself.
- **Background playback** — music keeps playing when you go back to the home screen
  or the Apple TV home screen. The `NU SPEELT` strip on the home screen is focusable
  and opens the controls; re-selecting the current station does not restart the stream.
- **Terminal look, five themes** — monospace, dark panels, and a choice of accent themes
  in Settings (Soft green default, Terminal green, Amber, Blue, Purple), saved on the device.
- **Spectrum visualizer** — old-school bars with peak markers in Now Playing and on the
  home strip, in your chosen theme colour. The bars animate with the playback tempo;
  tvOS offers no audio tap for a true spectrum analysis.
- **System controls** — play/pause on the Siri Remote works, including next/previous
  and the media controls in tvOS home.

## Controls

| Remote | Action |
| --- | --- |
| Arrows | Move focus |
| Select | Open / play-pause |
| Menu (in Radio Browser) | Back to home |
| Menu | Back to home (from lists, Now Playing and Settings) |
| Play/Pause | Play / pause, also while browsing |

## Install (sideload)

CliampTV is not on the App Store. Releases provide an unsigned `.ipa` for Apple TV
(tvOS 17+); sign and install it with a free Apple ID using
[atvloadly](https://github.com/Dadoum/Provision) or Sideloadly.

1. Download `CliampTV.ipa` (Apple TV) or `CliampMobile.ipa` (iPhone/iPad) from the
   [latest release](https://github.com/Piggy90/cliamp-tvos/releases/latest).
2. Open atvloadly (or Sideloadly), pick your device and the downloaded file.
3. Install. Refresh the signature before it expires (free developer provisioning).

With **ESign** on iOS, add this source instead of a download link — ESign needs a
JSON source, not a release page:

`https://piggy90.github.io/cliamp-tvos/apps.json`

(raw fallback: `https://raw.githubusercontent.com/Piggy90/cliamp-tvos/main/docs/apps.json`)

## FAQ

**Why isn't CliampTV on the App Store?**
It's a personal project, distributed as an unsigned IPA you sign yourself with a
free Apple ID. See [Install](#install-sideload) above.

**The app stopped opening after a week. What happened?**
That's the free developer provisioning expiring — a signature made with a free
Apple ID is only valid for a limited time. Re-sign and reinstall the IPA with
atvloadly or Sideloadly and it works again; your settings stay on the device.

**Where do my Jellyfin server address and token go?**
Nowhere else: they are entered in the app (Settings) and stay only on the
Apple TV.

**Is the spectrum visualizer a real audio analysis?**
No. tvOS offers no audio tap, so the bars animate with the playback tempo
instead — old-school looks, honest limits.

**Can I change the colours?**
Yes: Settings has five accent themes (Soft green, Terminal green, Amber, Blue,
Purple), saved on the device.

## Build

Requirements: macOS with Xcode 16+ (tvOS 17+ SDK) and
[XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen generate
open CliampTV.xcodeproj
```

CI: GitHub Actions (workflow **tvOS**) builds an unsigned IPA.
A tag `v*` publishes a release; the tag version must match
`CFBundleShortVersionString` in `project.yml`.

## Project layout

- `CliampTV/` — tvOS app (SwiftUI, Siri Remote): `App.swift`, `Views.swift`.
- `CliampMobile/` — iOS app for iPhone/iPad (touch, Kleeamp-style design):
  `App.swift`, `Screens.swift`, `Helpers.swift`.
- `Shared/` — code shared by both apps: `PlayerEngine.swift`, `Providers.swift`,
  `Models.swift`, `TerminalTheme.swift` and the station logos.
- `CliampTV/stations/` — station logo PNGs bundled with the app.
- `CliampTV/Assets.xcassets/` — layered app icon and Top Shelf images.
- `scripts/` — logo generation scripts (`make-logo.py`, `make-assets.py`).
- `.github/workflows/tvos.yml` — CI build/release for CliampTV (`v*` tags).
- `.github/workflows/ios.yml` — CI build/release for CliampMobile (`ios-v*` tags).
  App versions are independent per target in `project.yml`.
- `CHANGELOG.md` — release notes per version; the matching section becomes the GitHub Release body.

Built following the chiaki-tvos pattern: XcodeGen project, unsigned IPA from
GitHub Actions, signing and installing via atvloadly.

## License

Modified MIT (same form as kleeamp mobile): free to use, copy and modify for
yourself; you may not distribute, sell or sublicense it. The maintainer is the
only source of copies. See [LICENSE](LICENSE). Contributions are welcome via
pull requests — see [CONTRIBUTING.md](CONTRIBUTING.md).

The terminal feel follows Cliamp. Station logos belong to their respective
broadcasters.
