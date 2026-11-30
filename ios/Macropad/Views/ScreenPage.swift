import SwiftData
import SwiftUI

/// A grid of one screen's buttons. In edit mode, tiles open the editor and
/// can be dragged to reorder, and an "add" tile appears at the end.
struct ScreenPage: View {
  let screen: MacroScreen
  let isEditing: Bool
  let isConnected: Bool
  let sendingID: UUID?
  let onTap: (MacroButton) -> Void
  let onAdd: () -> Void

  @Environment(\.modelContext) private var context

  private let columns = [GridItem(.adaptive(minimum: 104, maximum: 200), spacing: 12)]

  var body: some View {
    ScrollView {
      LazyVGrid(columns: columns, spacing: 12) {
        ForEach(screen.sortedButtons) { button in
          let tile = MacroTile(
            button: button,
            platform: screen.platform,
            isEditing: isEditing,
            isSending: sendingID == button.uuid,
            isDimmed: !isConnected && !isEditing
          )
          .onTapGesture { onTap(button) }

          if isEditing {
            // Drag a tile onto another to move it there.
            tile
              .draggable(button.uuid.uuidString) {
                MacroTile(button: button, platform: screen.platform, isEditing: false,
                          isSending: false, isDimmed: false)
                  .frame(width: 104)
              }
              .dropDestination(for: String.self) { items, _ in
                guard let id = items.first.flatMap(UUID.init) else { return false }
                move(id, onto: button)
                return true
              }
          } else {
            tile
          }
        }
        if isEditing {
          Button(action: onAdd) {
            Image(systemName: "plus")
              .font(.title2)
              .frame(maxWidth: .infinity, minHeight: 88)
              .background(RoundedRectangle(cornerRadius: 16).strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6])))
              .foregroundStyle(.secondary)
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Add button")
        }
      }
      .padding()
      .padding(.bottom, 40)  // room for page dots
      if screen.buttons.isEmpty && !isEditing {
        ContentUnavailableView("No buttons yet", systemImage: "square.grid.2x2",
                               description: Text("Tap Edit to add one."))
      }
    }
  }

  /// Moves the dragged button into the target's slot: dragging forward lands
  /// after the target, dragging backward lands before it.
  private func move(_ id: UUID, onto target: MacroButton) {
    var ordered = screen.sortedButtons
    guard let from = ordered.firstIndex(where: { $0.uuid == id }),
          let targetIndex = ordered.firstIndex(where: { $0.uuid == target.uuid }),
          from != targetIndex else { return }
    let moving = ordered.remove(at: from)
    ordered.insert(moving, at: targetIndex)
    withAnimation {
      for (i, b) in ordered.enumerated() { b.order = i }
    }
  }
}

struct MacroTile: View {
  let button: MacroButton
  let platform: Platform
  let isEditing: Bool
  let isSending: Bool
  let isDimmed: Bool

  var body: some View {
    VStack(spacing: 4) {
      Text(button.label)
        .font(.headline)
        .lineLimit(2)
        .minimumScaleFactor(0.7)
        .multilineTextAlignment(.center)
      Text(platform.summarize(button.steps))
        .font(.caption2)
        .lineLimit(1)
        .opacity(0.8)
    }
    .padding(10)
    .frame(maxWidth: .infinity, minHeight: 88)
    .foregroundStyle(button.color.foreground)
    .background(button.color.color.gradient, in: RoundedRectangle(cornerRadius: 16))
    .overlay {
      if isSending {
        RoundedRectangle(cornerRadius: 16).fill(.black.opacity(0.25))
        ProgressView().tint(.white)
      }
    }
    .overlay(alignment: .topTrailing) {
      if isEditing {
        Image(systemName: "pencil.circle.fill")
          .symbolRenderingMode(.palette)
          .foregroundStyle(.white, .black.opacity(0.5))
          .font(.title3)
          .padding(4)
      }
    }
    .saturation(isDimmed ? 0.15 : 1)  // greyed out but still readable
    .scaleEffect(isSending ? 0.95 : 1)
    .animation(.spring(duration: 0.2), value: isSending)
    .contentShape(RoundedRectangle(cornerRadius: 16))
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isButton)
  }
}
