import AccessLensCore
import SwiftUI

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
