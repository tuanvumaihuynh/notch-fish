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

# 2. Shirtless Uncle — beer belly, red plastic stool, toothpick, iced tea.
skin("uncle",
     {"k": 0x1C1A1A, "s": 0xE7B48F, "S": 0xC48A64, "B": 0xD49A72, "e": 0x101018, "E": 0xB98060,
      "m": 0x7A3B2E, "T": 0xF3E3B5, "w": 0xF4F4F0, "g": 0x5E7A9A, "r": 0xE8323C, "R": 0xA61E28,
      "y": 0xF5D54A, "c": 0xC97B2C, "t": 0xE3A15A, "i": 0xDDF3FF},
     [
      "..............",
      "......kkkk....",
      ".....kssssk...",
      ".....sssesS...",
      ".....ssssss...",
      "......ssmTT...",
      "......sss.....",
      ".....wwwww....",
      "....wwwwwwsss.",
      "...ssssssssS..",
      "...sssssSssssS",
      ".icsssssssssS.",
      ".tt.ggggg.ss..",
      ".tt.rrRrr.yy..",
     ],
     blink="E", neck=6, chest=8, hand=(12, 8),
     idle_extra=[lambda g: put(rise(g, 8), {9: "...sssssssssS.", 10: "..ssssssSssssS", 11: ".icsssssssssS."})],
     fidgets=[
         # scratches belly
         [lambda g: put(g, {8: "....wwwwwww...", 10: "...sssssSsssSs"}),
          lambda g: put(g, {8: "....wwwwwww...", 10: "...sssssSssSss"}),
          lambda g: put(g, {8: "....wwwwwww...", 10: "...sssssSsssSs"}),
          lambda g: put(g, {8: "....wwwwwww...", 10: "...sssssSssSss"}),
          lambda g: g],
         # fans himself with a hat (w) — face
         [lambda g: put(g, {8: "....wwwwwww...", 3: ".....sssesSyy."}),
          lambda g: put(g, {8: "....wwwwwww...", 4: ".....ssssssyy."}),
          lambda g: put(g, {8: "....wwwwwww...", 3: ".....sssesSyy."}),
          lambda g: put(g, {8: "....wwwwwww...", 4: ".....ssssssyy."}),
          lambda g: g],
         # toothpick wiggle + belly jiggle
         [lambda g: put(g, {5: "......ssmT....", 4: ".....sssssT..."}),
          lambda g: put(g, {5: "......ssmTT..."}),
          lambda g: put(g, {5: "......ssmT....", 6: "......sssT...."}),
          lambda g: g],
     ])

# 3. Sleepy Cat — orange chonk, half-closed eyes, paw on the rod.
skin("cat",
     {"o": 0xF28C28, "O": 0xC0621A, "w": 0xFFF4E6, "e": 0x3A2414, "C": 0xF28C28, "n": 0xFF8FA3,
      "z": 0xBFE3FF, "m": 0x6B2A1A, "K": 0x101018},
     [
      "..............",
      ".....o...o....",
      ".....oo.oo....",
      ".....oooooo...",
      ".....oeooeo...",
      ".....owwnww...",
      "......owwo....",
      "....oooooooo..",
      "...oooOooooww.",
      "o.oooooOoooo..",
      "oooOooooooOo..",
      ".ooooowwwoooo.",
      "..oooowwwooo..",
      "...ww....ww...",
     ],
     blink="C", neck=6, chest=7, hand=(12, 8),
     fidgets=[
         # head droops, droops, SNAP awake (wide eyes)
         [lambda g: sink(g, 6),
          lambda g: sink(sink(g, 6), 6),
          lambda g: put(sink(sink(g, 6), 6), [(0, 11, "z")]),
          lambda g: put(g, [(4, 5, "oKooKo")]),
          lambda g: put(g, [(4, 5, "oKooKo")]),
          lambda g: g],
         # big yawn
         [lambda g: put(g, [(5, 5, "owmmww")]),
          lambda g: put(rise(g, 6), [(4, 5, "owmmww"), (5, 5, "owmmww")]),
          lambda g: put(g, [(5, 5, "owmmww")]),
          lambda g: g],
         # zzz bubbles drift up
         [lambda g: put(g, [(2, 11, "z")]),
          lambda g: put(g, [(1, 12, "z"), (3, 11, "z")]),
          lambda g: put(g, [(0, 12, "z"), (2, 12, "z")]),
          lambda g: put(g, [(1, 13, "z")]),
          lambda g: g],
     ])

