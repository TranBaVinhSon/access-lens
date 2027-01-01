import AccessLensUI
import AppKit
import SwiftUI

@main
struct AccessLensApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
  @State private var model = AppModel()

  var body: some Scene {
    Window("Access Lens", id: "main") {
      RootView(model: model)
        .task {
          delegate.model = model
          await model.start()
        }
    }
    .defaultSize(width: 1180, height: 780)
    .commands {
      CommandGroup(replacing: .newItem) {}
    }
  }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  var model: AppModel?

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard let model, model.isScanning else { return .terminateNow }
    let l = model.l
    let alert = NSAlert()
    alert.messageText = l.quitWhileScanningTitle
    alert.informativeText = l.quitWhileScanningText
    alert.addButton(withTitle: l.stopAndQuit)
    alert.addButton(withTitle: l.keepScanning)
    guard alert.runModal() == .alertFirstButtonReturn else { return .terminateCancel }
    Task {
      await model.stopScan()
      sender.reply(toApplicationShouldTerminate: true)
    }
    return .terminateLater
  }
}
