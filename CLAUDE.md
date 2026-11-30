Bluetooth Macropad

# Overview

The goal of this project is a device, based on an ESP32 board, that acts as a keyboard macro pad when plugged into a computer and paired via Bluetooth to a controlling device.  The project has two components:
1. The code that runs on the ESP32, which mimics a keyboard, receives messages over Bluetooth and sends the sequences of keystrokes over USB to the computer.
2. An iOS app that sends sequences of keystrokes to the ESP32 over Bluetooth.  The app presents the user with screens containing buttons.  Each button sends a predetermined series of keystrokes to the ESP32.  The user can add, delete and edit these buttons from the app.  Each button has room for a short label designating the phrase that it sends.

