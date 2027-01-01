import AccessLensCore
import SwiftUI

struct WhatIfWayIn: View {
  @Environment(AppModel.self) private var model
  let report: Report
  let answer: WhatIf
  let reach: Reach

  var body: some View {
    let l = model.l
    let name = report.name(reach.id, l)
    let steps = report.whatIfChain(reach, l)
    Card {
      VStack(alignment: .leading, spacing: Space.m) {
        Text(reach.state == .getsIn ? l.whatIf.howIn(name) : l.whatIf.howRisk(name)).font(.headline).foregroundStyle(Theme.ink)
        FlowLayout(spacing: Space.s, lineSpacing: 6, alignment: .center) {
          ChainLabel(text: report.name(answer.node, l), fill: Theme.ink, ink: Theme.background, border: Theme.ink)
          ForEach(steps) { step in
            HStack(spacing: Space.s) {
              HStack(spacing: Space.xs) {
                Text(step.how)
                Image(systemName: "arrow.right").imageScale(.small).accessibilityHidden(true)
              }
              .font(.callout)
              .foregroundStyle(Theme.soft)
              if step.id == steps.last?.id {
                ChainLabel(text: step.name, fill: reach.state.fill, ink: reach.state.ink, border: reach.state.border)
              } else {
                ChainLabel(text: step.name, fill: Theme.card, ink: Theme.ink, border: Theme.line).help(step.file ?? step.name)
              }
            }
          }
        }
        .accessibilityElement(children: .combine)
      }
    }
    .compositingGroup()
    .shadow(color: .black.opacity(0.1), radius: 8, y: 2)
    .padding(.top, Space.l)
    .padding(.bottom, Space.m)
    .background { fade.padding(.horizontal, -Space.s) }
  }

  private var fade: some View {
    VStack(spacing: 0) {
      LinearGradient(colors: [Theme.background.opacity(0), Theme.background], startPoint: .top, endPoint: .bottom).frame(height: Space.l)
      Theme.background
    }
  }
}

private struct ChainLabel: View {
  let text: String
  let fill: Color
  let ink: Color
  let border: Color

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
    Text(text)
      .font(.callout.weight(.semibold))
      .foregroundStyle(ink)
      .padding(.horizontal, 9)
      .padding(.vertical, 3)
      .background(fill, in: shape)
      .overlay(shape.strokeBorder(border, lineWidth: 1))
  }
}
