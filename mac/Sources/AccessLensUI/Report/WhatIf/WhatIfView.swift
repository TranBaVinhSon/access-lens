import AccessLensCore
import SwiftUI

struct WhatIfView: View {
  @Environment(AppModel.self) private var model
  @State private var explained: NodeID?

  var body: some View {
    let l = model.l
    if let report = model.report {
      let answer = report.whatIf(model.whatIfTarget)
      Page {
        VStack(alignment: .leading, spacing: Space.m) {
          SectionHeader(l.whatIf.title, symbol: "scope") {
            if let answer { WhatIfOtherMenu(report: report, chosen: answer.node) }
          }
          if let answer { WhatIfShortlist(report: report, chosen: answer.node.id) }
        }
        if let answer {
          WhatIfAnswer(report: report, answer: answer).id(answer.node.id)
          let reach = explained.flatMap(answer.reach) ?? report.whatIfFirstLook(answer)
          LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionFooters) {
            Section {
              WhatIfWall(report: report, answer: answer, explained: reach?.id) { explained = $0 }
            } footer: {
              if let reach { WhatIfWayIn(report: report, answer: answer, reach: reach) }
            }
          }
          if !answer.ranking.steps.isEmpty { WhatIfSteps(report: report, answer: answer).id(answer.node.id) }
        } else {
          Note(l.whatIf.empty)
        }
      }
      .onChange(of: answer?.node.id) {
        explained = nil
        guard let answer else { return }
        let said = report.whatIfAnswer(answer, l).map(\.text).joined()
        AccessibilityNotification.Announcement("\(report.whatIfLead(answer, l)) \(said)").post()
      }
    }
  }
}

private struct WhatIfAnswer: View {
  @Environment(AppModel.self) private var model
  @State private var showPlaces = false
  let report: Report
  let answer: WhatIf

  var body: some View {
    let l = model.l
    VStack(alignment: .leading, spacing: Space.s) {
      VStack(alignment: .leading, spacing: 2) {
        Text(report.whatIfLead(answer, l)).font(.title3).foregroundStyle(Theme.soft)
        Text(headline).font(.system(size: 26, weight: .bold)).foregroundStyle(Theme.ink)
      }
      .fixedSize(horizontal: false, vertical: true)
      .textSelection(.enabled)
      .accessibilityElement(children: .combine)
      if let note = report.whatIfNote(answer, l) { Note(note) }
      if answer.node.type == .key && answer.node.places.count > 1 { places(l) }
    }
  }

  private var headline: AttributedString {
    report.whatIfAnswer(answer, model.l).reduce(into: AttributedString()) { text, part in
      var run = AttributedString(part.text)
      if let state = part.state { run.foregroundColor = state.textColor }
      text += run
    }
  }

  private func places(_ l: L) -> some View {
    VStack(alignment: .leading, spacing: Space.xs) {
      TextLink(report.keyFile(answer.node, l), symbol: showPlaces ? "chevron.up" : "chevron.down") { showPlaces.toggle() }
      if showPlaces {
        ForEach(Array(answer.node.places.dropFirst().enumerated()), id: \.offset) { _, place in Note(place) }
      }
    }
  }
}
