#!/usr/bin/env python3
"""Skin authoring tool: pixel grids -> frames -> (a) preview PNGs (pure python), (b) generated Swift.

Run: python3 gen.py [--swift OUT.swift] [--png OUTDIR]
Grids: 14x14, top row first, facing RIGHT. '.' = clear.
"""
import sys, zlib, struct, os

W = H = 14
OUTLINE = 0x14141C

def rows_ok(name, g):
    assert len(g) == H, f"{name}: {len(g)} rows"
    for i, r in enumerate(g):
        assert len(r) == W, f"{name}: row {i} has {len(r)} cols: {r!r}"

# ---------- transforms ----------
def sink(g, upto):
    """Rows 0..upto shift down by one (row 0 becomes empty, old row `upto` is dropped)."""
    g = list(g)
    return ["." * W] + g[0:upto] + g[upto + 1:]

def rise(g, upto):
    """Rows 1..upto shift up by one; row `upto` duplicated (inhale)."""
    g = list(g)
    return g[1:upto + 1] + [g[upto]] + g[upto + 1:]

def shift_cols(row, dx):
    if dx > 0:
        return ("." * dx + row)[:W]
    if dx < 0:
        return (row[-dx:] + "." * (-dx))
    return row

def lean(g, rows, dx):
    return [shift_cols(r, dx) if i in rows else r for i, r in enumerate(g)]

def sub(g, old, new):
    return [r.replace(old, new) for r in g]

def put(g, patches):
    """patches: {row: string} full-row overrides, or (row, col, text) partial writes."""
    g = list(g)
    if isinstance(patches, dict):
        for k, v in patches.items():
            g[k] = v
    else:
        for (r, c, t) in patches:
            row = list(g[r])
            for i, ch in enumerate(t):
                if ch != "?":
                    row[c + i] = ch
            g[r] = "".join(row)
    return g

def compose(*fs):
    def f(g):
        for fn in fs:
            g = fn(g)
        return g
    return f

# ---------- skins ----------
SKINS = []

def skin(id, palette, base, eye="e", blink=None, neck=6, chest=7, pull_rows=None, hand=(12, 8),
         idle_extra=None, fidgets=(), blink_fn=None, nod_fn=None, pull_fn=None):
    rows_ok(id + ".base", base)
    blink_frame = blink_fn(base) if blink_fn else sub(base, eye, blink)
    nod = nod_fn(base) if nod_fn else sink(base, neck)
    idle = [base, rise(base, chest)] if idle_extra is None else [base] + [f(base) for f in idle_extra]
    pr = pull_rows if pull_rows is not None else range(0, hand[1])
    pull = pull_fn(base) if pull_fn else lean(base, pr, -1)
    fz = []
    for seq in fidgets:
        frames = [f(base) for f in seq]
        fz.append(frames)
    all_frames = {"idle": idle, "blink": [blink_frame], "pull": [pull], "nod": [nod]}
    for k, v in all_frames.items():
        for i, g in enumerate(v):
            rows_ok(f"{id}.{k}{i}", g)
    for j, seq in enumerate(fz):
        for i, g in enumerate(seq):
            rows_ok(f"{id}.fidget{j}.{i}", g)
    pal = {"k": OUTLINE}
    pal.update(palette)
    for frames in [idle, [blink_frame], [pull], [nod]] + fz:
        for g in frames:
            for r in g:
                for ch in r:
                    if ch != "." and ch not in pal:
                        raise SystemExit(f"{id}: char {ch!r} missing from palette")
    SKINS.append(dict(id=id, palette=pal, idle=idle, blink=blink_frame, pull=pull, nod=nod,
                      fidgets=fz, hand=(hand[0], H - 1 - hand[1])))

# 1. Old Angler — straw hat, red shirt, on an upturned bucket.
skin("angler",
     {"h": 0xF2C14E, "H": 0xC9962E, "s": 0xF1C9A5, "S": 0xD9A27E, "e": 0x101018, "E": 0xC98F6B,
      "o": 0xE0574A, "O": 0xB03A33, "p": 0x3D5A9E, "l": 0x4A3428, "b": 0x7C8DA6, "B": 0x56657C,
      "w": 0xFFFFFF, "c": 0x8B5A2B, "t": 0x9AD7FF},
     [
      "..............",
      ".....hhhh.....",
      "....hHHHHh....",
      "..hhhhhhhhhh..",
      ".....ssseSs...",
      ".....ssssS....",
      "......sss.....",
      ".....ooooo....",
      "....oooOoooss.",
      "....ooOooo....",
      "....ppppppp...",
      "....pppppppp..",
      "....bbbb...pp.",
      "....bBBb..lll.",
     ],
     blink="E", neck=6, chest=7, hand=(12, 8),
     fidgets=[
         # scratch head: hand leaves the rod for a moment
         [lambda g: put(g, {8: "....oooOooo...", 3: "..hhhhhhhhhhs."}),
          lambda g: put(g, {8: "....oooOooo...", 3: "..hhhhhhhhhs..", 2: "....hHHHHhs..."}),
          lambda g: put(g, {8: "....oooOooo...", 3: "..hhhhhhhhhhs."}),
          lambda g: g],
         # sip from a flask (c)
         [lambda g: put(g, [(5, 10, "c")]),
          lambda g: put(sink(g, 1), [(5, 10, "cc")]),
          lambda g: put(g, [(5, 10, "c")]),
          lambda g: g],
         # adjusts hat
         [lambda g: rise(g, 3), lambda g: rise(rise(g, 3), 2), lambda g: rise(g, 3), lambda g: g],
     ])

