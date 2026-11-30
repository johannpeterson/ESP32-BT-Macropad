import CoreBluetooth
import Foundation
import Observation

/// Finds, connects to, and sends macros to the macropad over BLE.
///
/// Flow: power on → reconnect to the remembered peripheral (or scan for the
/// service) → discover characteristics → subscribe to status. Subscribing to
/// the encrypted status characteristic is what makes iOS pair (passkey prompt).
/// After a disconnect it reconnects automatically.
@MainActor
@Observable
final class MacropadLink: NSObject {
  enum State: Equatable {
    case starting
    case bluetoothOff
    case unauthorized
    case unsupported
    case searching        // scanning for a macropad we haven't paired with
    case connecting       // waiting for the remembered macropad to show up
    case securing         // connected; discovering / pairing
    case ready
  }

  enum SendResult: Equatable {
    case ok
    case busy
    case failed(String)
  }

  static let serviceUUID = CBUUID(string: "6f9a0001-2c4b-4f43-9a3e-6d1c7b5e8a10")
  static let macroCharUUID = CBUUID(string: "6f9a0002-2c4b-4f43-9a3e-6d1c7b5e8a10")
  static let statusCharUUID = CBUUID(string: "6f9a0003-2c4b-4f43-9a3e-6d1c7b5e8a10")
  private static let savedPeripheralKey = "macropadPeripheralID"

  private(set) var state: State = .starting
  private(set) var deviceName: String?
  private(set) var log: [String] = []

  @ObservationIgnored private var central: CBCentralManager!
  @ObservationIgnored private var peripheral: CBPeripheral?
  @ObservationIgnored private var macroChar: CBCharacteristic?
  @ObservationIgnored private var statusChar: CBCharacteristic?
  @ObservationIgnored private var nextMessageId: UInt8 = 1
  @ObservationIgnored private var pending: [UInt8: CheckedContinuation<SendResult, Never>] = [:]

  override init() {
    super.init()
    central = CBCentralManager(delegate: self, queue: .main)
  }

  // MARK: - Public API

  /// Encodes and sends a macro, then waits for the firmware's status reply.
  func send(_ steps: [MacroStep]) async -> SendResult {
    guard state == .ready, let peripheral, let macroChar else {
      return .failed("Not connected")
    }
    let payload: Data
    do {
      payload = try MacroEncoder.payload(for: steps)
    } catch {
      return .failed(error.description)
    }

    let id = nextMessageId
    nextMessageId = nextMessageId == 255 ? 1 : nextMessageId + 1
    let maxLen = peripheral.maximumWriteValueLength(for: .withResponse)
    let frames = MacroEncoder.frames(for: payload, messageId: id, maxFrameLength: maxLen)

    // Typing takes ~10 ms per keystroke on the device; allow generous slack.
    let timeout = 5.0 + Double(MacroEncoder.keystrokeCount(steps)) * 0.03
    Task { [weak self] in
      try? await Task.sleep(for: .seconds(timeout))
      self?.resolve(id, .failed("No response from macropad"))
    }

    log("→ #\(id): \(payload.count) bytes in \(frames.count) frame(s)")
    return await withCheckedContinuation { continuation in
      pending[id] = continuation
      for frame in frames {
        peripheral.writeValue(frame, for: macroChar, type: .withResponse)
      }
    }
  }

  /// Forgets the remembered macropad and scans for a new one.
  func forgetDevice() {
    UserDefaults.standard.removeObject(forKey: Self.savedPeripheralKey)
    if let peripheral { central.cancelPeripheralConnection(peripheral) }
    reset()
    peripheral = nil
    deviceName = nil
    log("Forgot macropad. To pair again, also use Forget This Device in iOS Settings > Bluetooth.")
    findPeripheral()
  }

  // MARK: - Connection management

  private func findPeripheral() {
    guard central.state == .poweredOn else { return }

    if let saved = UserDefaults.standard.string(forKey: Self.savedPeripheralKey),
       let uuid = UUID(uuidString: saved),
       let known = central.retrievePeripherals(withIdentifiers: [uuid]).first {
      connect(known)
      return
    }
    // Already connected by iOS or another app (e.g. nRF Connect)?
    if let connected = central.retrieveConnectedPeripherals(withServices: [Self.serviceUUID]).first {
      connect(connected)
      return
    }
    state = .searching
    log("Scanning for macropad…")
    central.scanForPeripherals(withServices: [Self.serviceUUID])
  }

