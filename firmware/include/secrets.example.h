// Template for secrets.h (git-ignored). Copy it and choose your own passkey:
//   cp include/secrets.example.h include/secrets.h
#pragma once

#include <stdint.h>

// Six-digit passkey the iPhone asks for when pairing. Anyone who knows it can
// pair while the pairing window is open.
constexpr uint32_t kPairingPasskey = 123456;