# ---------- PNG ----------
def png(path, w, h, pix):
    raw = b"".join(b"\x00" + bytes(pix[y * w * 3:(y + 1) * w * 3]) for y in range(h))
    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) \
        + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    open(path, "wb").write(data)

class Canvas:
    def __init__(self, w, h, bg=(10, 18, 30)):
        self.w, self.h = w, h
        self.p = list(bg) * (w * h)
    def rect(self, x, y, w, h, c):
        for yy in range(max(0, y), min(self.h, y + h)):
            for xx in range(max(0, x), min(self.w, x + w)):
                i = (yy * self.w + xx) * 3
                self.p[i:i + 3] = c
    def grid(self, g, pal, x, y, s):
        for r, row in enumerate(g):
            for c, ch in enumerate(row):
                if ch == ".":
                    continue
                hx = pal[ch]
                self.rect(x + c * s, y + r * s, s, s, ((hx >> 16) & 255, (hx >> 8) & 255, hx & 255))
    def save(self, path):
        png(path, self.w, self.h, self.p)

def frames_of(sk):
    out = [("idle", g) for g in sk["idle"]] + [("blink", sk["blink"]), ("nod", sk["nod"]), ("pull", sk["pull"])]
    for j, seq in enumerate(sk["fidgets"]):
        out += [(f"f{j}", g) for g in seq]
    return out

def render_pngs(outdir):
    os.makedirs(outdir, exist_ok=True)
    S = 8
    cell = W * S + 8
    for sk in SKINS:
        fr = frames_of(sk)
        cols = 8
        rws = (len(fr) + cols - 1) // cols
        cv = Canvas(cols * cell + 8, rws * cell + 8)
        for i, (_, g) in enumerate(fr):
            x, y = 8 + (i % cols) * cell, 8 + (i // cols) * cell
            cv.rect(x - 2, y - 2, W * S + 4, W * S + 4, (20, 30, 46))
            cv.grid(g, sk["palette"], x, y, S)
            hx, hy = sk["hand"]
            cv.rect(x + hx * S + 3, y + (H - 1 - hy) * S + 3, 2, 2, (255, 0, 255)) if i == 0 else None
        cv.save(os.path.join(outdir, f"sheet_{sk['id']}.png"))
    # matrix
    cols = 5
    rws = (len(SKINS) + cols - 1) // cols
    cv = Canvas(cols * (cell + 16) + 8, rws * (cell + 16) + 8)
    for i, sk in enumerate(SKINS):
        x, y = 8 + (i % cols) * (cell + 16), 8 + (i // cols) * (cell + 16)
        cv.grid(sk["idle"][0], sk["palette"], x, y, S)
    cv.save(os.path.join(outdir, "matrix.png"))
    # true size 2x on a dock with water
    S2 = 2
    cv = Canvas(len(SKINS) * 40 + 8, 40, bg=(0, 0, 0))
    for i, sk in enumerate(SKINS):
        x = 6 + i * 40
        cv.grid(sk["idle"][0], sk["palette"], x, 4, S2)
        cv.rect(x - 4, 4 + W * S2, 36, 2, (110, 78, 48))
        cv.rect(x - 4, 4 + W * S2 + 2, 40, 6, (16, 42, 70))
    cv.save(os.path.join(outdir, "truesize_2x.png"))

# ---------- Swift ----------
def swift_out(path):
    L = ["// GENERATED by scripts/gen_skins.py — pixel grids for every skin (14×14, top row first, facing right).",
         "// Edit the generator, not this file.", "", "enum SkinGrids {",
         "    struct Def {", "        let palette: [Character: UInt32]", "        let idle: [[String]]",
         "        let blink: [String]", "        let pull: [String]", "        let nod: [String]",
         "        let fidgets: [[[String]]]", "        let rodHand: (Int, Int)", "    }", "",
         "    static let all: [String: Def] = ["]
    def g2s(g, ind):
        return "[\n" + "".join(f'{ind}    "{r}",\n' for r in g) + f"{ind}]"
    for sk in SKINS:
        ind = " " * 12
        pal = ", ".join(f'"{k}": 0x{v:06X}' for k, v in sorted(sk["palette"].items()))
        L.append(f'        "{sk["id"]}": Def(')
        L.append(f"            palette: [{pal}],")
        L.append("            idle: [" + ", ".join(g2s(g, ind) for g in sk["idle"]) + "],")
        L.append("            blink: " + g2s(sk["blink"], ind) + ",")
        L.append("            pull: " + g2s(sk["pull"], ind) + ",")
        L.append("            nod: " + g2s(sk["nod"], ind) + ",")
        fz = ", ".join("[" + ", ".join(g2s(g, ind) for g in seq) + "]" for seq in sk["fidgets"])
        L.append(f"            fidgets: [{fz}],")
        L.append(f"            rodHand: ({sk['hand'][0]}, {sk['hand'][1]})")
        L.append("        ),")
    L += ["    ]", "}", ""]
    open(path, "w").write("\n".join(L))

if __name__ == "__main__":
    args = sys.argv[1:]
    if "--png" in args:
        render_pngs(args[args.index("--png") + 1])
    if "--swift" in args:
        swift_out(args[args.index("--swift") + 1])
    print("skins:", ", ".join(f"{s['id']}(idle{len(s['idle'])},fid{[len(f) for f in s['fidgets']]})" for s in SKINS))
