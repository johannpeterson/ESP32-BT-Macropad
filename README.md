# ESP32 Bluetooth Macropad

An iPhone app plus an ESP32-S3 board that act together as a macro pad. The board plugs into a computer's USB port and acts as a keyboard. The app shows screens of buttons, and tapping a button sends its keystrokes to the board over Bluetooth, which types them on the computer.

Buttons can type text, press keys such as Enter, Tab, the arrows or F1–F24, and send shortcuts like `Ctrl+Shift+Esc` or `⌘⇧4`. You can add, edit, reorder and delete buttons in the app.

```
┌────────────┐   Bluetooth LE    ┌─────────────┐   USB keyboard   ┌──────────┐
│ iPhone app │ ────────────────▶ │  ESP32-S3   │ ───────────────▶ │ Computer │
│  buttons   │ ◀──── status ──── │  firmware   │                  │ Win/Mac  │
└────────────┘                   └─────────────┘                  └──────────┘
```

## Features
- **No software on the computer.** It sees an ordinary USB keyboard.
- **Windows and Mac screens.** Each screen is tagged with a platform, which sets how keys are labelled (Win/Alt vs ⌘/⌥) and which shortcuts are offered. Starter screens for both are included.
- **Paired and encrypted.** The board accepts commands only from a phone that has paired with it using a passkey. New phones are refused unless you open a pairing window with the BOOT button.
- **Validated before typing.** The board checks the whole macro first, so a corrupted message never produces partial output.
- **Status LED.** The onboard RGB LED glows dimly: green when connected, cyan while typing, blinking blue when ready to pair.
- **Backup.** Export all screens and buttons as a readable JSON file, and import them later. [`examples/sample-backup.json`](examples/sample-backup.json) has four ready-made screens: Windows, Mac, Text & Editing, and Terminal. [`examples/templates/`](examples/templates) has one-screen templates to edit in a text editor and import.

## Hardware
An **ESP32-S3** board, for example an ESP32-S3-DevKitC-1. The S3 is needed because it has both native USB, so it can act as a keyboard, and Bluetooth LE. The original ESP32, the S2, the C3 and the C6 can't do both.

Plug the computer into the board's native **USB** port, not the one labelled UART/COM.

## Getting started

### 1. Firmware
Requires [PlatformIO](https://platformio.org/).

```sh
cd firmware
cp include/secrets.example.h include/secrets.h   # then set your own passkey in it
pio run -t upload                                 # build and flash
pio device monitor                                # optional: serial log
```

See [firmware/README.md](firmware/README.md) for the LED meanings, pairing and bond reset, and how to test with nRF Connect.

### 2. iOS app
Requires Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen) and an iPhone running iOS 17 or later. Bluetooth doesn't work in the Simulator.

```sh
cd ios
echo 'DEVELOPMENT_TEAM = YOURTEAMID' > Local.xcconfig   # your Apple team ID (git-ignored)
xcodegen
open Macropad.xcodeproj
```

Select your iPhone and run. The first time, iOS asks for the passkey you set in `secrets.h`. See [ios/README.md](ios/README.md) for signing details.

### 3. Optional: load the sample buttons
Get [`examples/sample-backup.json`](examples/sample-backup.json) onto the phone, for example by AirDrop or by downloading it in Safari to Files. Then in the app choose **••• → Import Backup… → Add to My Screens**.

## Repository layout
| Path | Contents |
|---|---|
| [`DESIGN.md`](DESIGN.md) | Design decisions and the BLE protocol |
| [`firmware/`](firmware) | ESP32-S3 firmware (Arduino on PlatformIO, NimBLE, TinyUSB HID) |
| [`ios/`](ios) | iPhone app (SwiftUI, CoreBluetooth, SwiftData) |
| [`examples/`](examples) | Sample backup and editable screen templates to import into the app |

## Tests
```sh
cd firmware && pio test -e native      # protocol and keymap tests, run on your computer
cd ios && xcodebuild test -project Macropad.xcodeproj -scheme Macropad \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' CODE_SIGNING_ALLOWED=NO
```

## Limitations
- Text is typed as if the computer uses a **US keyboard layout**, so characters may come out wrong on other layouts.
- Text can contain printable ASCII only: no accented letters or emoji.
- A macro can be at most 2 KB.

## License
[MIT](LICENSE)
