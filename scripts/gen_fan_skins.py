#!/usr/bin/env python3
"""FAN PACK skin authoring — non-commercial parody fan art (see Core/FanSkins.swift).

Run: python3 scripts/gen_fan_skins.py [--swift Sources/NotchFish/Scene/Skins/FanSkinGrids.swift] [--png OUTDIR]
Reuses the helpers from gen_skins.py (same 14×14 grid format, facing RIGHT, top row first).
To drop the fan pack: delete Core/FanSkins.swift + Scene/Skins/FanSkinGrids.swift and remove `.merging(fan)`
in Scene/SkinArt.swift (`SkinArt.grids`).
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_skins as G
from gen_skins import skin, put, sink, rise, lean, sub

N0 = len(G.SKINS)

# ---------------------------------------------------------------------------------------------------------
# Nobita (0 điểm) — round glasses, yellow shirt, crying rivers, zero-point test.
skin("fan_nobita",
     {"n": 0x1C1C26, "s": 0xF4C9A0, "S": 0xD9A27E, "G": 0x2E3440, "e": 0x101018, "t": 0x6EC8FF,
      "m": 0x8A2A2A, "y": 0xF7D64A, "Y": 0xD4AE2A, "b": 0x2E5FB8, "w": 0xFFFFFF, "p": 0xF4F4F0,
      "r": 0xE8302F, "z": 0xBFE3FF, "!": 0xFFD166},
     [
      "..............",
      "....nnnnn.....",
      "...nnnnnnnn...",
      "...nnnnnnnnn..",
      "...nnsssssss..",
      "...nsGeGGeGs..",
      "...nsstssst...",
      "....sstmmts...",
      ".....ssss.....",
      "....yyyyyyyss.",
      "....yyYyyy....",
      "....yyyyyy....",
      "....bbbbbsss..",
      "....bbb..ww...",
     ],
     blink="G", neck=8, chest=9, hand=(12, 9),
     # sniffle: tears run lower every other breath
     idle_extra=[lambda g: rise(put(g, {6: "...nsssssss...", 7: "....ststmmt..."}), 9)],
     fidgets=[
         # wipes tears with his sleeve (lets go of the rod)
         [lambda g: put(g, [(9, 11, ".."), (8, 4, "yy")]),
          lambda g: put(g, [(9, 11, ".."), (6, 4, "yyyy"), (7, 4, "yy")]),
          lambda g: put(g, [(9, 11, ".."), (6, 5, "yyyyy"), (7, 4, "yy")]),
          lambda g: put(g, [(9, 11, ".."), (6, 4, "yyyy"), (7, 4, "yy")]),
          lambda g: g],
         # falls asleep INSTANTLY (his superpower), then jolts awake
         [lambda g: sub(g, "e", "G"),
          lambda g: put(sink(sub(g, "e", "G"), 8), [(0, 11, "z")]),
          lambda g: put(sink(sub(g, "e", "G"), 8), [(0, 12, "z"), (1, 10, "z")]),
          lambda g: put(sink(sub(g, "e", "G"), 8), [(0, 13, "z"), (1, 11, "z"), (2, 12, "z")]),
          lambda g: put(rise(g, 9), [(0, 11, "!")]),
          lambda g: g],
         # stares at the 0-point test… and sobs harder
         [lambda g: put(g, [(8, 1, "ppp"), (9, 1, "prp"), (10, 1, "ppp"), (9, 4, "s")]),
          lambda g: put(g, [(8, 1, "ppp"), (9, 1, "prp"), (10, 1, "ppp"), (9, 4, "s"), (7, 6, "mmm"), (8, 4, "t"), (8, 9, "t")]),
          lambda g: lean(put(g, [(8, 1, "ppp"), (9, 1, "prp"), (10, 1, "ppp"), (9, 4, "s"), (7, 6, "mmm"), (8, 4, "t"), (8, 9, "t")]), range(0, 8), 1),
          lambda g: put(g, [(8, 1, "ppp"), (9, 1, "prp"), (10, 1, "ppp"), (9, 4, "s"), (7, 6, "mmm"), (8, 4, "t"), (8, 9, "t"), (11, 4, "t")]),
          lambda g: g],
     ])

# Suneo Flexing — spiky swept-back hair, pointy nose in the air, smug grin, flexes his gadgets.
skin("fan_suneo",
     {"n": 0x2A1E1A, "s": 0xF4C9A0, "S": 0xD9A27E, "e": 0x101018, "E": 0xD9A27E, "w": 0xFFFFFF, "m": 0xB03A3A,
      "g": 0x3FA34D, "G": 0x2E7D38, "b": 0xB08A5A, "l": 0x4A3428, "P": 0x2B2B33, "c": 0x7FDBFF, "C": 0xFFFFFF,
      "*": 0xFFF3A8},
     [
      "nn............",
      ".nnn.nn.......",
      "nnnnnnnnn.....",
      ".nnnnnnnnn....",
      "..nnnssssss...",
      "..nnssessss...",
      "...nssssssss..",
      "....swwwwm....",
      ".....ssss.....",
      "....gggggggss.",
      "....ggGggg....",
      "....gggggg....",
      "....bbbbbsss..",
      "....bbb..ll...",
     ],
     blink="E", neck=8, chest=9, hand=(12, 9),
     fidgets=[
         # shows off his brand-new gadget to absolutely nobody
         [lambda g: put(g, [(9, 2, "ss"), (8, 1, "P")]),
          lambda g: put(g, [(9, 2, "ss"), (7, 1, "Pc"), (8, 1, "PP")]),
          lambda g: put(g, [(9, 2, "ss"), (7, 1, "PC"), (8, 1, "PP"), (6, 0, "*")]),
          lambda g: put(g, [(9, 2, "ss"), (7, 1, "Pc"), (8, 1, "PP"), (5, 1, "*")]),
          lambda g: g],
         # smug laugh: eyes shut, head back, mouth wide
         [lambda g: put(sub(g, "e", "n"), {7: "....smmmmw...."}),
          lambda g: lean(put(sub(g, "e", "n"), {7: "....swmmmw...."}), range(0, 8), -1),
          lambda g: put(sub(g, "e", "n"), {7: "....smmmmw...."}),
          lambda g: lean(put(sub(g, "e", "n"), {7: "....swmmmw...."}), range(0, 8), -1),
          lambda g: g],
         # polishes his (imported) rod — sparkle at the hand
         [lambda g: put(g, [(8, 12, "*")]),
          lambda g: put(g, [(8, 13, "*"), (9, 11, "S")]),
          lambda g: put(g, [(7, 13, "*")]),
          lambda g: g],
     ])

# Chaien Concert — stocky, orange shirt, angry brows, mouth like a bucket, microphone always.
skin("fan_chaien",
     {"n": 0x1C1C26, "s": 0xE9B88C, "S": 0xC9926B, "e": 0x101018, "E": 0xC9926B, "m": 0x6B1A1A,
      "o": 0xF28C28, "O": 0xC0621A, "b": 0x6E5A40, "l": 0x3A2A20, "M": 0x6A6A78, "K": 0x2A2A30,
      "q": 0xC77DFF, "Q": 0xFF5A5A},
     [
      "..............",
      "....nnnnnn....",
      "...nnnnnnnn...",
      "...nsssssss...",
      "...snnssnnss..",
      "...ssesssess..",
      "M.sssssssssss.",
      "M.ssmmmmmmsss.",
      "K..sssssssss..",
      "sooooooooooss.",
      ".oOoooooooo...",
      ".oooooooooo...",
      "..bbbbbbbsss..",
      "..bbbb...ll...",
     ],
     blink="E", neck=8, chest=9, hand=(12, 9),
     # always singing; the notes are crooked
     idle_extra=[lambda g: put(g, [(0, 1, "q"), (1, 0, "Q")]),
                 lambda g: put(rise(g, 9), [(0, 2, "Q"), (1, 1, "q")])],
     fidgets=[
         # BELTS a high note — the whole pond suffers
         [lambda g: put(g, [(6, 5, "mmmm"), (7, 4, "mmmmmm")]),
          lambda g: lean(put(g, [(6, 4, "mmmmm"), (7, 4, "mmmmmm"), (8, 5, "mmm"), (0, 0, "qQq"), (1, 1, "Q"), (2, 0, "q")]), range(0, 9), 1),
          lambda g: put(g, [(6, 4, "mmmmm"), (7, 4, "mmmmmm"), (8, 5, "mmm"), (0, 1, "QqQ"), (1, 0, "q"), (2, 2, "Q")]),
          lambda g: lean(put(g, [(6, 5, "mmmm"), (7, 4, "mmmmmm"), (0, 0, "q"), (1, 2, "Q")]), range(0, 9), 1),
          lambda g: g],
         # shakes his fist: "WHAT'S YOURS IS MINE"
         [lambda g: put(g, [(6, 0, ".."), (7, 0, ".."), (8, 0, "."), (9, 0, "o"), (4, 1, "s"), (5, 1, "o")]),
          lambda g: put(g, [(6, 0, ".."), (7, 0, ".."), (8, 0, "."), (9, 0, "o"), (2, 1, "ss"), (3, 1, "s"), (4, 1, "o"), (5, 1, "o"), (4, 4, "nn"), (4, 8, "nn")]),
          lambda g: put(g, [(6, 0, ".."), (7, 0, ".."), (8, 0, "."), (9, 0, "o"), (3, 1, "ss"), (4, 1, "s"), (5, 1, "o")]),
          lambda g: put(g, [(6, 0, ".."), (7, 0, ".."), (8, 0, "."), (9, 0, "o"), (2, 1, "ss"), (3, 1, "s"), (4, 1, "o"), (5, 1, "o")]),
          lambda g: g],
     ])

# Tung Tung Tung Sahur — living log, blank wide stare, baseball bat.
skin("fan_tungtung",
     {"l": 0xB07A45, "L": 0xD9A86C, "d": 0x6E4526, "w": 0xFFFFFF, "e": 0x101018, "m": 0x3A2010,
      "b": 0xE8C88C, "B": 0xC9A060, "*": 0xFFF3A8, "r": 0xE8302F},
     [
      "....lLLLLl....",
      "....llllll....",
      "....wwlwwl....",
      "....welwel....",
      "....lldlll....",
      "....llmmll....",
      "...lllllll....",
      "..d.llllll.bb.",
      "...dllllllldb.",
      "....ldllll..b.",
      "....llllll..B.",
      "....d....d....",
      "....d....d....",
      "...dd...dd....",
     ],
     hand=(11, 8), neck=10, chest=10, pull_rows=range(0, 9),
     blink_fn=lambda g: put(g, {2: "....llllll....", 3: "....ddlddl...."}),
     idle_extra=[lambda g: rise(g, 12)],
     fidgets=[
         # tung… tung… tung…
         [lambda g: put(g, [(5, 11, "b"), (6, 11, "b"), (7, 11, "b."), (9, 12, "."), (10, 12, ".")]),
          lambda g: put(g, [(7, 11, ".."), (9, 12, "."), (10, 11, "bbB"), (11, 12, "*")]),
          lambda g: put(g, [(5, 11, "b"), (6, 11, "b"), (7, 11, "b."), (9, 12, "."), (10, 12, ".")]),
          lambda g: put(g, [(7, 11, ".."), (9, 12, "."), (10, 11, "bbB"), (11, 13, "*")]),
          lambda g: put(g, [(5, 11, "b"), (6, 11, "b"), (7, 11, "b."), (9, 12, "."), (10, 12, ".")]),
          lambda g: put(g, [(7, 11, ".."), (9, 12, "."), (10, 11, "bbB"), (11, 12, "*"), (12, 13, "*")]),
          lambda g: g],
         # stares. menacingly. (pupils lock on, red glint)
         [lambda g: put(g, {3: "....lewlew...."}),
          lambda g: put(g, {3: "....lrwlrw...."}),
          lambda g: put(g, {3: "....lrwlrw...."}),
          lambda g: put(g, {3: "....lewlew...."}),
          lambda g: g],
     ])

# Tralalero Tralala — blue shark on legs in blue sneakers, all teeth.
skin("fan_tralalero",
     {"b": 0x4F8FD8, "B": 0x3A6FB0, "f": 0x3A6FB0, "t": 0x3A6FB0, "w": 0xE8F1FA, "W": 0xFFFFFF,
      "e": 0x101018, "E": 0x4F8FD8, "S": 0x2D6BFF, "o": 0xFFFFFF, "m": 0x7A1E2A},
     [
      "......f.......",
      ".....ff.......",
      "....bbbbbb....",
      "...bbbbbbbbb..",
      "t.bbbbbbbbebb.",
      "ttbbbbbbbbbbbb",
      "tbbwwwwwkWkWk.",
      "t.bwwwwwwkkkk.",
      "...wwwwwwwff..",
      "....bb..bb....",
      "....bb..bb....",
      "....bb..bb....",
      "...SSS..SSS...",
      "...ooo..ooo...",
     ],
     blink="E", neck=8, chest=8, hand=(12, 8),
     fidgets=[
         # dances in his sneakers
         [lambda g: lean(put(g, {11: "....bb...bb...", 12: "...SSS...SSS..", 13: "...ooo...ooo.."}), range(0, 9), 1),
          lambda g: put(g, {11: "....bb..bb....", 12: "...SSS..SSS...", 13: "...ooo..ooo..."}),
          lambda g: lean(put(g, {11: "...bb..bb.....", 12: "..SSS..SSS....", 13: "..ooo..ooo...."}), range(0, 9), -1),
          lambda g: put(g, {11: "....bb..bb....", 12: "...SSS..SSS...", 13: "...ooo..ooo..."}),
          lambda g: g],
         # CHOMP
         [lambda g: put(g, {6: "tbbwwwwkWkWkW.", 7: "t.bwwwwwmmmm.."}),
          lambda g: g,
          lambda g: put(g, {6: "tbbwwwwkWkWkW.", 7: "t.bwwwwwmmmm.."}),
          lambda g: g],
         # fin wave
         [lambda g: put(g, [(0, 6, "."), (0, 7, "f"), (1, 7, "f")]),
          lambda g: put(g, [(0, 6, "."), (0, 5, "f"), (1, 4, "f")]),
          lambda g: put(g, [(0, 6, "."), (0, 7, "f"), (1, 7, "f")]),
          lambda g: g],
     ])

# Ballerina Cappuccina — cappuccino-cup head, pink tutu, eternal pirouette.
skin("fan_ballerina",
     {"c": 0xFFF3DC, "C": 0x8B5A2B, "u": 0xF7F7F2, "U": 0xD0D0C6, "e": 0x101018, "E": 0xD0D0C6, "m": 0xB04A4A,
      "s": 0xF1C9A5, "p": 0xFF5C9E, "P": 0xFFB3D1, "v": 0xDDE3EA},
     [
      "....cccccc....",
      "...cCcccCccc..",
      "...uuuuuuuuu..",
      ".u.uuueuuueu..",
      "uu.uuuumuuuu..",
      ".u..uuuuuuu...",
      "....UuuuuuU...",
      "......ss......",
      "..s.pppp.sss..",
      ".PPPPPPPPPPP..",
      "..PPPPPPPPP...",
      "......s.s.....",
      "......s.s.....",
      ".....pp.pp....",
     ],
     blink="E", neck=7, chest=8, hand=(11, 8),
     idle_extra=[lambda g: put(g, {9: "..PPPPPPPPPPP.", 10: "...PPPPPPPPP.."}),
                 lambda g: rise(g, 10),
                 lambda g: put(g, {9: "PPPPPPPPPPP...", 10: ".PPPPPPPPP...."})],
     fidgets=[
         # pirouette: front → side → BACK of the cup → side → front
         [lambda g: lean(g, range(8, 14), 1),
          lambda g: put(g, {3: "...uuuuuuuuu..", 4: "...uuuuuuuuu..", 5: "....uuuuuuu...", 8: "..sspppppss..."}),
          lambda g: put(lean(g, range(8, 14), -1), {3: "...uuuuuuuuuu.", 4: "...uuuuuuuuuuu", 5: "....uuuuuuu.u."}),
          lambda g: lean(g, range(8, 14), 1),
          lambda g: g],
         # espresso steam
         [lambda g: put(g, [(0, 2, "v")]),
          lambda g: put(g, [(0, 1, "v"), (1, 2, "v"), (0, 11, "v")]),
          lambda g: put(g, [(0, 12, "v"), (1, 1, "v")]),
          lambda g: g],
         # curtsy
         [lambda g: sink(g, 10), lambda g: sink(sink(g, 10), 10), lambda g: sink(g, 10), lambda g: g],
     ])

# Bombardiro Crocodilo — crocodile head on a grey bomber, hovering over the dock; bait is a "bomb".
skin("fan_bombardiro",
     {"T": 0x6A7484, "p": 0x8C96A6, "P": 0x6A7484, "g": 0x4CAF50, "G": 0x2E7D32, "Y": 0xFFD23F, "E": 0x4CAF50,
      "w": 0xFFFFFF, "m": 0xC0392B, "W": 0x55603A, "x": 0xD8DCE4, "b": 0x2B2B2B, "q": 0x0D1420,
      "r": 0xE8302F, "*": 0xBFE3FF},
     [
      "..............",
      ".T............",
      ".TT.....gY.gY.",
      ".TTppppppggggg",
      "..pprppppgwgwg",
      "..pppPpppmmmm.",
      "..pppppppgwgwg",
      "...WWWWWWWgg..",
      "....WWWWW.x...",
      "......b.......",
      "..............",
      "..............",
      "..............",
      "....qqqqqq....",
     ],
     blink="E", neck=6, chest=7, hand=(10, 8), pull_rows=range(0, 9),
     idle_extra=[lambda g: put(rise(g, 12), [(7, 10, "x"), (7, 9, "."), (7, 11, ".")])],
     fidgets=[
         # propeller goes BRRRRR
         [lambda g: put(g, [(8, 10, "."), (8, 9, "x"), (8, 11, "x")]),
          lambda g: g,
          lambda g: put(g, [(8, 10, "."), (8, 9, "x"), (8, 11, "x")]),
          lambda g: g],
         # drops a "bomb" (it's bait, relax)
         [lambda g: put(g, [(9, 6, "."), (10, 6, "b")]),
          lambda g: put(g, [(9, 6, "."), (11, 6, "b")]),
          lambda g: put(g, [(9, 6, "."), (12, 6, "b")]),
          lambda g: put(g, [(9, 6, "."), (12, 5, "***"), (11, 6, "*")]),
          lambda g: g],
         # jaw SNAP
         [lambda g: put(g, {5: "..pppPpppgggg.", 6: "..pppppppggggg"}),
          lambda g: g,
          lambda g: put(g, {5: "..pppPpppgggg.", 6: "..pppppppggggg"}),
          lambda g: g],
     ])

# Brr Brr Patapim — a little tree with a monkey face and ENORMOUS bare feet.
skin("fan_patapim",
     {"L": 0x3FA34D, "l": 0x2E7D38, "f": 0xB07A45, "F": 0x8A5A30, "e": 0x101018, "E": 0x8A5A30, "m": 0x5A2A1A,
      "t": 0x6E4526, "b": 0x8B5A2B, "s": 0xF1C9A5, "S": 0xC9926B, "z": 0xBFE3FF},
     [
      "....LLLLL.....",
      "..LLlLLLlLL...",
      ".LLLLLLLLLLL..",
      ".LlLLffffLLL..",
      ".LLLfeffefLL..",
      "..LLfffmffLL..",
      "...LLLffLLL...",
      ".....tttt.....",
      "....ttttttbb..",
      ".....tttt..b..",
      ".....tttt.....",
      "....tt..tt....",
      "..sssss.sssss.",
      ".sSsSss.sSsSss",
     ],
     blink="E", neck=6, chest=8, hand=(11, 8),
     idle_extra=[lambda g: put(g, {1: "..LlLLLlLLL...", 3: ".LLLLffffLlL.."})],
     fidgets=[
         # wiggles his gigantic toes
         [lambda g: put(g, {13: ".SsSsss.SsSsss"}),
          lambda g: put(g, {12: "..sssss.ssssss", 13: ".sSsSss.sSsSs."}),
          lambda g: put(g, {13: ".SsSsss.SsSsss"}),
          lambda g: g],
         # leaves rustle
         [lambda g: lean(g, range(0, 7), 1), lambda g: g, lambda g: lean(g, range(0, 7), -1), lambda g: g],
         # brr brr — shiver
         [lambda g: put(lean(g, range(0, 12), 1), [(2, 0, "z")]),
          lambda g: put(lean(g, range(0, 12), -1), [(1, 13, "z")]),
          lambda g: put(lean(g, range(0, 12), 1), [(3, 0, "z")]),
          lambda g: put(lean(g, range(0, 12), -1), [(2, 13, "z")]),
          lambda g: g],
     ])

# Doraemon Gigachad — THE showpiece. Robot-cat head with a chiseled stubbled jaw on a colossal body,
# collar + gold bell, 4D pocket, tiny legs (skipped leg day), one finger on the rod, other arm flexing.
DORA = [
    "....BBBBBB....",
    "...BBbbBbbB...",
    "...BwwkwwkwB..",
    "WWBwwwwwwRRwk.",
    "BBBkwwwkwwwwk.",
    "BBBwwkkkkkwwB.",
    "BDBBssssssssB.",
    ".B.BsssSsssB..",
    "BBBrrrrYrrrrBB",
    "BBBDwwwwwwDBBB",
    "BBDBwwDDwwBDBW",
    ".BBBwwPPPwBBB.",
    "..BBwDwwDwBB..",
    "....WW..WW....",
]
skin("fan_doraemon",
     {"B": 0x1E90E6, "D": 0x1260A8, "b": 0x9FB6CC, "w": 0xFFFFFF, "k": 0x101018, "R": 0xE8302F,
      "r": 0xD7263D, "Y": 0xFFC93C, "y": 0xFFF3A8, "s": 0x9FB3CB, "S": 0x5E7590, "P": 0xAEB6C2,
      "W": 0xF4F4F4, "o": 0xB5652B, "O": 0x7A3F17, "*": 0xFFFFFF, "m": 0x8A1E2A},
     DORA,
     hand=(13, 10), neck=7, chest=9, pull_rows=range(0, 10),
     blink_fn=lambda g: put(g, [(2, 4, "bbb"), (2, 8, "bbb")]),
     # idle: pecs bounce alternately, bell glints — the jaw never moves
     idle_extra=[lambda g: put(g, {10: "BBDBwwwDDwBDBW"}),
                 lambda g: put(g, [(8, 7, "y")]),
                 lambda g: put(g, {10: "BBDBwDDwwwBDBW"})],
     fidgets=[
         # reaches into the 4D pocket… pulls out a DORAYAKI… eats it in ONE bite
         [lambda g: put(g, [(11, 6, "yyy")]),
          lambda g: put(g, [(11, 6, "yyy"), (10, 6, "oOo")]),
          lambda g: put(g, [(8, 5, "oOo"), (9, 5, "ooo")]),
          lambda g: put(g, [(5, 5, "mmmmm"), (6, 5, "oOo")]),
          lambda g: put(g, [(5, 5, "kkkkk"), (4, 13, "*")]),
          lambda g: put(g, [(3, 13, "*"), (5, 13, "*")]),
          lambda g: g],
         # DOUBLE BICEP — the rod arm pops up too
         [lambda g: put(g, [(10, 13, "B"), (9, 12, "BB"), (7, 12, "BB"), (6, 12, "WW")]),
          lambda g: put(g, [(10, 13, "B"), (9, 12, "BB"), (7, 12, "BB"), (6, 12, "WW"), (9, 4, "wwwwww"), (0, 1, "*"), (1, 13, "*")]),
          lambda g: put(g, [(10, 13, "B"), (9, 12, "BB"), (7, 12, "BB"), (6, 12, "WW"), (0, 12, "*"), (2, 0, "*")]),
          lambda g: put(g, [(10, 13, "B"), (9, 12, "BB"), (7, 12, "BB"), (6, 12, "WW")]),
          lambda g: g],
         # slow confident nod + jaw SPARKLE
         [lambda g: sink(g, 7),
          lambda g: put(sink(g, 7), [(7, 13, "*")]),
          lambda g: put(g, [(6, 13, "*"), (7, 12, "*"), (5, 13, "y")]),
          lambda g: put(g, [(6, 13, "y")]),
          lambda g: g],
     ])

FAN = G.SKINS[N0:]


def swift_out(path):
    L = ["// GENERATED by scripts/gen_fan_skins.py — FAN PACK (non-commercial parody fan art). Edit the generator.",
         "// Remove the fan pack: delete this file + Core/FanSkins.swift, and drop `.merging(SkinGrids.fan)` in SkinArt.swift.",
         "", "extension SkinGrids {", "    static let fan: [String: Def] = ["]
    def g2s(g, ind):
        return "[\n" + "".join(f'{ind}    "{r}",\n' for r in g) + f"{ind}]"
    for sk in FAN:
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
        G.render_pngs(args[args.index("--png") + 1])   # renders originals + fan
    if "--swift" in args:
        swift_out(args[args.index("--swift") + 1])
    print("fan:", ", ".join(f"{s['id']}(idle{len(s['idle'])},fid{[len(f) for f in s['fidgets']]})" for s in FAN))
