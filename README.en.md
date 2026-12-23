<p align="center"><img src="docs/banner.svg" alt="Lisière" width="100%"></p>

<p align="center"><a href="README.md">Français</a> · <b>English</b></p>

<h3 align="center">Hold Right Option and your trackpad becomes a control surface.</h3>

<p align="center">
  <a href="https://github.com/GregJVDR/Lisiere/releases/latest"><img src="https://img.shields.io/github/v/release/GregJVDR/Lisiere?label=download&color=6b85ff" alt="Download the latest version"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-24242c" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Swift-AppKit%20%2B%20SwiftUI-24242c" alt="Swift, AppKit and SwiftUI">
</p>

<p align="center"><img src="docs/demo.webp" width="600" alt="Demo: volume on the right edge, brightness on the left edge, play/pause along the top, then a circle that opens Mission Control"></p>
<p align="center"><sub>The app's real overlay, driven by a simulated finger. The interface is in French only for now.</sub></p>

*Lisière* is French for the edge of a forest, or of a piece of fabric.

## Gestures

| Where | Gesture | Action |
|---|---|---|
| **Right edge** | slide up or down | Volume |
| **Left edge** | slide up or down | Brightness of the display under the pointer |
| **Top bar** | tap | Previous, Play/Pause, Next |
| **Centre** | draw a circle | Mission Control |

Release the key and the trackpad goes back to normal at once.

Six more shapes are recognised: four strokes (left, right, up, down) and two chevrons (Λ and V). In the settings, you can map them to an app, a keyboard shortcut or a shortcut from the Shortcuts app.

**Do you type with Right Option?** You still can: pressing any key cancels the surface, so special characters come out as usual.

## Install

1. Download the `.zip` file from the [latest release](https://github.com/GregJVDR/Lisiere/releases/latest) and open it.
2. Drag **Lisière** into your **Applications** folder, then open it.
3. macOS blocks the first launch. Go to **System Settings > Privacy & Security**, scroll down to the message about Lisière and click **Open Anyway**.
4. The setup window opens. Grant **Accessibility** and, if it asks, **Input Monitoring**.

> [!IMPORTANT]
> The app is not notarized: Apple has not scanned it, which is why step 3 is needed. If you prefer, read the code and [build it yourself](#build). macOS may ask for the permissions again after an update.

## Privacy

- Lisière never connects to the internet.
- It knows that a key was pressed, so it can step aside while you type, but it does not read which one, apart from modifier keys.
- Finger positions are only used while you hold the key, and are never stored.

## Settings

Trigger key, hold or toggle, delays, zone sizes, sensitivity, actions and overlay position can all be changed from the menu bar icon. Settings can be exported and imported as JSON, and a partial file works too:

```json
{
  "trigger": { "key": "rightOption", "mode": "hold", "delay": 0.12 },
  "gestures": {
    "circle": { "kind": "missionControl" },
    "chevronDown": { "kind": "openApp", "argument": "/System/Applications/Notes.app" }
  }
}
```

## Limits

- **Private APIs.** macOS has no public API for reading finger positions in the background. A system update can therefore break the app, and the Mac App Store is not an option.
- **Tested** on the built-in trackpad of an Apple Silicon MacBook Pro running macOS 27.2. The code supports Magic Trackpad and Intel Macs, but neither has been tested yet.
- **External displays.** Brightness control depends on the display, the cable and the adapter. If a display does not respond, the app says so.
- **Mouse.** It is frozen too while the surface is active.

The [technical note](docs/NOTE-TECHNIQUE.md) (in French) has the details.

## Build

You need Xcode 16 or later. There are no dependencies.

```bash
git clone https://github.com/GregJVDR/Lisiere.git && cd Lisiere
```

```bash
scripts/install.sh   # builds, signs and installs into /Applications
```

```bash
scripts/test.sh      # runs the unit tests
```

With `xcodebuild` directly:

```bash
xcodebuild -project Lisiere.xcodeproj -scheme Lisiere -configuration Release -derivedDataPath build.noindex/DerivedData build
```

<details>
<summary><b>Architecture</b></summary>

```
Lisiere/
  App/         startup, menu bar, ControlSession (ties the layers together)
  Input/       trigger key (CGEventTap), trackpad reading, pointer blocking
  Gestures/    zones, finger tracking, shape recognition (pure code)
  Actions/     volume, brightness, DDC, media, Mission Control
  HUD/         transparent panel and views
  Settings/    JSON model, storage, settings window
  Onboarding/  permissions and setup window
LisiereTests/  unit tests
scripts/       install, tests, icon, animation, public archive
```

A touch frame goes through `TrackpadReader`, `GestureEngine` and `ControlSession`, which then runs the action and updates the overlay. Slow writes (Bluetooth, DDC) have their own queue and only keep the latest value.

</details>
