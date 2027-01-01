import AccessLensUI
import SwiftUI

@main
struct AccessLensApp: App {
  @State private var model = AppModel()

  var body: some Scene {
    Window("Access Lens", id: "main") {
      RootView(model: model)
        .task { await model.start() }
    }
    .defaultSize(width: 1180, height: 780)
    .commands {
      CommandGroup(replacing: .newItem) {}
    }
  }
}