# 4. Still Waiting — skeleton, faded vest, cobweb hat, dangling spider.
skin("skeleton",
     {"h": 0xA89B7A, "H": 0x857A5E, "c": 0xDADADA, "x": 0x2A2A2A, "w": 0xF2EFE6, "g": 0xB9B4A6,
      "e": 0x101018, "R": 0xFF4040, "v": 0x6B7A4A, "V": 0x4F5A36, "b": 0x8B6A45, "B": 0x6A4F33,
      "y": 0xF2C14E},
     [
      "..............",
      ".....hchh.....",
      "....hhhcHh....",
      "..hhhhhhhhhh..",
      ".....wwwww.c..",
      ".....wewwe.x..",
      ".....wwgww....",
      "......wgwg....",
      ".....vvvvvwww.",
      ".....vwvwV....",
      ".....vvvVv....",
      "....wwwwwwww..",
      "....bbbb...w..",
      "....bBBb...ww.",
     ],
     blink="R", neck=6, chest=7, hand=(12, 8),
     fidgets=[
         # jaw falls off… and gets put back
         [lambda g: put(g, {7: "..............", 8: ".....vvvvvwww."}),
          lambda g: put(g, {7: "..............", 12: "....bbbb.wgwg."}),
          lambda g: put(g, {7: "..............", 13: "....bBBbwgwgw."}),
          lambda g: put(g, {7: "..............", 13: "....bBBbwgwgw.", 8: ".....vvvvvww..", 9: ".....vwvwVw..."}),
          lambda g: put(g, {7: "......wgwg....", 8: ".....vvvvvww..", 9: ".....vwvwVw..."}),
          lambda g: g],
         # checks the (broken) wristwatch
         [lambda g: put(g, {8: ".....vvvvvw...", 7: "......wgwgwy.."}),
          lambda g: put(g, {8: ".....vvvvvw...", 7: "......wgwgwy..", 5: ".....wewweR..."}),
          lambda g: put(g, {8: ".....vvvvvw...", 7: "......wgwgwy.."}),
          lambda g: g],
         # spider climbs up and down
         [lambda g: put(g, [(5, 11, "c"), (6, 11, "x")]),
          lambda g: put(g, [(5, 11, "c"), (6, 11, "c"), (7, 11, "x")]),
          lambda g: put(g, [(5, 11, "c"), (6, 11, "x")]),
          lambda g: g],
     ])

# 5. Fish in a Suit — upright fish, black suit, red tie, briefcase, smug.
skin("suitfish",
     {"f": 0x6FA8DC, "F": 0x3E78B0, "w": 0xF4F6FA, "e": 0x101018, "E": 0x3E78B0, "m": 0xF08A9B,
      "s": 0x2B2D35, "S": 0x40434F, "r": 0xE0283C, "b": 0x8A5A2B, "B": 0x5E3B18, "y": 0xF2C14E,
      "p": 0x7FE7FF, "c": 0xF4F4F4, "C": 0x6B3E1E},
     [
      "......FF......",
      ".....FffF.....",
      "....ffffffF...",
      "....fffwefff..",
      "....ffffffmm..",
      ".....fffff....",
      "......fff.....",
      "....sswrwss...",
      "...ssswrwsssF.",
      "....sswrwss...",
      "....sssssss...",
      ".y..ssssssss..",
      "bbb.sS....sS..",
      "BbB.FF....FF..",
     ],
     blink="E", eye="e", neck=6, chest=7, hand=(12, 8),
     fidgets=[
         # adjusts tie
         [lambda g: put(g, {8: "...ssswrwFss..", 7: "....sswrwss..."}),
          lambda g: put(g, {8: "...ssswrFsss..", 7: "....sswrwsF..."}),
          lambda g: put(g, {8: "...ssswrwFss.."}),
          lambda g: g],
         # checks phone (glow on face)
         [lambda g: put(g, {8: "...ssswrwss...", 5: ".....fffffp..."}),
          lambda g: put(g, {8: "...ssswrwss...", 5: ".....fffffp...", 4: "....ffffffmmp."}),
          lambda g: put(g, {8: "...ssswrwss...", 5: ".....fffffp..."}),
          lambda g: g],
         # sips coffee
         [lambda g: put(g, {8: "...ssswrwss...", 6: "......fffcC..."}),
          lambda g: put(g, {8: "...ssswrwss...", 5: ".....fffffcC.."}),
          lambda g: put(g, {8: "...ssswrwss...", 6: "......fffcC..."}),
          lambda g: g],
     ])

