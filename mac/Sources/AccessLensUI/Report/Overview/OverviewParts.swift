import AccessLensCore
import SwiftUI

/// Lays items out in lines, like words in a paragraph.
struct OverviewFlow: Layout {
  var spacing: CGFloat = Space.s
  var lineSpacing: CGFloat = Space.s

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    place(subviews, width: proposal.width ?? .infinity).size
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for (subview, frame) in zip(subviews, place(subviews, width: bounds.width).frames) {
      subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
    }
  }

  private func place(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, frames: [CGRect]) {
    var frames: [CGRect] = []
    var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, widest: CGFloat = 0
    for subview in subviews {
      let natural = subview.sizeThatFits(.unspecified)
      let size = natural.width > width ? subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) : natural
      if x > 0 && x + size.width > width {
        x = 0
        y += lineHeight + lineSpacing
        lineHeight = 0
      }
      frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
      x += size.width + spacing
      lineHeight = max(lineHeight, size.height)
      widest = max(widest, x - spacing)
    }
    return (CGSize(width: widest, height: y + lineHeight), frames)
  }
}

struct OverviewCardButtonStyle: ButtonStyle {
  var selected = false
  var corner: CGFloat = Theme.corner

  func makeBody(configuration: Configuration) -> some View {
    OverviewCardButton(configuration: configuration, selected: selected, corner: corner)
  }
}

private struct OverviewCardButton: View {
  @State private var hovering = false
  let configuration: ButtonStyleConfiguration
  let selected: Bool
  let corner: CGFloat

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
    configuration.label
      .background(Theme.card, in: shape)
      .overlay(shape.strokeBorder(selected ? Theme.ink : hovering ? Theme.soft : Theme.line.opacity(0.7), lineWidth: selected ? 2 : 1))
      .opacity(configuration.isPressed ? 0.75 : 1)
      .contentShape(shape)
      .onHover { hovering = $0 }
  }
}
