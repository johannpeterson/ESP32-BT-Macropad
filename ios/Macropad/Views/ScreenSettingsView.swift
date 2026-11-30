import SwiftData
import SwiftUI

/// Creates a screen, or renames / retargets / deletes an existing one.
struct ScreenSettingsView: View {
  let screen: MacroScreen?
  let canDelete: Bool
  /// Called with the screen to show after saving (or nil after deleting).
  let onDone: (UUID?) -> Void

  @Environment(\.modelContext) private var context
  @Environment(\.dismiss) private var dismiss
  @Query(sort: \MacroScreen.order) private var screens: [MacroScreen]

  @State private var name: String
  @State private var platform: Platform
  @State private var confirmDelete = false

  init(screen: MacroScreen?, canDelete: Bool, onDone: @escaping (UUID?) -> Void) {
    self.screen = screen
    self.canDelete = canDelete
    self.onDone = onDone
    _name = State(initialValue: screen?.name ?? "")
    _platform = State(initialValue: screen?.platform ?? .windows)
  }

  var body: some View {
    NavigationStack {
      Form {
        Section("Name") {
          TextField("e.g. Work PC", text: $name)
        }
        Section {
          Picker("Computer", selection: $platform) {
            ForEach(Platform.allCases) { Text($0.displayName).tag($0) }
          }
          .pickerStyle(.segmented)
        } header: {
          Text("Computer")
        } footer: {
          Text("Changes how keys are labelled (Win/Alt vs ⌘/⌥) and which shortcuts are suggested. Existing buttons send the same keys either way.")
        }
        if screen != nil && canDelete {
          Section {
            Button("Delete Screen", role: .destructive) { confirmDelete = true }
          }
        }
      }
      .navigationTitle(screen == nil ? "New Screen" : "Screen Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save") { save() }
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
      }
      .confirmationDialog(
        "Delete “\(screen?.name ?? "")” and its \(screen?.buttons.count ?? 0) buttons?",
        isPresented: $confirmDelete, titleVisibility: .visible
      ) {
        Button("Delete", role: .destructive) {
          if let screen { context.delete(screen) }
          onDone(nil)
          dismiss()
        }
      }
    }
  }

  private func save() {
    let clean = name.trimmingCharacters(in: .whitespaces)
    if let screen {
      screen.name = clean
      screen.platform = platform
      onDone(screen.uuid)
    } else {
      let order = (screens.map(\.order).max() ?? -1) + 1
      let s = MacroScreen(name: clean, platform: platform, order: order)
      context.insert(s)
      onDone(s.uuid)
    }
    dismiss()
  }
}

/// Connection details and the BLE log, for troubleshooting.
struct LogView: View {
  @Environment(MacropadLink.self) private var link
  @Environment(\.dismiss) private var dismiss
  @State private var confirmForget = false

  var body: some View {
    NavigationStack {
      List {
        Section {
          LabeledContent("Status") { ConnectionBadge(state: link.state) }
          if let name = link.deviceName { LabeledContent("Device", value: name) }
          Button("Forget Macropad", role: .destructive) { confirmForget = true }
        }
        Section("Log") {
          ForEach(Array(link.log.enumerated().reversed()), id: \.offset) { _, line in
            Text(line).font(.caption.monospaced())
          }
        }
      }
      .navigationTitle("Connection")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
      }
      .confirmationDialog("Forget this macropad?", isPresented: $confirmForget, titleVisibility: .visible) {
        Button("Forget", role: .destructive) { link.forgetDevice() }
      } message: {
        Text("The app will search for a macropad again. To pair from scratch, also choose Forget This Device in iOS Settings › Bluetooth.")
      }
    }
  }
}
