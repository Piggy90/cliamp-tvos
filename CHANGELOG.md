# CliampTV — Changelog

All notable changes to CliampTV are documented here. This file is the source for the
GitHub Release notes (same mechanism as Hobbithole Dashboard: the section for a
version becomes the release body).

## [Unreleased]

### Added
- Nummer dat nu speelt via de openbare zenderbronnen (NPO, Qmusic,
  Mediahuis, Triton), elke 20 seconden, met cover in Now Playing op
  iOS en tvOS. Heeft de bron niets actueels, dan valt de app terug op
  de titel uit de stream.

### Added
- Versienummer + build in Instellingen (iOS + tvOS): één regel
  onderaan die live de CFBundleShortVersionString en
  CFBundleVersion van de geïnstalleerde build toont, zodat de
  draaiende build op het toestel te controleren is.

### Added
- Hub fase 2 tvOS: de Jellyfin-tab bladert nu per artiest -> album ->
  tracks (zelfde datalaag als iOS), met "alle nummers" als platte
  lijst. Homeprompt heeft één MUZIEK-ingang; de oude LOKAAL-tab
  blijft als vangnet bereikbaar. Focusbare rijen, Menu = home.

### Fixed
- Hub-Jellyfinlijsten op iOS (artiesten/albums) hadden een witte
  SwiftUI-lijstachtergrond waardoor de witte namen wit-op-wit
  verdwenen; lijsten volgen nu de terminal-achtergrond met
  namen in de themakleur en tellingen in dim.

### Added
- Jellyfin-tab op iOS bladert nu per artiest -> album -> tracks,
  met "alle nummers" als platte lijst ernaast. Tracks van een
  album komen via ParentId van de server (fallback: lokaal
  filteren). Radio en lokaal ongewijzigd.


### Added
- Jellyfin-bladeren fase 1 (datalaag): artiesten en albums worden
  uit de gepagineerde tracklijst gegroepeerd (server-hiërarchie
  /Artists+ArtistIds gaf op Jellyfin 12.0.9 geen albums terug);
  tracks per album via ParentId waar de AlbumId bekend is.
  `jellyfinTracks` pagineert nu tot de volledige bibliotheek
  in plaats van bij Limit=200 af te kappen.


### Added
- Volume-normalisatie (iOS + tvOS): zachte limiter tussen stations
  die alleen dempt (nooit versterkt), instelbaar in Instellingen.
- Crossfade bij station-/trackwissel: nieuwe bron komt in twee
  seconden zacht binnen in plaats van een harde knip (uitzetbaar).
- Wekker-radio op iOS: station + tijd kiezen in Instellingen,
  speelt op de afgesproken tijd af; lokale notificatie als
  vangnet wanneer iOS het proces heeft beëindigd.

## [ios-v0.1.14] - 2026-12-15

### Changed
- Now Playing compacter op iOS: artwork 260 -> 200pt, meter
  90 -> 70pt, wachtrij max 140 -> 100pt, tussenruimte 24 -> 14pt.
  Het hele scherm is scrollbaar als vangnet, maar past normaal
  in één beeld. Spectrum-diagnose-regel verwijderd.


### Fixed
- Spectrum-meting leest de stream nu in grotere brokken
  (32768 bytes) en slaat analysepogingen over zolang een
  vorige nog loopt, zodat de MainActor niet verstopt raakt
  en blk doorloopt (hang/herstel uit Drive).


### Fixed
- Spectrum-converter wordt na de wachtstatus gereset en krijgt
  hetzelfde pakket opnieuw aangeboden. De wachtcode alleen liet
  hem in fouttoestand hangen (blk stopte na ~1 seconde terwijl
  pkt en de muziek doorliepen).


### Fixed
- Spectrum-converter zegt nu "wacht op meer input" (eigen
  statuscode) in plaats van 0 pakketten met status 0 als de
  Input-callback leeg is. AudioConverter las het oude gedrag als
  einde van de stream en leverde na ~2 seconden niets meer,
  terwijl pakketten bleven binnenstromen.


### Fixed
- Spectrum-meters gaten nu op "speelt er iets" (isPlaying) i.p.v.
  het dode audioLevel dat sinds het verwijderen van de nep-puls
  op 0 bleef staan. Gecorrigeerd door de andere agent
  (cliamp-spectrum-gate.patch); tvOS-aanroepen idem.


