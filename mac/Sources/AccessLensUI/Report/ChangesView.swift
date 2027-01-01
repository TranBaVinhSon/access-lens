import AccessLensCore
import SwiftUI

struct ChangesView: View {
  @Environment(AppModel.self) private var model
  @State private var showAllActivity = false

  var body: some View {
    let l = model.l
    if let report = model.report {
      let changes = report.map.changes
      let since = report.clock.day(changes.since, l)
      Page {
        AskSection(limit: 8, linksToChanges: false)

        VStack(alignment: .leading, spacing: Space.m) {
          SectionHeader(changes.since == nil ? ReportTab.changes.title(l) : l.changesNew(since), symbol: "clock")
          if changes.first || changes.since == nil {
            Note(l.changesFirst)
          } else if changes.added.isEmpty {
            Note(l.changesNone(since))
          } else {
            RowList(Array(changes.added.enumerated()).map { Numbered(id: $0.offset, value: $0.element) }) { item in
              LogRow(LogLine(id: item.id, time: "", isNew: true, title: l(item.value.text), detail: l(item.value.source)))
            }
          }
          if let gone = report.goneText(l) { GapNote { Text(gone) } }
        }

        if !report.map.removed.isEmpty {
          VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader(l.removedByYou, symbol: "checkmark.circle")
            Note(l.removedByYouNote)
            RowList(Array(report.map.removed.enumerated()).map { Numbered(id: $0.offset, value: $0.element) }) { item in
              LogRow(LogLine(id: item.id, time: report.clock.short(item.value.at, l), isNew: false, title: l(item.value.text), detail: ""))
            }
          }
        }

        let activity = report.otherActivity(l)
        let unread = report.map.watch.filter { !$0.done }
        if !activity.isEmpty || !unread.isEmpty {
          VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader(l.otherActivityTitle, symbol: "eye")
            if !activity.isEmpty {
              RowList(showAllActivity ? activity : Array(activity.prefix(12))) { LogRow($0) }
              if activity.count > 12 && !showAllActivity {
                TextLink(l.showAll(activity.count), symbol: "chevron.down") { showAllActivity = true }
              }
            }
            if !unread.isEmpty {
              GapNote {
                VStack(alignment: .leading, spacing: Space.xs) {
                  Text(l.watchNotRead)
                  ForEach(Array(unread.enumerated()), id: \.offset) { _, page in
                    if let url = page.url {
                      TextLink("\(page.name) \(l(page.what).lowercasedFirst)", symbol: "arrow.up.right") { model.open(url) }
                    } else {
                      Text("\(page.name) (\(l(page.what)))")
                    }
                  }
                }
              }
            }
          }
        }

        if let breaches = report.map.breaches {
          VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader(l.pastBreachesTitle, symbol: "exclamationmark.triangle")
            VStack(alignment: .leading, spacing: Space.xs) {
              Note((breaches.hits.isEmpty ? l.pastNone(breaches.total) : l.pastSome) + l.pastSource + l.pastMiss)
              TextLink("haveibeenpwned.com", symbol: "arrow.up.right") { model.open(URL(string: "https://haveibeenpwned.com")!) }
            }
            if !breaches.hits.isEmpty {
              RowList(Array(breaches.hits.enumerated()).map { Numbered(id: $0.offset, value: $0.element) }) { item in
                VStack(alignment: .leading, spacing: 2) {
                  Text("\(item.value.title), \(item.value.date)").font(.body.weight(.medium))
                  Text(item.value.data.joined(separator: ", ")).font(.callout).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, Space.s)
              }
            }
          }
        }
      }
    }
  }
}

struct Numbered<Value>: Identifiable {
  let id: Int
  let value: Value
}
