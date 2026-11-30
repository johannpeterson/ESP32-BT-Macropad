import SwiftData
import SwiftUI

/// A list of all screens that can be sorted by dragging. The swipe order on
/// the main view follows it.
struct ReorderScreensView: View {
  @Environment(\.dismiss) private var dismiss
  @Query(sort: \MacroScreen.order) private var screens: [MacroScreen]

  var body: some View {
    NavigationStack {
      List {
        Section {
          ForEach(screens) { screen in
            HStack {
              VStack(alignment: .leading, spacing: 2) {
                Text(screen.name)
                Text(subtitle(screen)).font(.caption).foregroundStyle(.secondary)
              }
              Spacer()
            }
          }
          .onMove { source, destination in
            MacroScreen.move(screens, fromOffsets: source, toOffset: destination)
          }
        } footer: {
          Text("Drag to change the order you swipe through screens.")
        }
      }
      .environment(\.editMode, .constant(.active))
      .navigationTitle("Reorder Screens")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
  }

  private func subtitle(_ screen: MacroScreen) -> String {
    let n = screen.buttons.count
    return "\(screen.platform.displayName) · \(n) button\(n == 1 ? "" : "s")"
  }
}
