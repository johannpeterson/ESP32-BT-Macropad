# Macropad iOS app

SwiftUI + CoreBluetooth, iOS 17+. The Xcode project is generated from `project.yml`
by [XcodeGen](https://github.com/yonaskolb/XcodeGen). After adding or removing files,
or after changing `project.yml`, run `xcodegen` in this folder.

## Run on your iPhone
Bluetooth doesn't work in the Simulator, so you need a real device.
1. `open Macropad.xcodeproj`
2. Set your Apple team. Either put it in `Local.xcconfig`, which git ignores:
   `echo 'DEVELOPMENT_TEAM = YOURTEAMID' > Local.xcconfig`, then run `xcodegen`,
   or choose it under Macropad target → Signing & Capabilities (`xcodegen` resets that).
   If Xcode says the identifier is taken, change `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml`.
3. Plug in the iPhone, select it as the run destination, then press Run (⌘R).
   The first time, you'll need to enable Developer Mode on the phone
   (Settings → Privacy & Security) and trust the developer certificate
   (Settings → General → VPN & Device Management).

## Tests
    xcodebuild test -project Macropad.xcodeproj -scheme Macropad \
      -destination 'platform=iOS Simulator,name=iPhone 16 Pro' CODE_SIGNING_ALLOWED=NO

## Layout
- `Macropad/Protocol/`: `MacroStep`, HID keys and modifiers, and the wire encoder
  (it must match `firmware/lib/macro_protocol`)
- `Macropad/Bluetooth/MacropadLink.swift`: scanning, connecting, pairing, auto-reconnect,
  sending macros and matching status replies
- `Macropad/Model/`: SwiftData models (`MacroScreen` → `MacroButton`), platform labels and
  presets, the key catalog, the smart-punctuation sanitizer and first-launch seed data
- `Macropad/Views/`: `RootView` (swipeable screens and toolbar), `ScreenPage` (button grid and
  drag-to-reorder), `ButtonEditorView` (label, color, steps, chord picker),
  `ScreenSettingsView` and `LogView`
- `Tools/make-icon.swift`: draws the app icon into `Assets.xcassets`
  (run `swift Tools/make-icon.swift` after editing it)
- `Macropad/Model/Backup.swift`: the JSON backup format, validation and restore. Export and
  import are in the ••• menu.
