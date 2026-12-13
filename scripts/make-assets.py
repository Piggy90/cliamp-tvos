#!/usr/bin/env python3
"""Schrijf de Contents.json-bestanden in de chiaki-structuur en valideer de PNG-maten.

Structuur (zelfde als chiaki-tvos):
  App Icon & Top Shelf Image.brandassets/
    Contents.json
    App Icon.imagestack/           (400x240 @1x, 800x480 @2x)
      Front/Middle/Back.imagestacklayer/Content.imageset/*.png
    App Icon - App Store.imagestack (1280x768 @1x)
    Top Shelf Image.imageset       (3840x1440 @2x, 1920x720 @1x)
    Top Shelf Image Wide.imageset  (4640x1440 @2x, 2320x720 @1x)
"""
import json
import struct
from pathlib import Path

OUT = Path(__file__).parent / "uit" / "App Icon & Top Shelf Image.brandassets"
INFO = {"author": "xcode", "version": 1}


def png_size(p: Path):
    d = p.open("rb").read(24)
    return struct.unpack(">II", d[16:24])


def write(p: Path, obj, prefix=""):
    p.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(obj, indent=2) if prefix == "brand" else json.dumps(obj)
    p.write_text(text + "\n", encoding="utf-8")
    print("schreef", p)


def imagestack(name: str, maten):
    stack = OUT / f"{name}.imagestack"
    for laag in ("Front", "Middle", "Back"):
        low = laag.lower()
        layer = stack / f"{laag}.imagestacklayer"
        images = []
        for scale_name, _ in maten:
            fn = f"{low}@{scale_name}.png"
            images.append({"filename": fn, "idiom": "tv", "scale": scale_name})
        write(layer / "Content.imageset" / "Contents.json",
              {"images": images, "info": INFO})
        write(layer / "Contents.json", {"info": INFO})
    write(stack / "Contents.json",
          {"info": INFO, "layers": [{"filename": f"{l}.imagestacklayer"}
                                     for l in ("Front", "Middle", "Back")]})


def imageset(name: str, bestand: str):
    iset = OUT / f"{name}.imageset"
    write(iset / "Contents.json",
          {"images": [{"filename": f"{bestand}@1x.png", "idiom": "tv", "scale": "1x"},
                      {"filename": f"{bestand}@2x.png", "idiom": "tv", "scale": "2x"}],
           "info": INFO})


def main():
    write(OUT / "Contents.json", {
        "assets": [
            {"filename": "App Icon - App Store.imagestack", "idiom": "tv",
             "role": "primary-app-icon", "size": "1280x768"},
            {"filename": "App Icon.imagestack", "idiom": "tv",
             "role": "primary-app-icon", "size": "400x240"},
            {"filename": "Top Shelf Image Wide.imageset", "idiom": "tv",
             "role": "top-shelf-image-wide", "size": "2320x720"},
            {"filename": "Top Shelf Image.imageset", "idiom": "tv",
             "role": "top-shelf-image", "size": "1920x720"},
        ], "info": INFO}, prefix="brand")

    imagestack("App Icon", [("1x", "400x240"), ("2x", "800x480")])
    imagestack("App Icon - App Store", [("1x", "1280x768")])
    imageset("Top Shelf Image", "top-shelf-image")
    imageset("Top Shelf Image Wide", "top-shelf-image-wide")

    print("\nvalidatie:")
    ok = True
    verwacht = {
        "App Icon.imagestack/Front.imagestacklayer/Content.imageset/front@1x.png": (400, 240),
        "App Icon.imagestack/Front.imagestacklayer/Content.imageset/front@2x.png": (800, 480),
        "App Icon.imagestack/Middle.imagestacklayer/Content.imageset/middle@1x.png": (400, 240),
        "App Icon.imagestack/Back.imagestacklayer/Content.imageset/back@1x.png": (400, 240),
        "App Icon - App Store.imagestack/Front.imagestacklayer/Content.imageset/front@1x.png": (1280, 768),
        "Top Shelf Image.imageset/top-shelf-image@1x.png": (1920, 720),
        "Top Shelf Image.imageset/top-shelf-image@2x.png": (3840, 1440),
        "Top Shelf Image Wide.imageset/top-shelf-image-wide@1x.png": (2320, 720),
        "Top Shelf Image Wide.imageset/top-shelf-image-wide@2x.png": (4640, 1440),
    }
    for rel, size in verwacht.items():
        p = OUT / rel
        got = png_size(p) if p.exists() else None
        status = "OK" if got == size else "FOUT"
        if got != size:
            ok = False
        print(f"  {status} {rel}: {got} (verwacht {size})")
    print("alle maten kloppen" if ok else "AFWIJKING in maten, zie hierboven")


if __name__ == "__main__":
    main()
