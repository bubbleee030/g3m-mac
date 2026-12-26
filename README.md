# G3M for Mac

English | [繁體中文](README.zh-TW.md)

A native macOS app for changing the settings of the HECATE G3M Pro mouse (upgraded edition), which only has an official app for Windows.

![The Buttons page](docs/buttons.jpg)

This is an unofficial project. It is not made or endorsed by HECATE or Edifier.

## What it does

- **Buttons:** clicks, keyboard shortcuts, media keys, scrolling, DPI switching, rapid fire, macros, or off
- **DPI:** up to 6 stages, each with its own value and light color
- **Performance:** polling rate, lift-off distance, Motion Sync, linear correction, ripple control, sensor sleep
- **Macros:** record keys and mouse clicks (up to 70 events), edit the timing, choose how they repeat
- **Profiles:** create, switch, import and export, in the same file format as the Windows app
- **Mouse:** battery, firmware version, sleep time, long-distance mode, factory reset
- English and Traditional Chinese, light and dark

## Connections

| Connection | Change settings |
| --- | --- |
| USB cable | Yes |
| 2.4 GHz receiver | Yes |
| Bluetooth | Not directly. The mouse has no settings channel over Bluetooth, so the app keeps your changes and sends them the next time the mouse is on 2.4 GHz or USB. |

## Install

You need an Apple silicon Mac (M1 or later) with macOS 15 or later.

1. Download `G3M-for-Mac.zip` from the [latest release](https://github.com/bubbleee030/g3m-mac/releases/latest) and double-click it to unzip.
2. Drag **G3M for Mac** into your **Applications** folder.
3. Open it. macOS says it can't verify the app, because it isn't notarized by Apple. Click **Done**.
4. Go to **System Settings > Privacy & Security**, scroll down to the message about G3M for Mac, click **Open Anyway**, and confirm.
5. In **System Settings > Privacy & Security > Input Monitoring**, turn on **G3M for Mac**. macOS requires this before an app can talk to a mouse.
6. Quit the app and open it again, with the mouse connected by USB cable or the 2.4 GHz receiver.

Only do step 4 if you trust this project. You can also read the code and build the app yourself, as described below.

**Updating:** quit the app and replace it in Applications. If the new version can't see your mouse, select G3M for Mac in the Input Monitoring list, remove it with the **−** button, then open the app and allow it again.

## Build

You need an Apple silicon Mac with macOS 15 or later, and Xcode.

```sh
zsh build.sh
```

The app is written to `outputs/G3M for Mac.app`. On first launch, allow it under System Settings > Privacy & Security > Input Monitoring, then reopen it. macOS requires this before an app can talk to a mouse.

To keep that permission between builds, sign with your own certificate:

```sh
SIGNING_IDENTITY="your certificate name" zsh build.sh
```

## Tests

`Tests/Offline` checks the data formats and needs no mouse:

```sh
mkdir -p outputs
swiftc -swift-version 5 Tests/Offline/main.swift Sources/Core/*.swift -o outputs/offline && outputs/offline
```

`Tests/Live` writes each kind of setting to a connected mouse, reads it back, and restores the original. Quit the app first, and pass a folder for the backup.

## Good to know

- Tested on one mouse with firmware v3.15 and receiver firmware v1.02. Use it at your own risk.
- Factory reset is included but has not been tested.
- Firmware updates and receiver pairing are not included.
- Windows media key codes do nothing on a Mac, so the app sends media keys another way and converts them when you import a Windows profile.
- Importing a profile resets button slots the app does not show. Check the macros in a profile you got from someone else before using it.

## License

[MIT](LICENSE)
