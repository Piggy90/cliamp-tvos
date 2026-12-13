#!/usr/bin/env python3
"""CliampTV-logo: Cliamp-terminalvenster in een tv-vorm, app-groen op zwart.

Opbouw (1280x768 master, daarna schalen naar het chiaki-patroon):
- Back:   donker canvas met scanline-achtige regels (Term.stijl).
- Middle: tv-omtrek (schermrand, antennes, voet) in groen, transparant.
- Front:  bronlogo (wit-op-transparant) in app-groen, transparant,
          gecentreerd in het tv-scherm.
Top Shelf: zelfde lagen op een breed canvas 4640x1440, midden uitgesneden.
"""
import subprocess
from pathlib import Path

HERE = Path(__file__).parent
SRC = HERE / "cliamp-bron.png"
GREEN = "#33F259"   # Term.green (0.20, 0.95, 0.35)
BG = "#050D05"      # tussen Term.bg zwart en Term.panel (0.02, 0.05, 0.02)
OUT = HERE / "uit"


def run(cmd):
    print("+", " ".join(str(c) for c in cmd))
    subprocess.run([str(c) for c in cmd], check=True)


def tint_green():
    """Bron (wit-op-transparant) -> app-groen, alpha-vorm behouden."""
    logo = HERE / "logo-groen.png"
    # -tint behoudt de interne details (gecontroleerd met show-image.py);
    # een alpha-masker maakt er een massief blok van.
    run(["magick", SRC, "-fill", GREEN, "-tint", "100", logo])


def tv_layer(w, h):
    tv = HERE / f"tv-{w}x{h}.png"
    sx, sy, sw, sh = int(w*0.148), int(h*0.195), int(w*0.703), int(h*0.651)
    cx = w // 2
    lx, rx = int(w*0.336), int(w*0.664)
    fy = int(h*0.898)
    draw = (f"stroke {GREEN} stroke-width {max(8, w//80)} fill none "
            f"roundrectangle {sx},{sy} {sx+sw},{sy+sh} {max(12, w//45)},{max(12, w//45)} "
            f"line {cx},{int(h*0.086)} {lx},{sy} line {cx},{int(h*0.086)} {rx},{sy} "
            f"line {cx},{sy+sh} {cx},{fy} "
            f"line {cx-int(w*0.078)},{fy} {cx+int(w*0.078)},{fy} "
            f"fill {GREEN} "
            f"circle {cx},{int(h*0.086)} {cx+max(10, w//58)},{int(h*0.086)} "
            f"circle {lx},{sy} {lx+max(10, w//58)},{sy} "
            f"circle {rx},{sy} {rx+max(10, w//58)},{sy}")
    run(["magick", "-size", f"{w}x{h}", "xc:none", "-draw", draw, tv])
    return tv


def back_layer(w, h):
    back = HERE / f"back-{w}x{h}.png"
    # donker canvas + subtiele horizontale regels (scanline-gevoel uit de app)
    run(["magick", "-size", f"{w}x{h}", f"xc:{BG}",
         "-fill", "#0A1A0A", "-draw", "rectangle 0,0 0,0", back])
    lines = []
    step = max(6, h // 48)
    for y in range(0, h, step):
        lines.append(f"line 0,{y} {w},{y}")
    run(["magick", back, "-stroke", "#0D210D", "-strokewidth", "1",
         "-draw", " ".join(lines), back])
    run(["magick", back, "-fill", BG, back])
    return back


def front_layer(w, h):
    front = HERE / f"front-{w}x{h}.png"
    size = int(h * 0.73)
    run(["magick", HERE / "logo-groen.png", "-resize", f"{size}x{size}", front])
    return front


def composite(w, h, back, mid, front):
    dst = HERE / f"master-{w}x{h}.png"
    run(["magick", back, mid, "-composite", "-gravity", "center",
         front, "-composite", dst])
    return dst


def scale(src: Path, dst: Path, size: str):
    dst.parent.mkdir(parents=True, exist_ok=True)
    run(["magick", src, "-resize", f"{size}!", dst])


def crops(wide: Path, dst_dir: Path):
    """Top Shelf uit het brede master: midden 3840x1440 (@2x) en 4640x1440 (@2x breed)."""
    for naam, breedte, bestand in (("Top Shelf Image", 1920, "top-shelf-image"),
                                   ("Top Shelf Image Wide", 2320, "top-shelf-image-wide")):
        iset = dst_dir / f"{naam}.imageset"
        iset.mkdir(parents=True, exist_ok=True)
        run(["magick", wide, "-gravity", "center", "-crop", f"{breedte*2}x1440+0+0",
             "+repage", iset / f"{bestand}@2x.png"])
        run(["magick", iset / f"{bestand}@2x.png", "-resize", "50%",
             iset / f"{bestand}@1x.png"])


def main():
    tint_green()
    out = OUT / "App Icon & Top Shelf Image.brandassets"

    # --- Iconen: lagen per formaat apart schalen (chiaki-patroon) ---
    for stack, maten in (("App Icon", (("1x", "400x240"), ("2x", "800x480"))),
                         ("App Icon - App Store", (("1x", "1280x768"),))):
        back = back_layer(1280, 768)
        mid = tv_layer(1280, 768)
        front = front_layer(1280, 768)
        for laag, src in (("Back", back), ("Middle", mid), ("Front", front)):
            low = laag.lower()
            iset = (out / f"{stack}.imagestack" / f"{laag}.imagestacklayer"
                    / "Content.imageset")
            for scale_name, size in maten:
                scale(src, iset / f"{low}@{scale_name}.png", size)

    # --- Top Shelf: breed master 4640x1440, lagen samengesteld ---
    back = back_layer(4640, 1440)
    mid = tv_layer(4640, 1440)
    front = front_layer(4640, 1440)
    wide_back = HERE / "topshelf-back.png"
    run(["magick", back, mid, "-composite", "-gravity", "center", front,
         "-composite", HERE / "topshelf-master.png"])
    crops(HERE / "topshelf-master.png", out)

    # controle: samengesteld icoon
    comp = composite(1280, 768, back_layer(1280, 768), tv_layer(1280, 768),
                     front_layer(1280, 768))
    run(["magick", "identify", comp])
    print("OK:", out)


if __name__ == "__main__":
    main()
