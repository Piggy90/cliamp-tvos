#!/usr/bin/env python3
"""Werk docs/apps.json (ESign-bron) bij na een release.

Voegt een nieuwste-versieblok toe bovenaan de versions-lijst van de app
en trekt de losse app-niveauvelden (version, versionDate,
versionDescription, downloadURL, size, sha256) gelijk met dat blok.
ESign leest de app-niveauvelden voor de weergave; alleen de lijst
bijwerken laat ESign op de oude versie staan.

Gebruik: scripts/esign-sync.py <bundle_id> <versie> <ipa-pad> <download-url> <beschrijving>
Of met env: ESIGN_BUNDLE, ESIGN_VERSIE, ESIGN_IPA, ESIGN_DOWNLOAD_URL, ESIGN_BESCHRIJVING.
Deterministisch: dezelfde invoer geeft dezelfde uitvoer (geen datums uit de klok;
ESIGN_DATUM is de commitdatum van de tag, zonder die variabele de vorige datum).
"""
import hashlib, json, os, pathlib, sys

REPO = pathlib.Path(__file__).resolve().parent.parent
APPS_JSON = REPO / "docs" / "apps.json"


def lees_args():
    if len(sys.argv) == 6:
        return sys.argv[1:6]
    keys = ["ESIGN_BUNDLE", "ESIGN_VERSIE", "ESIGN_IPA", "ESIGN_DOWNLOAD_URL", "ESIGN_BESCHRIJVING"]
    vals = [os.environ.get(k) for k in keys]
    if all(vals):
        return vals
    print("Gebruik: esign-sync.py <bundle_id> <versie> <ipa-pad> <download-url> <beschrijving>", file=sys.stderr)
    sys.exit(2)


def main():
    bundle, versie, ipa_pad, download_url, beschrijving = lees_args()
    ipa = pathlib.Path(ipa_pad)
    data = ipa.read_bytes()
    size = len(data)
    sha = hashlib.sha256(data).hexdigest()

    bron = json.loads(APPS_JSON.read_text())
    for app in bron["apps"]:
        if app.get("bundleIdentifier") != bundle:
            continue
        versies = [v for v in app["versions"] if v.get("version") != versie]
        oud = versies[0] if versies else {}
        nieuw = {
            "version": versie,
            "date": os.environ.get("ESIGN_DATUM") or oud.get("date", "2026-12-14T00:00:00Z"),
            "localizedDescription": beschrijving,
            "downloadURL": download_url,
            "size": size,
            "sha256": sha,
            "minOSVersion": oud.get("minOSVersion", "17.0"),
        }
        app["versions"] = [nieuw] + versies
        # App-niveau gelijk trekken: dit is wat ESign toont.
        app["version"] = nieuw["version"]
        app["versionDate"] = nieuw["date"]
        app["versionDescription"] = nieuw["localizedDescription"]
        app["downloadURL"] = nieuw["downloadURL"]
        app["size"] = nieuw["size"]
        app["sha256"] = nieuw["sha256"]
        print(f"{bundle}: versie {versie} bovenaan, app-niveau gelijkgetrokken (size {size})")
        break
    else:
        print(f"::error::Bundle {bundle} niet gevonden in docs/apps.json", file=sys.stderr)
        sys.exit(1)

    APPS_JSON.write_text(json.dumps(bron, indent=2, ensure_ascii=False) + "\n")
    print("docs/apps.json bijgewerkt")


if __name__ == "__main__":
    main()
