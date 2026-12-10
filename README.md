# NotchFish 🎣

A tiny idle fishing game that lives in your MacBook's notch / menu bar.
Fish bite while you work; hook them with one click or a global hotkey, sell them for gold,
pick TFT-style augments each expedition, and pull lures & pets from the pearl gacha.

## Controls
| Action | Mouse | Keyboard (works from any app) |
|---|---|---|
| Hook / reel (hit the green zone) | Click the strip | `⌃⌥R` |
| Open drawer | Hover the strip | `⌃⌥F` (keyboard mode) |
| In keyboard mode | — | `←/→` tabs · `↑/↓` select · `Enter` buy/pull · `1-3` pick augment · `R` reroll · `Space` reel · `Esc` exit |

Keyboard mode returns focus to your previous app on `Esc` or after 8s idle.
The game auto-pauses while your camera is in use (toggle in the 🐟 menu bar menu).

## Build
Requires macOS 14+, Swift 5.9+ (Xcode 15+).

```sh
./build.sh run         # release build → build/NotchFish.app, then launch
./build.sh debug run   # debug build (adds "Grant gold/pearls" to the menu)
```

Save file: `~/Library/Application Support/NotchFish/save.json`.