# 6. Samurai Sandal — honeycomb flip-flop warrior, blue strap headband, katana on back.
skin("sandal",
     {"w": 0xF4F4F2, "o": 0xB9BEC8, "b": 0x2F6FE0, "B": 0x1E4AA8, "e": 0x101018, "E": 0xB9BEC8,
      "r": 0xE0283C, "d": 0x3A3A44, "g": 0xD8E2EE, "G": 0x8A96A6, "k": 0x101018, "y": 0xF2C14E},
     [
      "..............",
      "......wwww....",
      ".....wwowww...",
      ".bb..bbbbbb...",
      "..b.bweewbb...",
      ".....wkkkkw...",
      ".....wowowd...",
      ".....wwowwddd.",
      "....gwowowo...",
      "...g.wwowww...",
      "..G..wowoww...",
      ".k...wwwwww...",
      "......d..d....",
      ".....dd..dd...",
     ],
     blink="E", neck=5, chest=6, hand=(12, 7),
     idle_extra=[lambda g: put(g, {3: "..bb.bbbbbb...", 4: "...bbweewbb..."})],
     fidgets=[
         # dramatic sword pose: blade raised overhead
         [lambda g: put(g, {8: ".....wowowo...", 9: ".....wwowww...", 10: ".....wowoww...", 11: ".....wwwwww...",
                            0: "..g...........", 1: "...g..wwww....", 2: "....kwwowww..."}),
          lambda g: put(g, {8: ".....wowowo...", 9: ".....wwowww...", 10: ".....wowoww...", 11: ".....wwwwww...",
                            0: "..g...........", 1: "...g..wwww....", 2: "....kwwowww...", 5: ".....wkrrkw..."}),
          lambda g: put(g, {8: ".....wowowo...", 9: ".....wwowww...", 10: ".....wowoww...", 11: ".....wwwwww...",
                            0: "..g...........", 1: "...g..wwww....", 2: "....kwwowww..."}),
          lambda g: g],
         # strap flutters in the wind
         [lambda g: put(g, {3: "bb...bbbbbb...", 4: "...bbweewbb..."}),
          lambda g: put(g, {3: "..b..bbbbbb...", 2: "bb...wwowww..."}),
          lambda g: put(g, {3: "b.b..bbbbbb...", 4: "....bweewbb..."}),
          lambda g: g],
     ])

# 7. Boba Warrior — angry bubble-tea cup, straw antenna, tapioca pearls.
skin("boba",
     {"p": 0xFF7EB6, "P": 0xD94F8E, "L": 0xF4F4F2, "t": 0xD9A066, "T": 0xB57E48, "k": 0x2A1A12,
      "e": 0x101018, "E": 0xB57E48, "B": 0x101018, "m": 0x7A2E1E, "d": 0x3A2A22, "w": 0xFFFFFF},
     [
      "........pp....",
      ".......pP.....",
      "......pP......",
      "...LLLLLLLL...",
      "...tBttttBt...",
      "...tteBtBet...",
      "...tttmmttt...",
      "...tttttttddd.",
      "...ktTkttkt...",
      "....kktkkT....",
      "....kkkkkk....",
      "....LLLLLL....",
      ".....d..d.....",
      "....dd..dd....",
     ],
     blink="E", neck=6, chest=6, hand=(12, 7), pull_rows=range(0, 7),
     nod_fn=lambda g: sink(g, 6),
     fidgets=[
         # slurps itself: straw pumps, pearls level drops
         [lambda g: put(g, {6: "...tttmmttt...", 0: ".......pp....."}),
          lambda g: put(g, {8: "...tttkttkt...", 0: "........pp....", 1: ".......pk....."}),
          lambda g: put(g, {8: "...tTtttttt...", 9: "....tktkkT....", 2: "......pk......"}),
          lambda g: g],
         # pearls bounce
         [lambda g: put(g, {8: "...tktTkttk...", 9: "....tkkttk...."}),
          lambda g: put(g, {8: "...ktTkttkt...", 9: "....kktkkT...."}),
          lambda g: put(g, {8: "...tktTkttk...", 9: "....tkkttk...."}),
          lambda g: g],
         # shoots a pearl out of the straw
         [lambda g: put(g, {1: ".......pPk....", 5: "...tteBtBet..."}),
          lambda g: put(g, [(0, 11, "k")]),
          lambda g: put(g, [(0, 13, "k")]),
          lambda g: g],
     ])

