# Bluetooth Macropad — Design Decisions

## Hardware
- **Board: ESP32-S3.** It is the only common ESP32 variant with both native USB OTG (needed to act as a USB HID keyboard) and Bluetooth LE. Any S3 dev board works, e.g. ESP32-S3-DevKitC-1 or Seeed XIAO ESP32S3.
- Powered by the host computer's USB port, which also carries the keystrokes.

## Wireless link
- **Bluetooth Low Energy, custom GATT service.** iOS apps cannot use Classic Bluetooth serial (SPP) without MFi, so the app uses CoreBluetooth against a custom BLE service.
- **Security:** keystroke injection is sensitive, so the device requires LE Secure Connections pairing with a passkey, bonds with the phone, and ignores writes from unbonded centrals. A long press on the board's BOOT button (or a fresh flash) clears bonds and re-enters pairing mode.

## Firmware
- **Arduino framework via PlatformIO.**
- USB: `USB.h` + `USBHIDKeyboard` (built on TinyUSB in arduino-esp32).
- BLE: NimBLE-Arduino (lighter and more reliable than Bluedroid).
- The firmware is a **stateless relay**: it receives a macro, types it, and reports the result. It stores no macros.

## Where macros live
- **On the phone only.** The app owns all screens and buttons and persists them locally (SwiftData, with JSON export/import for backup). Tapping a button sends the full keystroke sequence.

## What a macro can contain
A macro is an ordered list of steps:
- **Text:** printable ASCII typed as-is (US layout; the editor rejects other characters in v1).
- **Key/chord:** one key (Enter, Tab, Esc, arrows, F1–F24, Home/End, PgUp/PgDn, Delete, Backspace, etc.) plus optional modifiers (Ctrl, Shift, Alt, GUI), e.g. `Ctrl+Shift+Esc`.

The firmware adds a small fixed delay between keystrokes for reliability. There is no user-facing delay/hold/repeat scripting in v1.

## Target OS: Windows first, macOS supported
- USB HID is OS-neutral: **Cmd and Win are the same HID key (GUI), and Option and Alt are the same key.** The bytes on the wire don't change between platforms.
- Each **screen** has a platform tag (Windows / macOS). It only changes how the editor labels modifiers (Win/Alt vs Cmd/Option) and which presets it offers (e.g. `Ctrl+C` vs `Cmd+C`). The user keeps a "Windows" screen and a "Mac" screen side by side.
- The host keyboard layout is assumed to be **US QWERTY**.

## BLE protocol (draft)
Service `Macropad` with two characteristics:
| Characteristic | Properties | Purpose |
|---|---|---|
| `macro` | Write (with response), encrypted | Receives macro frames |
| `status` | Notify, encrypted | Reports `ok:<msg_id>` / `busy:<msg_id>` / `err:<msg_id>:<reason>` after each macro |

UUIDs: service `6f9a0001-2c4b-4f43-9a3e-6d1c7b5e8a10`, macro `…0002…`, status `…0003…` (same suffix). Error reasons are listed in `firmware/lib/macro_protocol/src/macro_protocol.cpp` (`errorName`), plus `usb_not_ready`.

Macro payload (binary, little-endian):
```
[version:u8][step_count:u8] then per step:
  TEXT:  [0x01][len:u16][ascii bytes...]
  CHORD: [0x02][modifier_mask:u8][hid_usage:u8]
```
- The ESP32 maps ASCII to HID usages with a US-layout table. Chords carry raw HID usage codes, so the app decides what the keys are.
- **Framing:** payloads can exceed the BLE MTU (~180 bytes on iOS), so each write is `[msg_id:u8][flags:u8 (FIRST|LAST)][chunk...]`. The firmware reassembles the chunks and starts typing on LAST. Maximum macro size: 2 KB.
- The firmware answers `busy` if a macro arrives while it is still typing the previous one.

## iOS app
- SwiftUI + CoreBluetooth, iOS 17+ (for SwiftData).
- Main view: a grid of buttons for the current screen, swipe between screens, and a connection-status indicator.
- Data: SwiftData. Screens hold buttons, and each button's steps are stored as JSON. Starter Windows and Mac screens are created on first launch.
- Edit mode: add, delete, reorder and edit buttons. Each button has a short label (about 12 chars) and an optional color. The step editor has text fields plus a chord picker.
- Auto-reconnects to the bonded macropad.

## Status LED
The onboard WS2812 shows the link state at low brightness: off, blinking blue, amber,
green or cyan (details in `firmware/README.md`).

## Backup
The app's ••• menu has Export Backup and Import Backup. A backup is a readable JSON
file (`format: "bt-macropad-backup"`, `version: 1`) with screens, buttons and steps.
Steps look like `{"type":"text","text":"…"}` or
`{"type":"key","modifiers":["ctrl"],"usage":6}`. Import validates the whole file
first, then either adds its screens to the existing ones or replaces them all.

## Open questions
- Should the screen's platform tag also be switchable globally (one tap: "I'm on the Mac now")?
- Should the phone also send a "type speed" setting?
