# BT Macropad firmware (ESP32-S3)

## Build, flash, test
```sh
pio run -e esp32s3 -t upload   # flash over the board's native "USB" port
pio device monitor             # serial log
pio test -e native             # protocol unit tests, run on your computer
```
Upload reboots the board into its bootloader over native USB (the "1200 bps touch").
If that fails, hold BOOT, tap RESET, release BOOT, and retry.

Before the first build, create your local secrets file and choose a passkey:
```sh
cp include/secrets.example.h include/secrets.h   # git ignores secrets.h
```
Without it, the build warns and uses the example passkey `123456`.

## Layout
- `src/main.cpp`: USB keyboard, BLE service, pairing gate, BOOT-button bond reset.
- `lib/macro_protocol/`: framing, payload validation and the US keymap. It has no Arduino dependencies.
- `include/config.h`: name, UUIDs, LED and timing.
- `include/secrets.h`: the pairing passkey. It is git-ignored; `secrets.example.h` is the template.

## Status LED
The onboard RGB LED glows dimly. Set its brightness and pin in `config.h`. If it stays
dark, try `kStatusLedPin = 38`, which DevKitC-1 v1.1 boards use.

| LED | Meaning |
|---|---|
| off | no phone connected |
| blinking blue | ready to pair a new phone |
| amber | phone connected, still pairing or encrypting |
| green | connected and secured: ready to type |
| cyan | typing a macro |

## Pairing
- With no bonded phone, the first phone to connect can pair using the passkey.
- After that, new phones are rejected. Hold **BOOT for 3 s** to erase all bonds and open a 2-minute pairing window.
- If you re-flash and pairing gets stuck, use "Forget This Device" on the iPhone.

## Testing without the iOS app (nRF Connect)
1. Plug the board into the computer and open a text editor there.
2. In nRF Connect on the iPhone, connect to **BT Macropad**.
3. Subscribe to the status characteristic `6f9a0003-…`. iOS asks for the passkey here.
4. Write these hex values to the macro characteristic `6f9a0002-…`:

| Hex | Types |
|---|---|
| `0103010201050048656C6C6F020028` | `Hello` then Enter |
| `02030101020815` | Win+R (on a Mac: Cmd+R) |

Status notifications are `ok:<id>`, `busy:<id>`, or `err:<id>:<reason>`.

### Building a frame by hand
```
01 03 | 01 02 | 01 05 00 48 65 6C 6C 6F | 02 00 28
id fl | ver n | TEXT len=5  "Hello"      | CHORD mods=0 usage=Enter
```