### Added
- Echt spectrum via een tweede verbinding: de stream wordt apart
  opgehaald, MP3/AAC gedecodeerd naar PCM (AudioFileStream +
  AudioConverter) en daarop FFT gerekend. De AVPlayer-tap bleek
  bij live streams nooit data te leveren. Instelling
  "echt spectrum" in Instellingen -> visualizer (standaard aan;
  uit = nep-puls zonder extra dataverbruik, onthouden). De meting
  kan een fractie achterlopen op het geluid.


### Added

### Added
- Echt spectrum op iOS: audio-tap (MTAudioProcessingTap) + FFT
  (Accelerate) met 24 logaritmische banden van 40 Hz tot 16 kHz en
  zachte val. De brick meter leest nu echte banden (bas links,
  hoog rechts); de nep-puls (sinusgolf) is eruit. De analyzer zit
  in Shared, tvOS-weergave volgt later.

### Added
- Siri / App Intents op iOS: "Speel <station> in Cliamp" zoekt in
  eigen stations en favorieten, daarna in Radio Browser, en speelt
  direct af; "Pauzeer Cliamp" pauzeert. Gedeelde PlayerEngine.shared
  zodat Siri dezelfde speler bedient als de UI. Werkt na één keer
  de app openen na installatie.

### Added
- Songteksten op iOS: "tekst"-knop in Now Playing bij Jellyfin-tracks
  haalt de lyrics van de server (`/Audio/<id>/Lyrics`) in een
  terminal-sheet; zonder songtekst op de server staat er eerlijk
  "geen songtekst op de server".
- Offline downloads op iOS: download-knop (↓) in Now Playing bewaart
  het bestand in Documents/Downloads en speelt daarna lokaal, ook
  zonder netwerk. Opnieuw tikken verwijdert de download.
  ↓✓ betekent: staat offline klaar. Per nummer, nog geen heel
  album in één tik.

### Added
- tvOS parity with iOS: radio list gets eigen stations, favorites
  (★) and recent played sections on top, with "✘ startte niet" for
  stations that recently failed to start. Now Playing gains a
  favorite button (★/☆), a sleep-timer button (☾, 30 min or off),
  the "nu: …" ICY line and the buffer/reconnect status line.
  Own stations can be played on tvOS if added on iOS; adding one
  with the remote is deliberately not built.

### Added
- Queue UI on Now Playing: shuffle (`⇄`/`⇄*`) and repeat
  (`↺`/`↺*`/`↺¹`) glyph buttons next to the star/AirPlay row, green
  when on, with VoiceOver labels. Below the transport keys, a
  `$ queue (current/total)` list (max 140pt, scrollable) appears
  whenever the queue has more than one item; the current track is
  marked with ▶ and tapping a row jumps straight to it. Radio with
  a single station keeps the list hidden.


### Added
- Add your own station in the Radio Browser tab: name + stream URL
  (http/https checked, friendly error otherwise). Own stations sit
  in their own section at the top, play as their own queue, delete
  via swipe, persist across restarts, and can be favorited. Direct
  stream URL required (.m3u/.pls links are not unpacked).
- Buffer indicator: `$ bufferen…` in Now Playing while a stream
  starts or stalls, gone as soon as it plays.
- Auto-reconnect for radio: a stream hanging longer than 10 seconds
  reconnects by itself, with status line
  `$ verbinding weg — opnieuw verbinden (poging N)`. Maximum 5 tries.
- Earlier heard: the last ICY title per station is kept and shown in
  the long-press menu as "eerder: …".

### Fixed
- Mini-player close (x) now really stops playback: pauses, empties
  the queue, cancels the sleep timer and clears Now Playing, so the
  lock screen and Control Center show nothing afterwards. The
  VoiceOver label reads "stop en sluit mini-speler".

## [v0.1.23] - 2026-12-15

### Fixed
- Spectrum-meting leest de stream nu in grotere brokken
  (32768 bytes) en slaat analysepogingen over zolang een
  vorige nog loopt, zodat de MainActor niet verstopt raakt
  en blk doorloopt (hang/herstel uit Drive).


### Fixed
- Spectrum-converter wordt na de wachtstatus gereset en krijgt
  hetzelfde pakket opnieuw aangeboden. De wachtcode alleen liet
  hem in fouttoestand hangen (blk stopte na ~1 seconde terwijl
  pkt en de muziek doorliepen).


