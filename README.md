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
Skins for the fisher, bought with gold. The Fan Pack holds unofficial, non-commercial fan tributes to
characters from other works and internet memes. See [Disclaimer](#disclaimer).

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
scripts/release.sh 0.4.0
```
Bumps `VERSION`, commits, tags `v0.4.0` and pushes. The **Release** workflow then builds the universal
app, smoke-tests it, signs the Sparkle appcast with the `SPARKLE_PRIVATE_KEY` repository secret, and
creates a **draft** GitHub release with the zip, `appcast.xml` and `SHA256SUMS`. Publish the draft and
installed apps pick it up (`releases/latest/download/appcast.xml`).

The EdDSA private key never lives in the repo: locally it's in the Keychain (`notchfish-sparkle-ed25519`),
in CI it's the repository secret. The public key is `sparkle-public-key.txt`.

## Layout
- `Core/` — game state machine, economy, catalog, skins, persistence (`~/Library/Application Support/NotchFish/`)
- `Scene/` — SpriteKit strip (water, fisher, catches), pixel art, synthesized sound & music, music player
- `Platform/` — notch island (morphing shape, peek card, rim effects), app delegate, display picker, updates
- `UI/` — main window (Aquarium, Music, Wardrobe, Shop, Fish-dex, Settings)
- `scripts/` — art import, appcast and release helpers

## Disclaimer

NotchFish is an independent, free, non-commercial fan project.

**Fan Pack.** The Fan Pack skins are unofficial parody tributes. Doraemon, Nobita, Suneo and Gian/Chaien
are characters of Fujiko Pro / Shogakukan; the "Italian brainrot" characters (Tung Tung Tung Sahur,
Tralalero Tralala, Ballerina Cappuccina, Bombardiro Crocodilo, Brr Brr Patapim) belong to their
respective creators. NotchFish is not affiliated with, endorsed by, or supported by any of them, and
the names are used only to identify the characters being parodied. Nothing is sold: skins are bought
with in-game gold only.

**YouTube.** YouTube playback uses [yt-dlp](https://github.com/yt-dlp/yt-dlp), which NotchFish does not
bundle; it uses your own install or downloads the official build on request. NotchFish is not
affiliated with YouTube or Google. You are responsible for how you use it, including compliance with
YouTube's terms of service and applicable law. Downloaded audio stays in a local cache on your Mac.

The software is provided "as is", without warranty of any kind; see [LICENSE](LICENSE). If you hold
rights to any of the characters above and want something changed or removed, open an issue and it
will be taken down.

## License
MIT — see [LICENSE](LICENSE). The MIT license covers the code; it grants no rights to third-party
characters.
