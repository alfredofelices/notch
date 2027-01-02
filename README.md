<div align="center">

<img src="assets/icon.svg" width="128" alt="">

# Notch

**A live island at the top of your Mac.** Music, timers, battery, weather and your coding assistants, in the notch or in one drawn for you.

[**Download**](https://github.com/alfredofelices/notch/releases/latest) · macOS 15 or later · Apple silicon and Intel · Free and open source

[![CI](https://github.com/alfredofelices/notch/actions/workflows/ci.yml/badge.svg)](https://github.com/alfredofelices/notch/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

<img src="docs/images/island.png" alt="The open island showing music, coding assistants, timers, and weather with battery">

</div>

## What it does

- **Music.** Shows what is playing in any app, with artwork, a scrubber and controls.
- **Live activities.** Timers from the Clock app, and the progress of Claude Code and Codex, with the steps of their plan. Extra activities become small balls beside the island.
- **Files.** Drag files to the island to keep them at hand, then drag them out anywhere, or send them with AirDrop.
- **Voice recorder.** One click to record a note. Play it, or drag it into another app.
- **Answer your assistants.** When Claude Code or Codex asks for permission, the island opens on any desktop, even over a fullscreen app: read the command, then allow or deny it. Questions of Claude Code show their options.
- **Notices.** Charging, low battery, headphones, volume and brightness. They can replace the display macOS shows for the last two.
- **Token usage.** What Claude Code and Codex wrote and read today, and a chart of the week.
- **This Mac.** Processor, memory and disk at a glance.
- **Lock screen.** A player with large artwork and synced lyrics, plus widgets for weather, battery, timers and working coding assistants.
- **Your look.** Dark, Light, Glass or Clear Glass, with rounded screen corners and haptics if you want them.
- **Light on your Mac.** Written in Swift, and it only works when something changes: close to 0% CPU when idle.

<img src="docs/images/compact.png" alt="The closed island showing music, a timer, a coding assistant, and charging, headphones and volume notices">

<img src="docs/images/lock-screen.png" alt="The lock screen player: compact, with large artwork, and with lyrics">

## Install

1. Download `Notch-x.y.z.dmg` from the [latest release](https://github.com/alfredofelices/notch/releases/latest), open it, and drag Notch to Applications.
2. Open Notch. macOS blocks it the first time, because the app is not notarized by Apple (that needs a paid developer account).
3. Go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.

If you prefer the Terminal, this replaces steps 2 and 3. It tells macOS to skip its check of this app, so use it only if you trust the download:

```sh
xattr -dr com.apple.quarantine /Applications/Notch.app
```

Releases are built from this source by [GitHub Actions](.github/workflows/release.yml), and each comes with a SHA-256 checksum. You can also [build it yourself](#build-it-yourself).

**To uninstall,** turn off Launch at Login and Answer in the island, quit Notch from its menu bar icon, and move it to the Trash. `defaults delete io.github.alfredofelices.notch` removes its settings. Your recordings stay in your Music folder.

## Use it

- **Point** at the island, or click it, to open it.
- **Swipe** with two fingers on the open island to change page, or on the closed one to change song.
- **Drag files** to the island, and drop them on Keep or AirDrop. Drag a tile to take one file out, or the file count to take them all. Double-click opens a file.
- **Click a ball** to open that activity.
- **Lock screen:** click the artwork for the large player, then the speech bubble for lyrics.
- Settings are in the menu bar icon.

## Privacy

No account or analytics. Everything works without granting a permission, except two features that ask when you first use them:

| Permission | For | What Notch does with it |
|---|---|---|
| Microphone | The voice recorder | Uses it only while you record. Recordings stay in `Music/Notch Recordings` |
| Accessibility | Hiding the macOS volume and brightness display, off by default | Receives the keys for volume, brightness and media, and no others |

Notch contacts two services, and only for these features:

| Service | When | What is sent |
|---|---|---|
| [Open-Meteo](https://open-meteo.com/) | After you set a weather city | The city you type, then its coordinates rounded to 0.1° |
| [LRCLIB](https://lrclib.net/) | While the screen is locked and music plays | Title, artist, album and length of the song |

Lyrics are on by default. Turn them off in **Settings → Lock Screen**. Notch never reads your location.

**Answering coding assistants** is off until you turn it on in **Settings → Activities**. Notch then adds one hook to `~/.claude/settings.json` and `~/.codex/hooks.json`, after saving a copy, and removes it when you turn it off. Requests travel only between the assistant and Notch on this Mac, through a socket that other users cannot open. They are not stored. Notch never allows anything by itself: it offers Allow only when the whole command fits on screen. The first answer counts, so you can always answer in Claude Code instead. Codex shows its own dialog after 30 seconds without an answer in Notch, and runs the hook only after you trust it: run `codex` in Terminal and type `/hooks`.

For coding assistants and token usage, Notch reads the session files that Claude Code and Codex keep in your home folder. It never changes those files or sends them anywhere. Turn either off in **Settings → Activities**.

The plan of a coding assistant is shown only in the open island. The lock screen shows how far it is, never the project or the steps.

Files in the island are references: the originals stay where they are, and removing one from the island does not delete it. Only files without a lasting place, such as the preview of a new screenshot or a photo dragged from a browser, are copied to `~/Library/Application Support/Notch`.

While your Mac is locked, anyone in front of it can see and control your music. Turn that off in **Settings → Lock Screen**.

## Good to know

- Music, and the lock screen, rely on private parts of macOS. An update from Apple can break them until Notch is updated.
- Developed and tested on an M1 MacBook Air without a notch, on macOS 26. Macs with a notch, Intel Macs and macOS 15 are supported in the code but have had little or no testing: [reports are welcome](https://github.com/alfredofelices/notch/issues).
- The waveform is an animation. It does not follow the sound.
- Token usage counts what is in the files on this Mac. The limits of your plan are not in them.
- On a display without a notch, the island can cover the menus of an app that has many. Choose its width in **Settings → Appearance**.
- macOS may forget the Accessibility and microphone permissions when you update Notch, because it is not notarized. If a feature stops, remove Notch from that list in System Settings and allow it again.
- Codex tells when it is waiting for you only if you turned on answering in the island.

## Build it yourself

You need the Command Line Tools (`xcode-select --install`) and [CMake](https://cmake.org/). Xcode is not needed.

```sh
git clone https://github.com/alfredofelices/notch.git
cd notch
scripts/build-app.sh release
open build/Notch.app
```

| Command | What it does |
|---|---|
| `swift test` | Unit tests |
| `scripts/smoke.sh` | Checks music control against a fake player, after building the app |
| `scripts/measure.sh <pid>` | CPU and memory of a running copy |
| `scripts/package.sh` | Universal disk image |
| `swift run NotchApp --snapshots <folder>` | Draws every state of the views to PNG files |

`Sources/NotchCore` holds the logic, without any interface, and has the tests. `Sources/NotchApp` holds the views and everything that talks to macOS.

Issues and pull requests are welcome. For a new feature, please open an issue first. To publish a version, change it in `Support/Info.plist` and push a matching tag, such as `v1.0.1`.

## Credits

- [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) by Jonas van den Berg gives access to the music that is playing (BSD 3-Clause).
- Weather data by [Open-Meteo](https://open-meteo.com/), under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- Lyrics by [LRCLIB](https://lrclib.net/).
- Inspired by [Canopy](https://getcanopy.pro/) and the Dynamic Island. Notch is an independent project, not affiliated with Canopy or Apple, and shares no code or artwork with them.

[MIT License](LICENSE)
