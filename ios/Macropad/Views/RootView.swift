import SwiftData
import SwiftUI

/// Swipeable screens of macro buttons, with edit mode and connection status.
struct RootView: View {
  @Environment(MacropadLink.self) private var link
  @Environment(\.modelContext) private var context
  @Query(sort: \MacroScreen.order) private var screens: [MacroScreen]

  @State private var selection: UUID?
  @State private var isEditing = false
  @State private var buttonEditor: ButtonEditorTarget?
  @State private var screenEditor: ScreenEditorTarget?
  @State private var showLog = false
  @State private var showReorder = false
  @State private var banner: Banner?
  @State private var sendingID: UUID?
  @State private var successCount = 0
  @State private var errorCount = 0
  @State private var showImporter = false
  @State private var pendingImport: Backup?
  @State private var importError: String?

  private var currentScreen: MacroScreen? {
    screens.first { $0.uuid == selection } ?? screens.first
  }

  var body: some View {
    NavigationStack {
      TabView(selection: $selection) {
        ForEach(screens) { screen in
          ScreenPage(
            screen: screen,
            isEditing: isEditing,
            isConnected: link.state == .ready,
            sendingID: sendingID,
            onTap: { button in
              if isEditing {
                buttonEditor = .existing(button)
              } else {
                send(button, platform: screen.platform)
              }
            },
            onAdd: { buttonEditor = .new(screen) }
          )
          .tag(Optional(screen.uuid))
        }
      }
      .tabViewStyle(.page(indexDisplayMode: screens.count > 1 ? .always : .never))
      .indexViewStyle(.page(backgroundDisplayMode: .always))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { toolbar }
      .overlay(alignment: .bottom) { bannerView }
    }
    .task {
      SeedData.insertIfEmpty(context)
    }
    .onChange(of: screens.map(\.uuid), initial: true) { _, ids in
      if selection == nil || !ids.contains(where: { $0 == selection }) {
        selection = ids.first
      }
    }
    .sheet(item: $buttonEditor) { target in
      switch target {
      case .new(let screen): ButtonEditorView(screen: screen, button: nil)
      case .existing(let button):
        if let screen = button.screen { ButtonEditorView(screen: screen, button: button) }
      }
    }
    .sheet(item: $screenEditor) { target in
      switch target {
      case .new: ScreenSettingsView(screen: nil, canDelete: false) { selection = $0 }
      case .existing(let s): ScreenSettingsView(screen: s, canDelete: screens.count > 1) { selection = $0 }
      }
    }
    .sheet(isPresented: $showLog) { LogView() }
    .sheet(isPresented: $showReorder) { ReorderScreensView() }
    .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
      loadBackup(result)
    }
    .confirmationDialog(
      importSummary, isPresented: .init(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }),
      titleVisibility: .visible
    ) {
      Button("Add to My Screens") { restore(replacing: false) }
      Button("Replace All Screens", role: .destructive) { restore(replacing: true) }
    } message: {
      Text("“Replace” deletes your current screens and buttons.")
    }
    .alert("Import Failed", isPresented: .init(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
      Button("OK") {}
    } message: {
      Text(importError ?? "")
    }
    .sensoryFeedback(.success, trigger: successCount)
    .sensoryFeedback(.error, trigger: errorCount)
  }

  @ToolbarContentBuilder
  private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .topBarLeading) {
      Button { showLog = true } label: { ConnectionBadge(state: link.state) }
    }
    ToolbarItem(placement: .principal) {
      if let screen = currentScreen {
        Button { if isEditing { screenEditor = .existing(screen) } } label: {
          VStack(spacing: 0) {
            Text(screen.name).font(.headline)
            if screen.name != screen.platform.displayName {
              Text(screen.platform.displayName).font(.caption2).foregroundStyle(.secondary)
            }
          }
        }
        .buttonStyle(.plain)
      }
    }
    ToolbarItemGroup(placement: .topBarTrailing) {
      Button(isEditing ? "Done" : "Edit") {
        withAnimation { isEditing.toggle() }
      }
      .fontWeight(isEditing ? .semibold : .regular)
      Menu {
        Button("New Screen", systemImage: "plus.rectangle.on.rectangle") {
          screenEditor = .new
        }
        if let screen = currentScreen {
          Button("Screen Settings…", systemImage: "slider.horizontal.3") {
            screenEditor = .existing(screen)
          }
        }
        if screens.count > 1 {
          Button("Reorder Screens…", systemImage: "arrow.up.arrow.down") {
            showReorder = true
          }
        }
        Divider()
        ShareLink(item: Backup(screens: screens),
                  preview: SharePreview("Macropad Backup")) {
          Label("Export Backup…", systemImage: "square.and.arrow.up")
        }
        Button("Import Backup…", systemImage: "square.and.arrow.down") {
          showImporter = true
        }
        Divider()
        Button("Connection Log", systemImage: "antenna.radiowaves.left.and.right") {
          showLog = true
        }
      } label: {
        Image(systemName: "ellipsis.circle")
      }
    }
  }

  @ViewBuilder
  private var bannerView: some View {
    if let banner {
      Label(banner.text, systemImage: banner.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .foregroundStyle(banner.isError ? .red : .primary)
        .padding(.bottom, 48)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .id(banner.id)
    }
  }

  private func send(_ button: MacroButton, platform: Platform) {
    guard sendingID == nil else { return }
    guard link.state == .ready else {
      show(Banner(text: "Macropad not connected", isError: true))
      errorCount += 1
      return
    }
    sendingID = button.uuid
    Task {
      let result = await link.send(button.steps)
      sendingID = nil
      switch result {
      case .ok:
        successCount += 1
      case .busy:
        errorCount += 1
        show(Banner(text: "Macropad busy, try again", isError: true))
      case .failed(let reason):
        errorCount += 1
        show(Banner(text: "Failed: \(reason)", isError: true))
      }
    }
  }

  private var importSummary: String {
    guard let b = pendingImport else { return "" }
    let s = b.screens.count == 1 ? "screen" : "screens"
    let n = b.buttonCount == 1 ? "button" : "buttons"
    return "Import \(b.screens.count) \(s) with \(b.buttonCount) \(n)?"
  }

  private func loadBackup(_ result: Result<URL, Error>) {
    do {
      let url = try result.get()
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      pendingImport = try Backup.decode(Data(contentsOf: url))
    } catch {
      importError = error.localizedDescription
    }
  }

  private func restore(replacing: Bool) {
    guard let backup = pendingImport else { return }
    pendingImport = nil
    do {
      let first = try backup.restore(into: context, replacingExisting: replacing)
      selection = first?.uuid ?? selection
      show(Banner(text: "Imported \(backup.screens.count) screen(s)", isError: false))
    } catch {
      importError = error.localizedDescription
    }
  }

  private func show(_ b: Banner) {
    withAnimation { banner = b }
    Task {
      try? await Task.sleep(for: .seconds(3))
      if banner?.id == b.id { withAnimation { banner = nil } }
    }
  }
}

