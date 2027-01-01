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

/// Lays words and labels out like text: left to right, then on to the next line.
struct FlowLayout: Layout {
  var spacing: CGFloat = Space.s
  var lineSpacing: CGFloat = Space.s

  private struct Line {
    var items: [(index: Int, size: CGSize)] = []
    var width: CGFloat = 0
    var height: CGFloat = 0
  }

  private func lines(_ subviews: Subviews, width: CGFloat) -> [Line] {
    var lines = [Line()]
    for index in subviews.indices {
      let size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
      if !lines[lines.count - 1].items.isEmpty && lines[lines.count - 1].width + spacing + size.width > width { lines.append(Line()) }
      let gap = lines[lines.count - 1].items.isEmpty ? 0 : spacing
      lines[lines.count - 1].items.append((index, size))
      lines[lines.count - 1].width += gap + size.width
      lines[lines.count - 1].height = max(lines[lines.count - 1].height, size.height)
    }
    return lines
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let lines = lines(subviews, width: proposal.width ?? .infinity)
    let height = lines.map(\.height).reduce(0, +) + lineSpacing * CGFloat(lines.count - 1)
    return CGSize(width: lines.map(\.width).max() ?? 0, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var y = bounds.minY
    for line in lines(subviews, width: bounds.width) {
      var x = bounds.minX
      for (index, size) in line.items {
        subviews[index].place(at: CGPoint(x: x, y: y + line.height / 2), anchor: .leading, proposal: ProposedViewSize(size))
        x += size.width + spacing
      }
      y += line.height + lineSpacing
    }
  }
}