# 8. Bánh Mì Ninja — baguette ninja, cilantro hair, chili, headband.
skin("banhmi",
     {"g": 0x4CC24A, "G": 0x2E8A2E, "b": 0xE3A24A, "B": 0xA86A26, "n": 0x24242C, "r": 0xE0283C,
      "w": 0xFFFFFF, "e": 0x101018, "E": 0x24242C, "m": 0xF08A9B, "d": 0x5A3A1E, "c": 0xC8CCD4,
      "C": 0x8A90A0, "y": 0xF5DFA8},
     [
      "......g.g.....",
      ".....ggGgg....",
      ".....bbbbb....",
      "....nnwenwe...",
      ".nn.nnnnnnn...",
      "..n.bbbbbbr...",
      "....bBbbbbbr..",
      "....bbBbbbbdd.",
      "....bgmbBbb...",
      "....bbbBbbb...",
      "....bgrbbBb...",
      ".....bbbbb....",
      "......d..d....",
      ".....dd..dd...",
     ],
     blink="E", neck=4, chest=6, hand=(12, 7),
     idle_extra=[lambda g: put(g, {4: "n.n.nnnnnnn...", 5: ".n..bbbbbbr..."})],
     fidgets=[
         # ninja pose — arms out, one leg up
         [lambda g: put(g, {7: "...dbbBbbbbdd.", 12: "......d..dd...", 13: ".....dd......."}),
          lambda g: put(g, {7: "..ddbbBbbbbdd.", 12: "......d..dd...", 13: ".....dd......."}),
          lambda g: put(g, {7: "...dbbBbbbbdd."}),
          lambda g: g],
         # smoke-bomb puff
         [lambda g: put(g, {12: "....cCd..d....", 13: "...cCdd..dd..."}),
          lambda g: put(g, {10: "..c.bgrbbBb...", 11: ".cCc.bbbbbc...", 12: "..cCc.d.cCc...", 13: ".cCcdd..ddc..."}),
          lambda g: put(g, {9: "..c.bbbBbbbc..", 11: "c....bbbbb..c.", 13: ".c...dd..dd.c."}),
          lambda g: g],
         # a crumb falls
         [lambda g: put(g, [(9, 3, "y")]),
          lambda g: put(g, [(11, 3, "y")]),
          lambda g: put(g, [(13, 3, "y")]),
          lambda g: g],
     ])