### Fixed
- Spectrum-converter zegt nu "wacht op meer input" (eigen
  statuscode) in plaats van 0 pakketten met status 0 als de
  Input-callback leeg is. AudioConverter las het oude gedrag als
  einde van de stream en leverde na ~2 seconden niets meer,
  terwijl pakketten bleven binnenstromen.


### Fixed
- Spectrum-meters gaten nu op "speelt er iets" (isPlaying) i.p.v.
  het dode audioLevel dat sinds het verwijderen van de nep-puls
  op 0 bleef staan. Gecorrigeerd door de andere agent
  (cliamp-spectrum-gate.patch); tvOS-aanroepen idem.


### Added
- Echt spectrum via een tweede verbinding: de stream wordt apart
  opgehaald, MP3/AAC gedecodeerd naar PCM (AudioFileStream +
  AudioConverter) en daarop FFT gerekend. De AVPlayer-tap bleek
  bij live streams nooit data te leveren. Instelling
  "echt spectrum" in Instellingen -> visualizer (standaard aan;
  uit = nep-puls zonder extra dataverbruik, onthouden). De meting
  kan een fractie achterlopen op het geluid.


### Added
- tvOS-weergave van het echte spectrum aangesloten: SpectrumView
  leest nu StreamSpectrum.banden (laag links, hoog rechts) in de
  strip en in Now Playing; de oude nep-profielvorm is weg.


### Added

### Added

### Added


### Added
- tvOS parity with iOS: radio list gets eigen stations, favorites
  (★) and recent played sections on top, with "✘ startte niet" for
  stations that recently failed to start. Now Playing gains a
  favorite button (★/☆), a sleep-timer button (☾, 30 min or off),
  the "nu: …" ICY line and the buffer/reconnect status line.
  Own stations can be played on tvOS if added on iOS; adding one
  with the remote is deliberately not built.

### Added
- Queue UI on Now Playing: shuffle (`⇄`/`⇄*`) and repeat
  (`↺`/`↺*`/`↺¹`) glyph buttons next to the star/AirPlay row, green
  when on, with VoiceOver labels. Below the transport keys, a
  `$ queue (current/total)` list (max 140pt, scrollable) appears
  whenever the queue has more than one item; the current track is
  marked with ▶ and tapping a row jumps straight to it. Radio with
  a single station keeps the list hidden.


### Added
- Add your own station in the Radio Browser tab: name + stream URL
  (http/https checked, friendly error otherwise). Own stations sit
  in their own section at the top, play as their own queue, delete
  via swipe, persist across restarts, and can be favorited. Direct
  stream URL required (.m3u/.pls links are not unpacked).
- Buffer indicator: `$ bufferen…` in Now Playing while a stream
  starts or stalls, gone as soon as it plays.
- Auto-reconnect for radio: a stream hanging longer than 10 seconds
  reconnects by itself, with status line
  `$ verbinding weg — opnieuw verbinden (poging N)`. Maximum 5 tries.
- Earlier heard: the last ICY title per station is kept and shown in
  the long-press menu as "eerder: …".

### Fixed
- Mini-player close (x) now really stops playback: pauses, empties
  the queue, cancels the sleep timer and clears Now Playing, so the
  lock screen and Control Center show nothing afterwards. The
  VoiceOver label reads "stop en sluit mini-speler".

## [ios-v0.1.11] - 2026-12-14

### Added
- Search in Jellyfin, local and radio lists: a `$ grep` field filters
  live on title, artist and album (favorites section included).
  No hits shows `$ grep "..." — 0 treffers`. Playback uses the
  filtered list as queue.
- Station info on long-press: context menu per row with title, artist
  or genre, album, bitrate/codec when known, and favorite on/off.
