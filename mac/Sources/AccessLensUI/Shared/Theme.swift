import AccessLensCore
import AppKit
import SwiftUI

public enum Theme {
  private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        return NSColor(
          srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
      })
  }

  public static let background = dynamic(0xF1F3F3, 0x111517)
  public static let card = dynamic(0xFFFFFF, 0x1A2023)
  public static let ink = dynamic(0x14191C, 0xEDF1F2)
  public static let soft = dynamic(0x59656B, 0x9DABB1)
  public static let line = dynamic(0xCCD4D6, 0x364147)
  public static let faint = dynamic(0xE4E9EA, 0x262E32)
  public static let accent = dynamic(0x0F766E, 0x2DD4BF)
  public static let onAccent = dynamic(0xFFFFFF, 0x06201D)
  public static let getsIn = dynamic(0xC8281A, 0xE5513F)
  public static let risk = dynamic(0xFFD9A0, 0x5A3B0C)
  public static let riskInk = dynamic(0x4A2C00, 0xFFE2B3)
  public static let riskLine = dynamic(0xE0982F, 0xC98A2B)
  public static let riskText = dynamic(0x9A5500, 0xFFB84D)
  public static let read = dynamic(0x1F6A8C, 0x74BCDC)
  public static let good = dynamic(0x1F7A4D, 0x5CCB95)
  public static let keep = dynamic(0x9AA6AB, 0x5D6A70)
  public static let none = dynamic(0xD3DADC, 0x3A454B)

  public static let corner: CGFloat = 12
  public static let smallCorner: CGFloat = 8
  public static let pageWidth: CGFloat = 960

  public static func tone(_ tone: AccessTone?) -> Color {
    switch tone {
    case .full: getsIn
    case .write: riskLine
    case .read: read
    case nil: keep
    }
  }

  public static func severity(_ severity: Severity) -> Color {
    switch severity {
    case .high: getsIn
    case .medium: riskText
    case .low: soft
    }
  }

  public static func verdict(_ verdict: Verdict) -> Color {
    switch verdict {
    case .stop: getsIn
    case .check: riskLine
    case .keep: good
    case .unknown: keep
    }
  }

  public static func verdictSymbol(_ verdict: Verdict) -> String {
    switch verdict {
    case .stop: "nosign"
    case .check: "exclamationmark.triangle"
    case .keep: "checkmark"
    case .unknown: "questionmark.circle"
    }
  }

  public static func findingSymbol(_ icon: String) -> String {
    switch icon {
    case "key": "key"
    case "link": "link"
    case "lock": "lock"
    case "box": "shippingbox"
    case "file": "doc"
    case "door": "rectangle.portrait.and.arrow.right"
    default: "shield"
    }
  }
}

public enum Space {
  public static let xs: CGFloat = 4
  public static let s: CGFloat = 8
  public static let m: CGFloat = 12
  public static let l: CGFloat = 16
  public static let xl: CGFloat = 24
  public static let xxl: CGFloat = 36
}