  private func connect(_ p: CBPeripheral) {
    peripheral = p
    p.delegate = self
    deviceName = p.name
    state = .connecting
    // A pending connect never times out, so this also covers "device is off
    // right now": iOS connects as soon as it starts advertising.
    central.connect(p)
  }

  private func reset() {
    macroChar = nil
    statusChar = nil
    for id in Array(pending.keys) { resolve(id, .failed("Disconnected")) }
  }

  private func resolve(_ id: UInt8, _ result: SendResult) {
    guard let continuation = pending.removeValue(forKey: id) else { return }
    continuation.resume(returning: result)
  }

  private func handleStatus(_ text: String) {
    log("← \(text)")
    // "ok:<id>", "busy:<id>", "err:<id>:<reason>"
    let parts = text.split(separator: ":", maxSplits: 2).map(String.init)
    guard parts.count >= 2, let id = UInt8(parts[1]) else { return }
    switch parts[0] {
    case "ok": resolve(id, .ok)
    case "busy": resolve(id, .busy)
    case "err": resolve(id, .failed(parts.count > 2 ? parts[2] : "unknown error"))
    default: break
    }
  }

  private func log(_ message: String) {
    let time = Date.now.formatted(date: .omitted, time: .standard)
    log.append("\(time)  \(message)")
    if log.count > 200 { log.removeFirst(log.count - 200) }
  }
}

// MARK: - CBCentralManagerDelegate

// The manager runs on the main queue, so callbacks arrive on the main actor.
extension MacropadLink: @preconcurrency CBCentralManagerDelegate {
  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    switch central.state {
    case .poweredOn:
      findPeripheral()
    case .poweredOff:
      reset()
      state = .bluetoothOff
    case .unauthorized:
      state = .unauthorized
    case .unsupported:
      state = .unsupported
    default:
      state = .starting
    }
  }

  func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral,
                      advertisementData: [String: Any], rssi RSSI: NSNumber) {
    let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? p.name
    log("Found \(name ?? "macropad") (RSSI \(RSSI))")
    central.stopScan()
    connect(p)
    deviceName = name
  }

  func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
    log("Connected")
    state = .securing
    p.discoverServices([Self.serviceUUID])
  }

  func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
    log("Connect failed: \(error?.localizedDescription ?? "unknown")")
    connect(p)
  }

  func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral,
                      error: Error?) {
    log("Disconnected\(error.map { ": \($0.localizedDescription)" } ?? "")")
    reset()
    // Reconnect unless forgetDevice() just dropped this peripheral.
    if p == peripheral { connect(p) }
  }
}

// MARK: - CBPeripheralDelegate

extension MacropadLink: @preconcurrency CBPeripheralDelegate {
  func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
    guard let service = p.services?.first(where: { $0.uuid == Self.serviceUUID }) else {
      log("Macropad service not found")
      return
    }
    p.discoverCharacteristics([Self.macroCharUUID, Self.statusCharUUID], for: service)
  }

  func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                  error: Error?) {
    for c in service.characteristics ?? [] {
      if c.uuid == Self.macroCharUUID { macroChar = c }
      if c.uuid == Self.statusCharUUID { statusChar = c }
    }
    guard let statusChar, macroChar != nil else {
      log("Macropad characteristics missing")
      return
    }
    // Encrypted characteristic: triggers pairing on first connect.
    p.setNotifyValue(true, for: statusChar)
  }

  func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic,
                  error: Error?) {
    if let error {
      // Typically: pairing cancelled, wrong passkey, or device rejected us.
      log("Couldn't secure connection: \(error.localizedDescription)")
      central.cancelPeripheralConnection(p)
      return
    }
    UserDefaults.standard.set(p.identifier.uuidString, forKey: Self.savedPeripheralKey)
    deviceName = p.name ?? deviceName
    state = .ready
    log("Ready")
  }

  func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
    guard c.uuid == Self.statusCharUUID, let data = c.value,
          let text = String(data: data, encoding: .utf8) else { return }
    handleStatus(text)
  }

  func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
    guard let error else { return }
    log("Write failed: \(error.localizedDescription)")
    for id in Array(pending.keys) { resolve(id, .failed(error.localizedDescription)) }
  }
}