private struct Banner: Equatable {
  let id = UUID()
  let text: String
  let isError: Bool
}

enum ButtonEditorTarget: Identifiable {
  case new(MacroScreen)
  case existing(MacroButton)

  var id: String {
    switch self {
    case .new(let s): "new-\(s.uuid)"
    case .existing(let b): b.uuid.uuidString
    }
  }
}

enum ScreenEditorTarget: Identifiable {
  case new
  case existing(MacroScreen)

  var id: String {
    switch self {
    case .new: "new"
    case .existing(let s): s.uuid.uuidString
    }
  }
}

struct ConnectionBadge: View {
  let state: MacropadLink.State

  var body: some View {
    HStack(spacing: 6) {
      Circle().fill(color).frame(width: 9, height: 9)
      Text(text).font(.footnote).foregroundStyle(.secondary)
    }
  }

  private var text: String {
    switch state {
    case .ready: "Connected"
    case .securing: "Pairing…"
    case .connecting, .searching, .starting: "Searching…"
    case .bluetoothOff: "Bluetooth off"
    case .unauthorized: "No permission"
    case .unsupported: "Unsupported"
    }
  }

  private var color: Color {
    switch state {
    case .ready: .green
    case .connecting, .searching, .securing, .starting: .orange
    default: .red
    }
  }
}
