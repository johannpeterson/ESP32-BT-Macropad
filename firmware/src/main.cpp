// BT Macropad firmware for ESP32-S3.
//
// Receives macros from the iOS app over a BLE GATT service and types them on
// the host computer as a USB HID keyboard. See ../DESIGN.md for the protocol.

#include <Arduino.h>
#include <NimBLEDevice.h>

#include <atomic>

#include "USB.h"
#include "USBHIDKeyboard.h"
#include "config.h"
#include "macro_protocol.h"

namespace {

USBHIDKeyboard keyboard;

NimBLECharacteristic* statusChar = nullptr;
macro::FrameAssembler assembler;

// A validated macro handed from the BLE task to loop(), which does the typing.
// jobPending is set by the BLE task and cleared by loop() after typing.
uint8_t jobBuf[macro::kMaxMacroBytes];
size_t jobLen = 0;
uint8_t jobId = 0;
std::atomic<bool> jobPending{false};

std::atomic<bool> usbMounted{false};

// BLE link state, for the status LED.
enum class Link : uint8_t { Idle, Connected, Secured };
std::atomic<Link> link{Link::Idle};

// Pairing gate. New bonds are accepted only while the window is open.
uint32_t pairingWindowUntil = 0;
NimBLEAddress bondsAtConnect[CONFIG_BT_NIMBLE_MAX_BONDS];
int bondsAtConnectCount = 0;

bool pairingWindowOpen() {
  return NimBLEDevice::getNumBonds() == 0 ||
         (int32_t)(pairingWindowUntil - millis()) > 0;
}

void notifyStatus(const char* fmt, ...) {
  char msg[64];
  va_list args;
  va_start(args, fmt);
  vsnprintf(msg, sizeof(msg), fmt, args);
  va_end(args);
  Serial.printf("status: %s\n", msg);
  if (statusChar) {
    statusChar->setValue(reinterpret_cast<const uint8_t*>(msg), strlen(msg));
    statusChar->notify();
  }
}

// ------------------------------------------------------------------ USB

// ------------------------------------------------------------------ status LED
//   off           no phone connected
//   blinking blue ready to pair a new phone (no bonds yet, or after BOOT reset)
//   amber         phone connected, pairing / encrypting
//   green         phone connected and secured: ready to type
//   cyan          typing a macro

void setLed(uint8_t r, uint8_t g, uint8_t b) {
  static int32_t last = -1;
  if (kStatusLedPin < 0) return;
  const int32_t packed = (r << 16) | (g << 8) | b;
  if (packed == last) return;  // the LED holds its color; only write changes
  last = packed;
  neopixelWrite(kStatusLedPin, r, g, b);
}

void updateLed(bool typing) {
  constexpr uint8_t B = kLedBrightness;
  if (typing) return setLed(0, B, B);
  switch (link.load()) {
    case Link::Secured: return setLed(0, B, 0);
    case Link::Connected: return setLed(B, B / 2, 0);
    case Link::Idle:
      if (pairingWindowOpen() && (millis() / 500) % 2 == 0) return setLed(0, 0, B);
      return setLed(0, 0, 0);
  }
}

void onUsbEvent(void*, esp_event_base_t base, int32_t id, void*) {
  if (base != ARDUINO_USB_EVENTS) return;
  switch (id) {
    case ARDUINO_USB_STARTED_EVENT: usbMounted = true; break;
    case ARDUINO_USB_STOPPED_EVENT: usbMounted = false; break;
    default: break;
  }
}

void tap(uint8_t modifiers, uint8_t usage) {
  KeyReport report = {};
  report.modifiers = modifiers;
  report.keys[0] = usage;
  keyboard.sendReport(&report);
  delay(kKeyPressMs);

  KeyReport released = {};
  keyboard.sendReport(&released);
  delay(kKeyReleaseMs);
}

void typeMacro(const uint8_t* payload, size_t len) {
  macro::StepReader reader(payload, len);
  macro::Step step;
  while (reader.next(step)) {
    if (step.type == macro::kStepText) {
      for (uint16_t i = 0; i < step.textLen; i++) {
        uint8_t mods, usage;
        macro::asciiToHid(step.text[i], mods, usage);  // validated already
        tap(mods, usage);
      }
    } else {
      tap(step.modifiers, step.usage);
    }
  }
}

// ------------------------------------------------------------------ BLE

class MacroCallbacks : public NimBLECharacteristicCallbacks {
  void onWrite(NimBLECharacteristic* c, NimBLEConnInfo&) override {
    NimBLEAttValue value = c->getValue();
    const uint8_t* data = value.data();
    const size_t len = value.length();
    const uint8_t frameId = len > 0 ? data[0] : 0;

    switch (assembler.feed(data, len)) {
      case macro::FrameAssembler::Result::Incomplete:
        return;
      case macro::FrameAssembler::Result::Error:
        notifyStatus("err:%u:%s", frameId, macro::errorName(assembler.error()));
        return;
      case macro::FrameAssembler::Result::Complete:
        break;
    }

    const uint8_t id = assembler.msgId();
    const macro::Error err =
        macro::validate(assembler.payload(), assembler.payloadLen());
    if (err != macro::Error::None) {
      notifyStatus("err:%u:%s", id, macro::errorName(err));
      return;
    }
    if (!usbMounted) {
      notifyStatus("err:%u:usb_not_ready", id);
      return;
    }
    if (jobPending) {
      notifyStatus("busy:%u", id);
      return;
    }
    memcpy(jobBuf, assembler.payload(), assembler.payloadLen());
    jobLen = assembler.payloadLen();
    jobId = id;
    jobPending = true;
  }
};

class ServerCallbacks : public NimBLEServerCallbacks {
  void onConnect(NimBLEServer*, NimBLEConnInfo& info) override {
    Serial.printf("connected: %s\n", info.getAddress().toString().c_str());
    link = Link::Connected;
    // Remember who was bonded before this connection, so a bond created
    // during it can be recognised as new.
    bondsAtConnectCount = NimBLEDevice::getNumBonds();
    for (int i = 0; i < bondsAtConnectCount; i++) {
      bondsAtConnect[i] = NimBLEDevice::getBondedAddress(i);
    }
  }

