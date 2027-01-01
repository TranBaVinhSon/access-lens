import AccessLensCore
import AppKit
import SwiftUI

extension ReachState {
  private static let red = Color(
    nsColor: NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        ? NSColor(srgbRed: 0xC5 / 255, green: 0x30 / 255, blue: 0x1F / 255, alpha: 1)
        : NSColor(srgbRed: 0xC8 / 255, green: 0x28 / 255, blue: 0x1A / 255, alpha: 1)
    })

  var fill: Color { self == .getsIn ? ReachState.red : Theme.risk }
  var ink: Color { self == .getsIn ? .white : Theme.riskInk }
  var border: Color { self == .getsIn ? ReachState.red : Theme.riskLine }
  var textColor: Color { self == .getsIn ? Theme.getsIn : Theme.riskText }
  var symbol: String { self == .getsIn ? "lock.open.fill" : "exclamationmark.triangle.fill" }
}

