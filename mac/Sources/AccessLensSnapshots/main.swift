import AccessLensCore
import AccessLensUI
import AppKit
import SwiftUI

final class OffscreenWindow: NSWindow {
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
  override var isKeyWindow: Bool { true }
  override var isMainWindow: Bool { true }
  override var canBecomeKey: Bool { true }
}

func option(_ name: String) -> String? {
  let arguments = CommandLine.arguments
  guard let index = arguments.firstIndex(of: name), arguments.count > index + 1 else { return nil }
  return arguments[index + 1]
}

/// The window server draws a window into an image. The symbol is looked up by name because newer SDKs hide it.
func capture(_ window: NSWindow) -> CGImage? {
  typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
  guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
  let function = unsafeBitCast(symbol, to: Capture.self)
  let includingWindow: UInt32 = 1 << 3, boundsIgnoreFraming: UInt32 = 1 << 0, bestResolution: UInt32 = 1 << 3
  return function(.null, includingWindow, UInt32(window.windowNumber), boundsIgnoreFraming | bestResolution)?.takeRetainedValue()
}

@MainActor
func launched(lang: Lang) async -> AppModel? {
  let environment = AppEnvironment.live()
  guard environment.isTestHome else { return nil }
  let model = AppModel(environment: environment, defaults: nil)
  model.actsOutside = false
  model.lang = lang
  await model.start()
  return model
}

@MainActor
func run() async {
  let arguments = CommandLine.arguments
  guard arguments.count > 1, !arguments[1].hasPrefix("--") else {
    print("usage: AccessLensSnapshots <screen> --out FILE [--lang en|ja] [--dark] [--size WxH]\nscreens: \(Preview.allCases.map(\.rawValue).joined(separator: ", "))")
    exit(2)
  }
  if arguments[1] == "list" {
    Preview.allCases.forEach { print($0.rawValue) }
    exit(0)
  }
  let preview = Preview(rawValue: arguments[1])
  guard preview != nil || arguments[1] == "launch", let out = option("--out") else {
    print("Unknown screen or no --out. Screens: \(Preview.allCases.map(\.rawValue).joined(separator: ", "))")
    exit(2)
  }
  let lang = option("--lang").flatMap(Lang.init(rawValue:)) ?? .en
  let dark = arguments.contains("--dark")
  let asked = (option("--size") ?? preview.flatMap(\.defaultSize) ?? (preview == nil ? "1180x780" : "")).split(separator: "x").compactMap { Double($0) }
  guard asked.count == 2 || (asked.isEmpty && option("--size") == nil) else {
    print("--size is not WxH.")
    exit(2)
  }
  let screen: AnyView
  if let preview {
    guard let model = preview.model(lang: lang) else {
      print("The sample map was not found.")
      exit(2)
    }
    screen = AnyView(preview.view(model))
  } else {
    guard let model = await launched(lang: lang) else {
      print("launch draws what is on disk, so it only runs on a fake home. Set ACCESS_LENS_HOME.")
      exit(2)
    }
    screen = AnyView(RootView(model: model))
  }

  let app = NSApplication.shared
  app.setActivationPolicy(.accessory)
  let host = asked.isEmpty ? NSHostingView(rootView: screen) : NSHostingView(rootView: AnyView(screen.frame(width: asked[0], height: asked[1])))
  let size = asked.isEmpty ? [host.fittingSize.width, host.fittingSize.height] : asked
  let frame = NSRect(x: -30_000, y: -30_000, width: size[0], height: size[1])
  let style: NSWindow.StyleMask = preview?.isSheet == true ? [.borderless] : [.titled, .fullSizeContentView]
  let window = OffscreenWindow(contentRect: frame, styleMask: style, backing: .buffered, defer: false)
  window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
  window.contentView = host
  window.setFrame(frame, display: true)
  window.orderFrontRegardless()

  try? await Task.sleep(for: .milliseconds(Int(option("--wait") ?? "") ?? 900))
  guard let image = capture(window) else {
    print("The window could not be captured.")
    exit(1)
  }
  let url = URL(fileURLWithPath: out)
  try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
  guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]), (try? data.write(to: url)) != nil else {
    print("The image could not be written to \(out).")
    exit(1)
  }
  print("\(out)  \(image.width)x\(image.height)")
  exit(0)
}

Task { @MainActor in await run() }
NSApplication.shared.run()
