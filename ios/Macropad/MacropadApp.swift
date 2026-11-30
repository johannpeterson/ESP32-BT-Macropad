import SwiftData
import SwiftUI

@main
struct MacropadApp: App {
  @State private var link = MacropadLink()

  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(link)
    }
    .modelContainer(for: [MacroScreen.self, MacroButton.self])
  }
}
