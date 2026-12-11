#!/usr/bin/env python3
"""Import AI-generated character art (magenta background) into game-ready sprites.

Input:  <src>/<skin_id>/{idle,idle_b,pull,fidget,splash}.png   (any size, #FF00FF background)
Output: Sources/NotchFish/Resources/Skins/<skin_id>/<frame>.png
        - strip frames (idle, idle_b, pull, fidget): SPRITE x SPRITE px, all frames of a skin share ONE crop
          so they stay aligned; bottom-anchored (dock at the bottom), horizontally centered.
        - splash.png: SPLASH x SPLASH px (celebration popup art).
        - preview.png: 4x nearest upscale contact strip for quick eyeballing.

Usage: python3 scripts/import_art.py <src_dir> [--sprite 64] [--splash 256] [--colors 32]
Needs Pillow.
"""
import argparse
import os
import sys

from PIL import Image

STRIP_FRAMES = ["idle", "idle_b", "pull", "fidget"]
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_ROOT = os.path.join(REPO, "Sources", "NotchFish", "Resources", "Skins")


def key_magenta(img: Image.Image) -> Image.Image:
    """Chroma-key #FF00FF (tolerant to JPEG noise) and kill magenta fringes."""
    img = img.convert("RGBA")
    px = img.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            magenta = min(r, b) - g          # high when r,b high and g low
            if magenta > 90 and r > 150 and b > 150:
                px[x, y] = (0, 0, 0, 0)
            elif magenta > 40 and r > 120 and b > 120:
                # fringe: desaturate towards neighbours by removing the magenta cast
                px[x, y] = (int(r * 0.6), g, int(b * 0.6), a)
    return img


def bbox(img: Image.Image):
    return img.getchannel("A").point(lambda v: 255 if v > 40 else 0).getbbox()


def union(boxes):
    boxes = [b for b in boxes if b]
    return (min(b[0] for b in boxes), min(b[1] for b in boxes),
            max(b[2] for b in boxes), max(b[3] for b in boxes))


def pixelize(img: Image.Image, size: int, colors: int, anchor_bottom: bool) -> Image.Image:
    """Fit into size×size keeping aspect, box-downsample, hard alpha, palette-quantize."""
    w, h = img.size
    scale = size / max(w, h)
    nw, nh = max(1, round(w * scale)), max(1, round(h * scale))
    small = img.resize((nw, nh), Image.BOX)
    # hard alpha (pixel art has no semi-transparency)
    a = small.getchannel("A").point(lambda v: 255 if v >= 110 else 0)
    # Un-premultiply-ish: composite semi-transparent edge pixels over their own color (not black),
    # and build the palette from OPAQUE pixels only so the background doesn't steal palette slots.
    rgb = Image.new("RGB", small.size)
    rgb.paste(small.convert("RGB"))
    opaque = [p for p, al in zip(rgb.getdata(), a.getdata()) if al]
    if opaque:
        sample = Image.new("RGB", (len(opaque), 1))
        sample.putdata(opaque)
        pal = sample.quantize(colors=colors, method=Image.Quantize.MAXCOVERAGE, dither=Image.Dither.NONE)
        q = rgb.quantize(palette=pal, dither=Image.Dither.NONE).convert("RGB")
    else:
        q = rgb
    q.putalpha(a)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    x = (size - nw) // 2
    y = size - nh if anchor_bottom else (size - nh) // 2
    canvas.paste(q, (x, y), q)
    return canvas


def process_skin(src: str, skin: str, sprite: int, splash: int, colors: int) -> list:
    d = os.path.join(src, skin)
    out = os.path.join(OUT_ROOT, skin)
    os.makedirs(out, exist_ok=True)
    made = []

    frames = {}
    for f in STRIP_FRAMES:
        p = os.path.join(d, f + ".png")
        if os.path.exists(p):
            frames[f] = key_magenta(Image.open(p))
    if frames:
        crop = union([bbox(im) for im in frames.values()])
        pad = 4
        crop = (max(0, crop[0] - pad), max(0, crop[1] - pad), crop[2] + pad, crop[3] + pad)
        sprites = {}
        for f, im in frames.items():
            s = pixelize(im.crop(crop), sprite, colors, anchor_bottom=True)
            s.save(os.path.join(out, f + ".png"))
            sprites[f] = s
            made.append(f)
        # contact strip for eyeballing
        strip = Image.new("RGBA", (sprite * len(sprites) * 4, sprite * 4), (14, 22, 34, 255))
        for i, (f, s) in enumerate(sprites.items()):
            big = s.resize((sprite * 4, sprite * 4), Image.NEAREST)
            strip.paste(big, (i * sprite * 4, 0), big)
        strip.save(os.path.join(out, "preview.png"))

    p = os.path.join(d, "splash.png")
    if os.path.exists(p):
        im = key_magenta(Image.open(p))
        im = im.crop(bbox(im))
        pixelize(im, splash, colors + 16, anchor_bottom=False).save(os.path.join(out, "splash.png"))
        made.append("splash")
    return made


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("--sprite", type=int, default=64)
    ap.add_argument("--splash", type=int, default=256)
    ap.add_argument("--colors", type=int, default=32)
    args = ap.parse_args()
    skins = sorted(n for n in os.listdir(args.src) if os.path.isdir(os.path.join(args.src, n)))
    for skin in skins:
        made = process_skin(args.src, skin, args.sprite, args.splash, args.colors)
        print(f"{skin:16s} {', '.join(made) if made else '(no frames)'}")


if __name__ == "__main__":
    sys.exit(main())
