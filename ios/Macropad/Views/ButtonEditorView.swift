import SwiftData
import SwiftUI

/// Creates or edits one button: label, color, and its list of steps.
/// Works on a draft; nothing is saved until the user taps Save.
struct ButtonEditorView: View {
  let screen: MacroScreen
  let button: MacroButton?

  @Environment(MacropadLink.self) private var link
  @Environment(\.modelContext) private var context
  @Environment(\.dismiss) private var dismiss

  @State private var label: String
  @State private var color: ButtonColor
  @State private var steps: [DraftStep]
  @State private var testResult: String?
  @State private var confirmDelete = false

  static let maxLabelLength = 20

  init(screen: MacroScreen, button: MacroButton?) {
    self.screen = screen
    self.button = button
    _label = State(initialValue: button?.label ?? "")
    _color = State(initialValue: button?.color ?? .blue)
    _steps = State(initialValue: (button?.steps ?? []).map(DraftStep.init))
  }

  private var platform: Platform { screen.platform }
  private var macro: [MacroStep] { steps.map(\.step) }

  private var encodeError: String? {
    do {
      _ = try MacroEncoder.payload(for: macro)
      return nil
    } catch {
      return error.description
    }
  }

  private var canSave: Bool {
    !label.trimmingCharacters(in: .whitespaces).isEmpty && !steps.isEmpty && encodeError == nil
  }

  var body: some View {
    NavigationStack {
      Form {
        Section("Label") {
          TextField("e.g. Copy", text: $label)
            .onChange(of: label) { _, new in
              if new.count > Self.maxLabelLength { label = String(new.prefix(Self.maxLabelLength)) }
            }
          colorPicker
        }

        Section {
          ForEach($steps) { $draft in
            StepRow(step: $draft.step, platform: platform)
          }
          .onDelete { steps.remove(atOffsets: $0) }
          .onMove { steps.move(fromOffsets: $0, toOffset: $1) }

          addStepMenu
        } header: {
          Text("Steps")
        } footer: {
          if let encodeError {
            Text(encodeError).foregroundStyle(.red)
          } else if steps.count > 1 {
            Text("Steps run top to bottom. Swipe to delete; touch and hold to reorder.")
          }
        }

        Section {
          Button("Try It on the Computer", systemImage: "keyboard") {
            Task {
              testResult = "Sending…"
              switch await link.send(macro) {
              case .ok: testResult = "Sent"
              case .busy: testResult = "Macropad busy"
              case .failed(let reason): testResult = "Failed: \(reason)"
              }
            }
          }
          .disabled(link.state != .ready || steps.isEmpty || encodeError != nil)
        } footer: {
          if let testResult { Text(testResult) }
        }

        if button != nil {
          Section {
            Button("Delete Button", role: .destructive) { confirmDelete = true }
          }
        }
      }
      .navigationTitle(button == nil ? "New Button" : "Edit Button")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save") { save() }.disabled(!canSave)
        }
      }
      .confirmationDialog("Delete “\(label)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
        Button("Delete", role: .destructive) {
          if let button { context.delete(button) }
          dismiss()
        }
      }
    }
  }

  private var colorPicker: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 12) {
        ForEach(ButtonColor.allCases) { c in
          Circle()
            .fill(c.color.gradient)
            .frame(width: 30, height: 30)
            .overlay {
              if c == color {
                Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(c.foreground)
              }
            }
            .onTapGesture { color = c }
            .accessibilityLabel(c.rawValue)
            .accessibilityAddTraits(c == color ? [.isButton, .isSelected] : .isButton)
        }
      }
      .padding(.vertical, 4)
    }
  }

  private var addStepMenu: some View {
    Menu {
      Button("Text", systemImage: "textformat") {
        steps.append(DraftStep(.text("")))
      }
      Button("Key or Combination", systemImage: "command") {
        steps.append(DraftStep(.chord([], .enter)))
      }
      Menu("Common Shortcuts") {
        ForEach(platform.presets, id: \.name) { preset in
          Button("\(preset.name)  \(platform.summarize(preset.steps))") {
            steps.append(contentsOf: preset.steps.map(DraftStep.init))
            if label.isEmpty { label = preset.name }
          }
        }
      }
    } label: {
      Label("Add Step", systemImage: "plus.circle.fill")
    }
  }

  private func save() {
    let cleanLabel = label.trimmingCharacters(in: .whitespaces)
    if let button {
      button.label = cleanLabel
      button.color = color
      button.steps = macro
    } else {
      let nextOrder = (screen.buttons.map(\.order).max() ?? -1) + 1
      let b = MacroButton(label: cleanLabel, color: color, steps: macro, order: nextOrder)
      context.insert(b)
      b.screen = screen
    }
    dismiss()
  }
}

struct DraftStep: Identifiable {
  let id = UUID()
  var step: MacroStep
  init(_ step: MacroStep) { self.step = step }
}

/// One step in the editor: an inline text field, or a link to the chord editor.
private struct StepRow: View {
  @Binding var step: MacroStep
  let platform: Platform

  var body: some View {
    switch step {
    case .text:
      HStack {
        Image(systemName: "textformat").foregroundStyle(.secondary)
        TextField("Text to type", text: textBinding)
          .autocorrectionDisabled()
          .textInputAutocapitalization(.never)
          .keyboardType(.asciiCapable)
      }
    case .chord(let mods, let key):
      NavigationLink {
        ChordEditorView(step: $step, platform: platform)
      } label: {
        HStack {
          Image(systemName: "command").foregroundStyle(.secondary)
          Text(platform.describeChord(mods, key)).font(.body.monospaced())
        }
      }
    }
  }

  private var textBinding: Binding<String> {
    Binding(
      get: { if case .text(let s) = step { s } else { "" } },
      set: { step = .text(TextSanitizer.clean($0)) }
    )
  }
}

/// Picks the modifiers and key for a chord step.
struct ChordEditorView: View {
  @Binding var step: MacroStep
  let platform: Platform

  private var mods: Modifiers {
    if case .chord(let m, _) = step { m } else { [] }
  }
  private var key: HIDKey {
    if case .chord(_, let k) = step { k } else { .enter }
  }

  var body: some View {
    Form {
      Section {
        Text(platform.describeChord(mods, key))
          .font(.largeTitle.monospaced())
          .frame(maxWidth: .infinity)
          .padding(.vertical, 8)
      }

      Section("Hold") {
        ForEach(platform.modifierOrder, id: \.rawValue) { m in
          Toggle(isOn: modifierBinding(m)) {
            Text("\(platform.modifierName(m))  \(platform == .mac ? platform.modifierSymbol(m) : "")")
          }
        }
      }

      Section("Press") {
        Picker("Key", selection: keyBinding) {
          Text(KeyCatalog.modifiersOnly.name).tag(KeyCatalog.modifiersOnly.key)
          ForEach(KeyCatalog.sections, id: \.title) { section in
            Section(section.title) {
              ForEach(section.keys) { option in
                Text(option.name(on: platform)).tag(option.key)
              }
            }
          }
        }
        .pickerStyle(.navigationLink)
      }
    }
    .navigationTitle("Key Combination")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func modifierBinding(_ m: Modifiers) -> Binding<Bool> {
    Binding(
      get: { mods.contains(m) },
      set: { on in
        var newMods = mods
        if on { newMods.insert(m) } else { newMods.remove(m) }
        step = .chord(newMods, key)
      }
    )
  }

  private var keyBinding: Binding<HIDKey> {
    Binding(get: { key }, set: { step = .chord(mods, $0) })
  }
}
