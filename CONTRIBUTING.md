# Contributing to CliampTV / CliampMobile

Thanks for your interest. CliampTV (Apple TV) and CliampMobile (iPhone/iPad)
share most logic in `Shared/`; each app has its own UI on top. Contributions are
welcome via issues and pull requests.

## Ground rules

- Read [LICENSE](LICENSE) first. In short: use and modify for yourself is fine;
  redistributing copies or modified versions is not. The maintainer is the only
  source of copies. If you fork to propose a change, open a pull request instead
  of publishing your fork.
- No tokens, passwords, private addresses or personal data in code, commits or
  screenshots. The Jellyfin token is entered on the device and stored only there
  (UserDefaults); it must never appear in the repo.
- Keep changes focused: one issue, one pull request where possible.

## Build locally

You need macOS with Xcode 16+ (tvOS 17 / iOS 17 SDKs) and
[XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project CliampTV.xcodeproj -target CliampTV \
  -configuration Release -sdk appletvos \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
xcodebuild -project CliampTV.xcodeproj -target CliampMobile \
  -configuration Release -sdk iphoneos \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```

Pushes to `main` do not build in CI (runner minutes). Open a pull request to
trigger a build, or run the **tvOS** workflow manually (Actions → tvOS →
Run workflow) to get the unsigned IPAs as artefacts.

## Making a change

1. Open an issue first for anything larger than a typo or a one-line fix, so we
   can agree on the approach before you invest time.
2. Fork, branch from `main`, and keep the diff reviewable.
3. Shared logic (providers, player, themes, models) goes in `Shared/` so both
   apps benefit. tvOS-only and iOS-only UI stays in its own target folder.
4. Follow the house style: monospace terminal look, hairlines over cards,
   lowercase labels, one accent colour at a time (see `TerminalTheme.swift`).
   The iOS client follows the Kleeamp design rules (cliamp/kleeamp `docs/design.md`).
5. Update `CHANGELOG.md` under an `## [Unreleased]` heading with your change.
   Release notes on GitHub are generated from these sections, so a missing
   section blocks the release on purpose.
6. Version numbers (`project.yml`: `MARKETING_VERSION` and
   `CFBundleShortVersionString`, plus `Info.plist`) only move at release
   time, when the maintainer tags. Between releases, work keeps the
   current version and commits stack up; add changelog entries to the
   running `## [Unreleased]` section instead of opening a new section
   per fix. Intermediate test builds that go to a device use a raised
   build number (`CURRENT_PROJECT_VERSION`), not a new version.
7. The ESign source (`docs/apps.json`) is updated by the release workflow
   itself (`scripts/esign-sync.py`); do not edit it by hand.
   Raw link: https://raw.githubusercontent.com/Piggy90/cliamp-tvos/main/docs/apps.json

## Pull requests

- Describe what changed and why, and how you tested it (device or simulator,
  what you played/opened).
- CI must build both targets green, including the IPA content checks
  (app icon/Top Shelf, station logos) in `.github/workflows/tvos.yml`.
- Expect feedback on scope and style; small, focused PRs merge fastest.

## Reporting bugs

Include: app (TV or Mobile), version, Apple TV/iPhone model and tvOS/iOS
version, what you tapped, and what happened instead. Jellyfin details are
welcome without any token or password in the report.