# 9. Nón Lá Alien — conical hat, big black eyes, tiny UFO with tractor beam.
skin("alien",
     {"y": 0xF1D58A, "Y": 0xC9A95A, "a": 0x8BE06A, "A": 0x5FB043, "e": 0x101018, "E": 0x5FB043,
      "w": 0xFFFFFF, "m": 0xA9B4C4, "M": 0x6E7A8C, "l": 0x7FE7FF, "L": 0xFFD166, "B": 0x2E6E8E,
      "n": 0xFF6B6B, "f": 0xF28C6B},
     [
      "......y.......",
      ".....yYy......",
      "....yyYyy.....",
      "..yyyyYyyyy...",
      "....aaaaa.....",
      "....aeeaee....",
      "....aaeaea....",
      ".....aAaaaaa..",
      "..mmmmmmmmmm..",
      ".mlmmLmmlmmLm.",
      "..MMMMMMMMMM..",
      "....B.BB.B....",
      "...B..BB..B...",
      "..B...BB...B..",
     ],
     blink="E", neck=6, chest=7, hand=(11, 7), pull_rows=range(0, 7),
     idle_extra=[lambda g: put(g, {9: ".mLmmlmmLmmlm."})],
     fidgets=[
         # lights chase
         [lambda g: put(g, {9: ".mLmmlmmlmmlm."}),
          lambda g: put(g, {9: ".mlmmLmmlmmlm."}),
          lambda g: put(g, {9: ".mlmmlmmLmmlm."}),
          lambda g: put(g, {9: ".mlmmlmmlmmLm."}),
          lambda g: g],
         # beams up a fish to inspect it
         [lambda g: put(g, {13: "..B...ff....B."}),
          lambda g: put(g, {12: "...B..ff..B...", 13: "..B...BB...B.."}),
          lambda g: put(g, {11: "....B.ff.B....", 12: "...B..BB..B..."}),
          lambda g: put(g, {5: "....awwawwf...", 11: "....B.BB.B...."}),
          lambda g: g],
         # antenna wiggle
         [lambda g: put(g, [(1, 9, "n"), (2, 9, "a")]),
          lambda g: put(g, [(1, 10, "n"), (2, 9, "a")]),
          lambda g: put(g, [(1, 9, "n"), (2, 9, "a")]),
          lambda g: g],
     ])

# 10. Chad Angler — gigachad-style (original): tiny head, colossal square jaw, one-finger rod, flexing, skipped leg day.
skin("chad",
     {"k": 0x16161A, "h": 0x3A3A44, "H": 0x75757F, "g": 0x0E0E12, "G": 0x8FD3FF, "L": 0xEFEFEF, "M": 0xB8B8B8,
      "D": 0x7C7C7C, "X": 0x3E3E46, "e": 0x0E0E12, "E": 0x9A9A9A, "s": 0xFFF6A8, "S": 0xFFFFFF, "b": 0x2A2A34},
     [
      "......hhhh....",
      ".....hhhHhh...",
      "LM...ggggGg...",
      "LM...MeLLeL...",
      "LM...MLLDLL...",
      "LLM.MMLLLLLM..",
      "LLMMMMLLDXLM..",
      "MLLMDMMLDLLMD.",
      "MMLLLMDDDDMLLL",
      ".LLLLLXLLLLLM.",
      "..MLLXDXLLXM..",
      "...bbbbbbbb...",
      ".....M..M.....",
      "....MM..MM....",
     ],
     blink="E", neck=7, chest=8, hand=(13, 8), pull_rows=range(0, 8),
     # idle: pecs bounce alternately
     idle_extra=[lambda g: put(g, {10: "..MXLLDLXLLM.."}),
                 lambda g: put(rise(g, 8), {10: "..MLLXDXLLXM.."}),
                 lambda g: put(g, {10: "..MXLLDLXLLM.."})],
     fidgets=[
         # jaw sparkle
         [lambda g: put(g, [(6, 12, "s")]),
          lambda g: put(g, [(5, 12, "S"), (6, 12, "S"), (6, 13, "s"), (7, 13, "s"), (5, 13, "s")]),
          lambda g: put(g, [(6, 12, "s")]),
          lambda g: g],
         # double flex: the rod arm pops a bicep while ONE finger keeps the rod
         [lambda g: put(g, {7: "MLLMDMMLDLLMDL"}),
          lambda g: put(rise(g, 8), {6: "LLMMMMLLDXLMML", 7: "MLLMDMMLDLLMLL"}),
          lambda g: put(rise(g, 8), {6: "LLMMMMLLDXLMML", 7: "MLLMDMMLDLLMLL", 10: "..MXLLDLXLLM.."}),
          lambda g: put(g, {7: "MLLMDMMLDLLMDL"}),
          lambda g: g],
         # smug smirk + wink, slow confident nod
         [lambda g: put(g, [(3, 9, "X"), (6, 8, "XX")]),
          lambda g: put(sink(g, 7), [(4, 9, "X"), (7, 8, "XX")]),
          lambda g: put(g, [(3, 9, "X"), (6, 8, "XX")]),
          lambda g: g],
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
    L = ["// GENERATED by scratchpad/skins/gen.py — pixel grids for every skin (14×14, top row first, facing right).",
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