- AirPlay button (Apple's system route picker) on Now Playing, next
  to the favorite star, tinted with the theme colours.

## [ios-v0.1.10] - 2026-12-14

### Added
- VoiceOver labels on the transport glyphs (`|<<` reads as "vorige",
  `>>|` as "volgende") and on the mini-player buttons ("pauzeer" /
  "speel af", "verberg mini-speler").
- Light haptic tap on play/pause and the transport keys in Now Playing,
  and on the mini-player play/pause button.

### Changed
- Empty states in terminal style: `$ ls jellyfin/` with
  "0 nummers — controleer de server in instellingen",
  `$ radio --zoek` with "0 stations", and `$ cliamp --nu` when
  nothing is playing.

## [ios-v0.1.9] - 2026-12-13

### Added
- Favorites: swipe a row (or tap the star on Now Playing) to favorite a
  station or track. Favorites show a star in the row and get their own
  section at the top of the radio tab, playable as a separate queue —
  including stations from Radio Browser (snapshot stored as JSON in
  UserDefaults). Embedded artwork and Jellyfin tokens stay out of the
  snapshot on purpose.
- Sleep timer on Now Playing: 15/30/60 minutes with a moon icon and
  countdown, also shown in the mini-player. Volume fades out in the
  last 30 seconds, then playback pauses and volume is restored.

## [v0.1.22] - 2026-12-13

### Added
- Shared favorites store and sleep timer in PlayerEngine (the timer
  logic is available on tvOS; the favorites UI is not wired up there yet).


## [ios-v0.1.8] - 2026-12-13

### Fixed
- The mini-player floated too far above the tab bar (visible black gap).
  Bottom padding reduced from 98 to 72 so it sits directly above the
  tab bar.
- Wide station logos overflowed their tiles and the screen edge in
  lists. Artwork views now use an explicit frame + clipped() in a
  GeometryReader (mobile and tvOS).

## [v0.1.21] - 2026-12-13

### Fixed
- Wide station logos overflowed their tiles. ArtworkImage and
  TrackThumb now clip to an explicit frame (GeometryReader + clipped()).


## [ios-v0.1.7] - 2026-12-13

### Fixed
- The ICY now-playing title never appeared on any station. The probe
  counted metadata bytes as audio, so after the first metadata block
  the byte position drifted out of phase and no StreamTitle was ever
  parsed. The probe now uses a state machine (audio / metadata length /
  metadata bytes) that does not count metadata as audio. Verified live
  against Sky Radio, NPO Radio 2 and Qmusic streams.

## [v0.1.20] - 2026-12-13

### Fixed
- Same ICY parser bug as iOS: the now-playing title never showed.
  Byte counting drifted out of phase after the first ICY metadata
  block. Replaced with a state-machine parser.


## [ios-v0.1.6] - 2026-12-13

### Fixed
- Lists scrolled behind the tab bar and the floating mini-player. Lists
  now reserve bottom inset space (extra when the mini-player is visible).
- Radio Browser heading was a bold white navigation title; now the same
  `$`-monospace heading as the other screens. Transport buttons use text
  glyphs (`|<<`, `>>|`) instead of emoji.
- The `[ geen art ]` placeholder truncated in list tiles and left a big
  empty box on Now Playing. Missing art is now a themed initial tile;
  on Now Playing the brick meter fills the art box when there is no art.
  Failed artwork loads fall back to the same tile.
- Radio Browser subtitles showed country before genre and got cut off.
  Genre now comes first.
- Now Playing showed no stream metadata. Radio streams now probe ICY
  metadata: a `nu: Artiest - Titel` line, a `128 kbps · mp3 · live`
  rule, and the same title in the mini-player and system Now Playing.
- Visualizers looked like fixed staircases. Both spectrum bars and the
  brick meter now use a per-bar random walk driven by the live level.
- Small fixes: header prompt stays on one line, Jellyfin rows show
  track duration, the category chips fade out at the right edge.

## [v0.1.19] - 2026-12-13

### Fixed
- Transport buttons used emoji pictograms that broke the terminal look;
  they are now text glyphs (`|<<`, `>>|`).
- Radio streams now show ICY metadata on Now Playing (`nu: ...` and a
  `128 kbps · mp3 · live` rule) and in the system Now Playing info.
- The spectrum visualizer used a fixed wave; bars now follow a per-bar
  random walk driven by the live level.


## [ios-v0.1.5] - 2026-12-13

### Fixed
- Jellyfin tracks did not play (same bug on tvOS). The stream URL used
  `/Audio/<id>/universal`, which on Jellyfin 12.x fails with HTTP 400
  ("Guid can't be empty") when the request carries only an API key and
  no logged-in user. The stream now uses
  `/Items/<id>/Download?api_key=...`, which works with the API key alone
  and supports byte ranges for AVPlayer.

## [v0.1.18] - 2026-12-13

### Fixed
- Jellyfin tracks did not play (same bug as iOS). Stream URL switched
  from `/Audio/<id>/universal` to `/Items/<id>/Download?api_key=...`;
  the universal endpoint requires a logged-in user and rejects the
  API-key-only requests AVPlayer makes (HTTP 400 on Jellyfin 12.x).


## [ios-v0.1.4] - 2026-12-13

### Fixed
- Saving Jellyfin settings gave no feedback, and a failed Jellyfin load
  showed an empty list with no explanation. Settings now shows a spinner
  while saving/refreshing, verifies the values were actually stored, and
  reports success (with the track count) or the real error. The Jellyfin
  tab shows a loading spinner while fetching and a clear error panel
  (server address, keys, HTTP/network error) instead of a silent empty list.


## [ios-v0.1.3] - 2026-12-13

### Fixed
- The mini-player floated too far above the tab bar. Reduced the bottom
  padding so it sits just above the tab bar (Jellyfin/Settings stay reachable).
- The mobile Settings screen had no field for the Jellyfin API key
  (X-Emby-Token). Added the api-sleutel field; saving now persists server,
  access token and API key together, and clearing removes both tokens.

## [v0.1.17] - 2026-12-13

### Fixed
- No tvOS changes in this release; the build only carried the CliampMobile
  scaling fix (see [ios-v0.1.1]). The split into per-app releases starts here:
  tv releases use `v*` tags, iOS releases use `ios-v*` tags.

## [ios-v0.1.2] - 2026-12-13

### Fixed
- Radio Browser (and the other list screens) did not recolour when the theme
  changed in Settings. The screens read `Term.*` but never observed
  `ThemeStore`, so SwiftUI kept the old colours until the view was rebuilt.
  All mobile screens now observe the shared theme store.
- The mini-player overlay sat on top of the tab bar, so Jellyfin and Settings
  were unreachable while music played. It now floats above the tab bar and
  has its own close button (music keeps playing).

## [ios-v0.1.1] - 2026-12-13

### Fixed
- **Mobile app scaled like an old iPhone** — the 0.1.16 install shipped without
  a launch storyboard and without supported orientations, so iOS ran it in
  compatibility mode at iPhone 5 size. 0.1.1 includes a valid launch
  storyboard (Xcode template), portrait/landscape orientations (all four on
  iPad) and full-screen, so it fills modern iPhone and iPad screens.

## [ios-v0.1.0] - 2026-12-13

### Added
- First iOS release: CliampMobile for iPhone/iPad in the Kleeamp design
  language (hairline rows, mechanical keys, brick-meter visualizer),
  sharing providers/player/themes with CliampTV via `Shared/`.
- Note: 0.1.0 was published inside the combined v0.1.16/v0.1.17 releases;
  from here on iOS releases use their own `ios-v*` tags and versions.

## [v0.1.16] - 2026-12-13

### Added
- **iOS client `CliampMobile`** (iPhone/iPad, universal) as a second target in
  this repo, following the Kleeamp design language: hairline rows instead of
  cards, lowercase copy, mechanical keys that physically depress, a brick meter
  visualizer with peak markers, and striped placeholder art. Screens: Radio
  Browser (search, genre/country chips, paging), Radio favourites (the ten
  stations), Jellyfin, Local files, Settings (themes + Jellyfin server/token)
  and Now Playing with transport keys. Shared logic (providers, player, themes,
  station logos) lives in `Shared/` and is used by both apps.
- `LICENSE` in the kleeamp form (modified MIT: use and modify for yourself;
  no distributing, selling or sublicensing) and `CONTRIBUTING.md` describing
  how to build and contribute via pull requests.

## [v0.1.15] - 2026-12-13

### Added
- **Radio Browser** — search and browse roughly 68,000 stations from
  radio-browser.info by name, genre tag (pop, rock, jazz, classical, dance,
  lofi, chill, 80s) or country (Netherlands, Germany, France, United States),
  plus top-clicked and top-rated lists. Results load in pages of 60, with
  favicons as artwork in the list and in Now Playing. Broken streams are
  filtered out. The existing ten favourite stations stay as the RADIO tab.

## [v0.1.14] - 2026-12-13

### Changed
- Lab IP removed from the default settings: the default Jellyfin server is now
  `http://localhost:8096`; enter your own server in Settings. The Jellyfin token
  stays only on the Apple TV (UserDefaults), never in the repo.
- README refreshed to the real feature set, with header logo and screenshots.

### Added
- **GitHub release pipeline hardened** — pinned XcodeGen, tag/version check
  against `project.yml`, and an IPA content check (app icon/Top Shelf plus all
  ten station logos) before a release is published.

## [v0.1.13] - 2026-12-13

### Fixed
- **Jellyfin playback had no sound** — the stream URL went out without a token.
  AVPlayer cannot set an Authorization header, so Jellyfin never handed out the
  stream. The token now travels as `api_key` in the stream URL.
- **Album art did not load** — covers now come from the album image (`AlbumId`,
  400x400, token in the URL) with the track cover as fallback.
- **Remote play/pause did nothing** — the Siri Remote commands (play, pause,
  toggle, next, previous) are now explicitly enabled in
  `MPRemoteCommandCenter`; the handlers already existed.

## [v0.1.12] - 2026-12-13

### Fixed
- Menu button in the list screens (Radio, Local, Jellyfin) closed the app
  instead of going home. The shared list screen now catches the Menu button
  itself (`tab = -1`), with a "menu = back to home" hint above every list.

## [v0.1.11] - 2026-12-13

### Fixed
- The `NU SPEELT` strip on home was tap-only and unreachable with the Siri
  Remote. It is now a focusable button that opens Now Playing.
- Re-selecting the currently playing station restarted the stream. `play()`
  now reuses the running item when the track is the same (resume if paused).

## [v0.1.10] - 2026-12-13

### Changed
- Default theme is now **Soft green (Linux)** instead of the bright terminal
  green. Terminal green, Amber, Blue and Purple remain available in Settings.
- Spectrum bars now reach higher (about 2.2x) with a middle profile and an
  amber peak marker per bar that rises fast and falls slowly.

## [v0.1.9] - 2026-12-13

### Added
- **Spectrum visualizer** — old-school bars in Now Playing (32) and on the home
  strip (18), in the chosen theme colour, animating only while music plays.
  tvOS has no audio tap for a true spectrum analysis, so the level is a calm
  pulse synced to playback tempo; the audio route itself is untouched.

## [v0.1.8] - 2026-12-13

### Added
- **Theme picker in Settings** — five palettes (Terminal green, Soft green,
  Amber, Blue, Purple) with preview swatches. The whole app recolours live
  and the choice is stored on the device.

## [v0.1.7] - 2026-12-13

### Fixed
- Station logos did not show (music note instead, e.g. Radio 10 in Now Playing).
  The code looked for the logo PNGs in a `stations` subfolder, but XcodeGen
  flattens that folder into the bundle root. Lookup now happens without a subfolder.

## [v0.1.6] - 2026-12-13

### Added
- **Artwork everywhere** — station logos for all ten radio stations in the list,
  on the home strip and large in Now Playing; Jellyfin covers loaded with the
  token header; local files show title/artist/album/cover from embedded metadata.
  Artwork is also published to the system Now Playing info.

## [v0.1.5] - 2026-12-13

### Added
- **Jellyfin settings screen** — enter server address, access token and API key
  in the app; stored as JSON in UserDefaults on the Apple TV. Empty token headers
  are no longer sent, and the Jellyfin list refreshes right after saving.

## [v0.1.4] - 2026-12-13

### Added
- **App logo, icon and Top Shelf** — the Cliamp terminal window inside a TV
  outline with antennas, in app green on black, as a layered imagestack following
  the chiaki-tvos pattern. Generation scripts live in `scripts/`.
- Fixed version field: the IPA now reports its real version instead of 1.0.

## [v0.1.3] - 2026-12-13

### Added
- Radio list extended to ten stations from the Linux Cliamp Radio playlist;
  all ten streams verified live.

## [v0.1.2] - 2026-12-13

### Fixed
- Menu button in Now Playing returned home again (was an empty `onExitCommand`
  without a tab binding).

## [v0.1.1] - 2026-12-13

### Added
- Background audio (`UIBackgroundModes: audio`), `AVAudioSession` playback and
  system Now Playing info. A `NU SPEELT` strip on home opens the controls, and
  starting a track jumps straight there.

## [v0.1.0] - 2026-12-13

### Added
- First terminal-style player for tvOS: Radio (fixed stream list), Local files
  (Documents folder) and Jellyfin (own server), Siri Remote control, installed
  on both Apple TVs via atvloadly.
