# NotchFish

A chill idle fishing game that lives around your MacBook's notch. Your fisher casts and reels on
their own while you work; you only glance at it.

## How it plays
- **Fully automatic.** The fisher casts, waits (every cast is a little different), hooks and lands fish.
  Some fish slip away — that's fishing.
- **Hover the notch** → it morphs open into a peek card: last catch, today's haul.
- **Lucky Bite** → the notch glows gold for ~12s. Click it to land that fish for ×2 gold. Ignore it and
  nothing is lost.
- **Click the notch** (any other time) → opens the NotchFish window: Aquarium, Tackle Shop, Fish-dex,
  Settings.
- Mouse only — no hotkeys. Pauses itself while your camera is on (meetings).
- Keeps catching while you're away, up to your Bucket's capacity.

## Build & run
```
./build.sh            # release build → build/NotchFish.app
./build.sh run        # build and (re)launch
./build.sh debug run  # debug build: status menu adds "Grant 5000g" and "Bite Now"
```
Requires macOS 14+, Swift 5.9+. The menu-bar fish icon has Open / Pause / Hide strip / Quit.

## Layout
- `Core/` — game state machine, economy, catalog, persistence (`~/Library/Application Support/NotchFish/save-v2.json`)
- `Scene/` — SpriteKit strip (water, fisher, catches), pixel art, synthesized sounds
- `Platform/` — notch island (spring-morphing shape, peek card, mouse handling), app delegate, camera monitor
- `UI/` — main window (Aquarium, Shop, Fish-dex, Settings)
