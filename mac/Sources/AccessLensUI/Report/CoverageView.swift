import AccessLensCore
import SwiftUI

struct CoverageView: View {
  @Environment(AppModel.self) private var model
  @State private var showAllUnread = false
  @State private var showAllRead = false

  var body: some View {
    let l = model.l
    if let report = model.report {
      Page {
        if let record = model.scanRecord { lastScan(record, report) }

        let unread = report.unreadPages
        if !unread.isEmpty {
          VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader(l.notCheckedYet, symbol: "questionmark.circle")
            let shown = showAllUnread ? unread : Array(unread.prefix(report.unreadPagesShown))
            RowList(Array(shown.enumerated()).map { Numbered(id: $0.offset, value: $0.element) }) { item in
              HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                VStack(alignment: .leading, spacing: 2) {
                  Text(item.value.name).font(.body.weight(.medium))
                  if !item.value.menu.isEmpty {
                    Text(item.value.menu).font(.callout).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                  }
                }
                Spacer(minLength: Space.m)
                if let url = item.value.url { TextLink(l.openPageShort, symbol: "arrow.up.right") { model.open(url) } }
              }
              .padding(.vertical, Space.s)
            }
            if unread.count > shown.count { TextLink(l.showAll(unread.count), symbol: "chevron.down") { showAllUnread = true } }
          }
        }
        if let elsewhere = report.elsewhereText(l) { GapNote { Text(elsewhere) } }
        if !report.notOnMapNames.isEmpty { GapNote { Text(l.notOnMap(report.notOnMapNames.joined(separator: l.comma))) } }

        VStack(alignment: .leading, spacing: Space.m) {
          SectionHeader(l.checkedTitle, symbol: "checkmark.circle")
          let lines = report.coverageLines(l)
          RowList(showAllRead ? lines : Array(lines.prefix(6))) { line in
            VStack(alignment: .leading, spacing: 2) {
              Text(line.title).font(.body.weight(.medium))
              Text(line.detail).font(.callout).foregroundStyle(Theme.soft)
              ForEach(Array(line.notes.enumerated()), id: \.offset) { _, note in
                Text(note).font(.callout).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
              }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Space.s)
            .textSelection(.enabled)
          }
          if lines.count > 6 && !showAllRead { TextLink(l.showAll(lines.count), symbol: "chevron.down") { showAllRead = true } }
        }
        if !report.map.dropped.isEmpty { GapNote { Text(l.droppedList(report.map.dropped.joined(separator: l.comma))) } }
      }
    }
  }

  private func lastScan(_ record: ScanRecord, _ report: Report) -> some View {
    let l = model.l
    let approved = Set(record.approved)
    let leftOut = ScanSelection(approved).leftOut
    return VStack(alignment: .leading, spacing: Space.m) {
      SectionHeader(l.lastScanTitle, symbol: "arrow.triangle.2.circlepath")
      Card {
        VStack(alignment: .leading, spacing: Space.m) {
          Text(l.summaryBy(record.agent.displayName, report.clock.day(record.ended, l))).font(.body.weight(.medium))
          VStack(alignment: .leading, spacing: Space.xs) {
            Text(l.scanSourcesRan).font(.callout).foregroundStyle(Theme.soft)
            Text(record.approved.map { $0.title(l) }.joined(separator: l.comma)).fixedSize(horizontal: false, vertical: true)
          }
          if !leftOut.isEmpty {
            VStack(alignment: .leading, spacing: Space.xs) {
              Text(l.scanSourcesLeftOut).font(.callout).foregroundStyle(Theme.riskText)
              Text(leftOut.map { $0.title(l) }.joined(separator: l.comma)).fixedSize(horizontal: false, vertical: true)
            }
          }
          let unfinished = record.unfinishedStages
          if !unfinished.isEmpty {
            Text(l.scanGaps(unfinished.map { $0.title(l) }.joined(separator: l.comma)))
              .foregroundStyle(Theme.riskText)
              .fixedSize(horizontal: false, vertical: true)
          }
          if record.strayCommands > 0 {
            Note(l.strayCommands(record.agent.displayName, tried: record.strayCommands, refused: record.refusedCommands))
          }
        }
      }
    }
  }
}
