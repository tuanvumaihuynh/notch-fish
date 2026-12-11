# NotchFish

A chill idle fishing game that lives around your MacBook's notch. Your fisher casts and reels on
their own while you work; you only glance at it. Free and open source (MIT).

## Install
1. Download `NotchFish-<version>.zip` from [Releases](https://github.com/tuanvumaihuynh/notch-fish/releases/latest),
   unzip it, and drag **NotchFish.app** into **/Applications**.
2. The app isn't notarized (no paid Apple developer account), so clear the download quarantine once:
   ```
   xattr -dr com.apple.quarantine /Applications/NotchFish.app
   ```
3. Open it. Later versions arrive through **Check for Updates…** in the menu-bar fish menu (Sparkle).

Requires macOS 14+. Works on Macs without a notch too: the strip floats at the top of the screen.
Pick the screen in the menu-bar menu → **Show On Display**.

## How it plays
- **Fully automatic.** The fisher casts, waits (every cast is a little different), hooks and lands fish.
  Some fish slip away — that's fishing.
- **Hover the notch** → it opens into a peek card: last catch, today's haul, now playing.
- **Lucky Bite** → the notch glows gold for ~12s. Click it to land that fish for ×2 gold. Ignore it and
  nothing is lost.
- **Click the notch** (any other time) → opens the NotchFish window: Aquarium, Music, Wardrobe,
  Tackle Shop, Fish-dex, Settings.
- Mouse only — no hotkeys. Pauses itself while your camera is on (meetings).
- Keeps catching while you're away, up to your Bucket's capacity.

## Music
- **Lo-fi, Rain, Night pond** — generated on your Mac, no files or streaming.
- **My Music** — add songs or whole folders (mp3, m4a, wav, flac, aiff…), or drop them on the list.
- **YouTube** — paste a YouTube or YT Music link (a video or a playlist). Playback uses
  [yt-dlp](https://github.com/yt-dlp/yt-dlp): NotchFish uses your installed copy (`brew install yt-dlp`)
  or downloads the official standalone build once on request.
- When Spotify or Apple Music starts playing, NotchFish pauses its music and resumes when they stop.

## Wardrobe & Fan Pack
Skins for the fisher, bought with gold. The Fan Pack contains fan-made pixel tributes to characters
from other works. They are unofficial and not affiliated with or endorsed by their rights holders;
they'll be removed on request.

## Build & run
```
./build.sh            # release build → build/NotchFish.app
./build.sh run        # build and (re)launch
./build.sh debug run  # debug build: status menu adds DEBUG grant/bite items
./build.sh dist       # universal (arm64 + x86_64) build → build/NotchFish-<version>.zip
```
Requires Swift 5.9+.

## Releasing
```
scripts/release.sh 0.4.0 "What's new"
```
Bumps `VERSION`, builds the universal zip, signs the Sparkle appcast with the EdDSA key from the
Keychain (`notchfish-sparkle-ed25519`, or `SPARKLE_PRIVATE_KEY`), tags, pushes and publishes a GitHub
release with the zip and `appcast.xml`. Installed apps read
`releases/latest/download/appcast.xml` and update themselves.

## Layout
- `Core/` — game state machine, economy, catalog, skins, persistence (`~/Library/Application Support/NotchFish/`)
- `Scene/` — SpriteKit strip (water, fisher, catches), pixel art, synthesized sound & music, music player
- `Platform/` — notch island (morphing shape, peek card, rim effects), app delegate, display picker, updates
- `UI/` — main window (Aquarium, Music, Wardrobe, Shop, Fish-dex, Settings)
- `scripts/` — art import, appcast and release helpers

## License
MIT — see [LICENSE](LICENSE).