  void onDisconnect(NimBLEServer*, NimBLEConnInfo&, int reason) override {
    Serial.printf("disconnected (reason %d)\n", reason);
    link = Link::Idle;
    NimBLEDevice::startAdvertising();
  }

  uint32_t onPassKeyDisplay() override { return kPairingPasskey; }

  void onAuthenticationComplete(NimBLEConnInfo& info) override {
    NimBLEServer* server = NimBLEDevice::getServer();
    if (!info.isEncrypted() || !info.isAuthenticated() || !info.isBonded()) {
      Serial.println("auth failed or not bonded; disconnecting");
      server->disconnect(info.getConnHandle());
      return;
    }

    const NimBLEAddress id = info.getIdAddress();
    bool known = false;
    for (int i = 0; i < bondsAtConnectCount; i++) {
      if (bondsAtConnect[i] == id) known = true;
    }
    // bondsAtConnectCount == 0 means first-ever pairing, which is allowed.
    if (!known && bondsAtConnectCount > 0 &&
        (int32_t)(pairingWindowUntil - millis()) <= 0) {
      Serial.printf("rejecting new bond from %s: pairing window closed\n",
                    id.toString().c_str());
      NimBLEDevice::deleteBond(id);
      server->disconnect(info.getConnHandle());
      return;
    }
    Serial.printf("secured: %s\n", id.toString().c_str());
    link = Link::Secured;
  }
};

void startBle() {
  NimBLEDevice::init(MACROPAD_BLE_NAME);
  NimBLEDevice::setSecurityAuth(/*bonding=*/true, /*mitm=*/true, /*sc=*/true);
  NimBLEDevice::setSecurityIOCap(BLE_HS_IO_DISPLAY_ONLY);
  NimBLEDevice::setSecurityPasskey(kPairingPasskey);

  NimBLEServer* server = NimBLEDevice::createServer();
  server->setCallbacks(new ServerCallbacks());

  NimBLEService* service = server->createService(MACROPAD_SERVICE_UUID);

  // Requiring authenticated encryption makes iOS pair (with the passkey)
  // before the first write is accepted.
  NimBLECharacteristic* macroChar = service->createCharacteristic(
      MACROPAD_MACRO_CHAR_UUID, NIMBLE_PROPERTY::WRITE |
                                    NIMBLE_PROPERTY::WRITE_ENC |
                                    NIMBLE_PROPERTY::WRITE_AUTHEN);
  macroChar->setCallbacks(new MacroCallbacks());

  statusChar = service->createCharacteristic(
      MACROPAD_STATUS_CHAR_UUID, NIMBLE_PROPERTY::READ |
                                     NIMBLE_PROPERTY::READ_ENC |
                                     NIMBLE_PROPERTY::READ_AUTHEN |
                                     NIMBLE_PROPERTY::NOTIFY);
  statusChar->setValue("ready");

  // A 128-bit UUID plus the name won't fit in 31 bytes, so the name goes in
  // the scan response.
  NimBLEAdvertisementData advData;
  advData.setFlags(BLE_HS_ADV_F_DISC_GEN | BLE_HS_ADV_F_BREDR_UNSUP);
  advData.addServiceUUID(NimBLEUUID(MACROPAD_SERVICE_UUID));
  NimBLEAdvertisementData scanData;
  scanData.setName(MACROPAD_BLE_NAME);

  NimBLEAdvertising* adv = NimBLEDevice::getAdvertising();
  adv->setAdvertisementData(advData);
  adv->setScanResponseData(scanData);
  adv->start();
}

// ------------------------------------------------------------------ BOOT button

void pollBootButton() {
  static uint32_t pressedAt = 0;
  static bool handled = false;

  if (digitalRead(kBootButtonPin) == LOW) {
    if (pressedAt == 0) pressedAt = millis();
    if (!handled && millis() - pressedAt >= kBondResetHoldMs) {
      handled = true;
      Serial.println("BOOT held: erasing bonds, pairing window open");
      NimBLEServer* server = NimBLEDevice::getServer();
      for (uint16_t h : server->getPeerDevices()) server->disconnect(h);
      NimBLEDevice::deleteAllBonds();
      pairingWindowUntil = millis() + kPairingWindowMs;
    }
  } else {
    pressedAt = 0;
    handled = false;
  }
}

}  // namespace

void setup() {
  pinMode(kBootButtonPin, INPUT_PULLUP);

  USB.onEvent(onUsbEvent);
  keyboard.begin();
  USB.begin();
  Serial.begin(115200);

  startBle();
  Serial.printf("BT Macropad ready; %d bond(s), pairing %s\n",
                NimBLEDevice::getNumBonds(),
                pairingWindowOpen() ? "open" : "closed");
}

void loop() {
  pollBootButton();

  if (jobPending) {
    updateLed(/*typing=*/true);
    typeMacro(jobBuf, jobLen);
    notifyStatus("ok:%u", jobId);
    jobPending = false;
  }
  updateLed(/*typing=*/false);

  delay(5);
}
