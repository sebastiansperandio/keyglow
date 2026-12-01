<img src="docs/images/icon.png" width="96" alt="Keyglow icon">

# Keyglow

**English** | [Español](README.es.md)

A native macOS app that controls the lighting of the **HyperX Alloy FPS RGB** keyboard. Paint key by key, pick the brightness and save it **to the keyboard's onboard memory**: your colors stay even after you quit the app or plug the keyboard into another computer. Nothing needs to run in the background.

![Keyglow](docs/images/keyglow.png)

## Features

- **Per-key colors** saved to the keyboard's 3 profiles (Fn+F1, Fn+F2, Fn+F3).
- **Live preview:** see every change on the keyboard as you paint, before you save it.
- **Per-profile brightness**, any value from 5 to 100% (Fn+↑/↓ on the keyboard only gives you 4 levels).
- **Themes:** 40+ themes *inspired* by games (Minecraft, Super Mario Bros., League of Legends, Valorant, Counter-Strike, Tetris, Pokémon, Elden Ring…), movies and TV shows (Stranger Things, Star Wars, The Matrix, Tron, The Simpsons…), plus moods like Fire, Ocean, Sunset and Christmas. Each one combines the game's or movie's colors with its important keys.
- **Your theme always in view:** the preview of the profile's theme stays in the sidebar, with an option to restore it if you've changed it.
- **From an image:** pick or drop an image and each key takes the color of what's underneath it.
- **Colors that match the screen:** the app converts colors so that dark shades don't look as bright as light ones, while keeping the hue. This correction was calibrated by photographing the keyboard (see `docs/PROTOCOL.md`).
- **Quick zones:** WASD, letters, numbers, symbols, editing, F1–F12, modifiers, navigation, arrows and numpad.
- **Key legends that follow your keyboard layout** (Ñ, ¿, Ç…), taken from your macOS settings.
- **Follows the keyboard:** if you switch profiles with Fn+F1/F2/F3, the app notices.
- Undo and redo, recent colors, and ⌥-click to pick a key's color.

## Compatibility

| | |
|---|---|
| Keyboard | HyperX Alloy FPS RGB (USB `0951:16DC`), **ISO** layout |
| System | macOS 14 or later |

- **ANSI (US) layout:** colors are saved the same way, but the drawing in the app doesn't match and the `\` key isn't mapped. See [Contributing](#contributing).
- **Other HyperX models** (Alloy Elite, Origins, etc.) use different protocols and are **not supported**.

## Installation

### Download

1. On the [latest release](https://github.com/sebastiansperandio/keyglow/releases/latest), under *Assets*, download **`Keyglow-x.y.z.zip`**. Don't download *Source code*: that's the source, not the app.
2. Unzip it and move **Keyglow.app** to your Applications folder.
3. Open it.

The app is signed and notarized by Apple. It runs on both Apple Silicon and Intel Macs.

### Build from source

You need Xcode 16 or later (Swift 6). The local build is called **Keyglow Dev** (it goes in `build/` and shows up in Spotlight as "Keyglow Dev") and uses a different bundle identifier, so it doesn't get mixed up with the installed version. It needs its own Input Monitoring permission.

```sh
git clone https://github.com/sebastiansperandio/keyglow.git
cd keyglow
scripts/build-app.sh --open
```

**Permission:** the first time, macOS asks for **Input Monitoring** permission (System Settings → Privacy & Security). It's needed because the keyboard talks over the same USB interface it uses for keystrokes. Keyglow only reads the profile-change messages: **it doesn't record what you type**.

After granting the permission, quit and reopen Keyglow.

> **Code signing:** if you have an "Apple Development" certificate in your keychain, the script uses it to sign the app and macOS remembers the permission between builds. Without a certificate the signature is ad hoc and macOS asks for the permission again on every build.

**OpenRGB:** while it's open, it holds the keyboard exclusively and Keyglow can't connect. Quit it before using Keyglow.

## How it works

The keyboard stores 3 profiles in its memory. For each profile, Keyglow writes:

- **The color of every key.**
- **A static effect with its brightness.**

For the live preview it uses the keyboard's "direct mode", which shows colors without saving them. The USB protocol was reverse-engineered; the details, what's confirmed and what's still unknown are in [`docs/PROTOCOL.md`](docs/PROTOCOL.md) (in Spanish).

## Project structure

| Path | Contents |
|---|---|
| `Sources/AlloyFPSKit` | Library: USB protocol, key layout and keyboard connection. No UI. |
| `Sources/Keyglow` | The SwiftUI app. |
| `Tests/AlloyFPSKitTests` | Protocol tests (`swift test`). |
| `tools/calibrate.swift` | Calibration: lights one LED at a time and records which key it is. |
| `tools/probe.py` | Protocol exploration tool (Python + hidapi). |
| `tools/camcal.py` | Color calibration with a camera: shows patterns, photographs them and measures how they look. |
| `scripts/` | Build the app (`build-app.sh`), publish a signed and notarized release (`release.sh`) and generate the icon (`make-icon.swift`). |
| `Themes/` | Themes bundled with the app (JSON, see `docs/THEMES.md`). |
| `calibration/` | Calibration output (position of each LED → key). |
| `docs/PROTOCOL.md` | Protocol documentation. |

## Contributing

What's needed most:

- **New themes:** they're JSON files in `Themes/`, no Swift required. The format and tips are in [`docs/THEMES.md`](docs/THEMES.md) (in Spanish).
- **Animated effects:** wave, breathing, color cycle and reactive. We know where the mode goes, but the parameters are still missing (see `docs/PROTOCOL.md`).
- **ANSI layout:** if you have the ANSI version of the keyboard, run the calibration and open a PR with the generated JSON:
  ```sh
  swift tools/calibrate.swift
  ```
  One key lights up at a time and you press the one that lit up. It takes about 10 minutes.

## Credits

- [OpenRGB](https://gitlab.com/CalcProgrammer1/OpenRGB): reference for this keyboard's direct mode.
- [Grabulosaure/hyperx_alloy_fps_rgb](https://github.com/Grabulosaure/hyperx_alloy_fps_rgb): annotated capture of the official software, key to understanding the profiles.

The LED map and the rest of the protocol were worked out through our own testing.

## Disclaimer

Independent project, not affiliated with HyperX, HP or Kingston. "HyperX" and "Alloy" are trademarks of their respective owners. Keyglow only sends lighting commands and doesn't modify the firmware, but you use it at your own risk.

## License

[MIT](LICENSE)
