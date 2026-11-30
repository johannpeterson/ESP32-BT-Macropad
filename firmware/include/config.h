// Build-time settings for the macropad firmware.
#pragma once

#include <stdint.h>

// Name shown in the iPhone's Bluetooth list and the app's scanner.
#define MACROPAD_BLE_NAME "BT Macropad"

// Passkey the iPhone asks for when pairing. CHANGE THIS before real use:
// anyone who knows it can pair while the pairing window is open.
constexpr uint32_t kPairingPasskey = 123456;

// New phones can pair only while the pairing window is open: always when no
// phone is bonded yet, or for this long after a BOOT-button long press.
constexpr uint32_t kPairingWindowMs = 120000;

// Holding BOOT this long erases all bonds and opens the pairing window.
constexpr uint32_t kBondResetHoldMs = 3000;
constexpr int kBootButtonPin = 0;  // GPIO0 is BOOT on most ESP32-S3 boards

// Onboard WS2812 RGB status LED. GPIO48 on ESP32-S3-DevKitC-1 v1.0; v1.1
// boards use GPIO38. Set to -1 to disable.
constexpr int kStatusLedPin = 48;
// 0-255 per channel. WS2812s are dazzling at full power; ~6 is a soft glow.
constexpr uint8_t kLedBrightness = 6;

// Keystroke timing. The HID report send blocks until the host has polled, so
// these only add margin for slow host apps.
constexpr uint32_t kKeyPressMs = 5;
constexpr uint32_t kKeyReleaseMs = 5;

// Custom GATT service and characteristics (random 128-bit UUIDs).
#define MACROPAD_SERVICE_UUID "6f9a0001-2c4b-4f43-9a3e-6d1c7b5e8a10"
#define MACROPAD_MACRO_CHAR_UUID "6f9a0002-2c4b-4f43-9a3e-6d1c7b5e8a10"
#define MACROPAD_STATUS_CHAR_UUID "6f9a0003-2c4b-4f43-9a3e-6d1c7b5e8a10"
