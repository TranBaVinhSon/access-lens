import AccessLensCore
import SwiftUI

struct OverviewView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    if let report = model.report {
      Page {
        OverviewHero(report: report)
        AgentSummaryCard()
        if !report.overviewShares.isEmpty { OverviewVerdictBar(shares: report.overviewShares) }
        OverviewTiles(tiles: report.overviewTiles(model.l))
        OverviewMapSection(report: report)
        OverviewFirstFixes(report: report)
        AskSection(limit: 3, linksToChanges: true)
      }
    }
  }
}

private struct OverviewHero: View {
  @Environment(AppModel.self) private var model
  let report: Report

  var body: some View {
    let l = model.l, status = report.overviewStatus
    Card(padding: Space.xl) {
      HStack(alignment: .center, spacing: Space.xl) {
        Image(systemName: symbol(status))
          .font(.system(size: 36, weight: .medium))
          .foregroundStyle(ink(status))
          .frame(width: 76, height: 76)
          .background(color(status), in: Circle())
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: Space.xs) {
          Text(title(status, l)).font(.title.weight(.bold)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
          if case .open = status { Text(l.overview.fixesToday(0)).font(.callout.weight(.semibold)).foregroundStyle(Theme.riskText) }
          (Text("\(report.overviewTotal)").fontWeight(.bold) + Text(" " + l.overview.services(report.overviewTotal)))
            .font(.title3)
            .foregroundStyle(Theme.ink)
          let use = report.overviewUse(l)
          if !use.isEmpty { Note(use) }
          if status == .clear && !report.unreadPages.isEmpty { Note(l.overview.statusUnread(report.unreadPages.count)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if status != .clear {
          Button(l.overview.seeWhatToFix) { model.show(.todo) }.buttonStyle(.primary).controlSize(.large).fixedSize()
        } else if !report.unreadPages.isEmpty {
          Button(l.overview.seeWhatToCheck) { model.show(.coverage) }.buttonStyle(.secondary).controlSize(.large).fixedSize()
        }
      }
    }
  }

  private func title(_ status: OverviewStatus, _ l: L) -> String {
    switch status {
    case .dueToday(let n): l.overview.statusToday(n)
    case .open(let n): l.overview.statusOpen(n)
    case .clear: report.map.findings.isEmpty ? l.overview.nothingFound : l.overview.statusAllDone
    }
  }

  private func symbol(_ status: OverviewStatus) -> String {
    status == .clear ? "checkmark.shield.fill" : "exclamationmark.shield.fill"
  }

  private func color(_ status: OverviewStatus) -> Color {
    switch status {
    case .dueToday: Theme.getsIn
    case .open: Theme.riskLine
    case .clear: Theme.good
    }
  }

  private func ink(_ status: OverviewStatus) -> Color {
    if case .open = status { return .black }
    return Theme.card
  }
}

private struct OverviewVerdictBar: View {
  @Environment(AppModel.self) private var model
  let shares: [OverviewShare]

  var body: some View {
    let l = model.l
    Card {
      VStack(alignment: .leading, spacing: Space.m) {
        HStack(alignment: .firstTextBaseline) {
          Text(l.overview.splitTitle).font(.headline).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
          Spacer(minLength: Space.m)
          if let total = shares.first?.total { Text("\(total) \(l.overview.services(total))").font(.callout).foregroundStyle(Theme.soft) }
        }
        GeometryReader { proxy in
          let room = proxy.size.width - 2 * CGFloat(shares.count - 1)
          HStack(spacing: 2) {
            ForEach(shares) { share in
              segment(share, l).frame(width: max(8, room * share.fraction))
            }
          }
        }
        .frame(height: 28)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        OverviewFlow(spacing: Space.xl, lineSpacing: Space.s) {
          ForEach(shares) { share in
            Button { model.showServices(.list, filter: share.verdict) } label: {
              HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Theme.verdict(share.verdict)).frame(width: 12, height: 12)
                Text(l.verdict(share.verdict)).foregroundStyle(Theme.soft)
                Text("\(share.count)").fontWeight(.semibold).foregroundStyle(Theme.ink)
              }
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
          }
        }
      }
    }
  }

  private func segment(_ share: OverviewShare, _ l: L) -> some View {
    let label = "\(l.verdict(share.verdict)): \(l.overview.of(share.count, share.total))"
    return Button { model.showServices(.list, filter: share.verdict) } label: {
      Theme.verdict(share.verdict)
        .overlay(alignment: .leading) {
          ViewThatFits(in: .horizontal) {
            Text("\(share.percent)%").font(.callout.weight(.semibold)).foregroundStyle(ink(share.verdict)).fixedSize().padding(.horizontal, 9)
            Color.clear
          }
        }
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help("\(label) (\(share.percent)%)")
    .accessibilityLabel(label)
  }

  private func ink(_ verdict: Verdict) -> Color {
    switch verdict {
    case .stop, .keep: Theme.card
    case .check: .black
    case .unknown: Theme.ink
    }
  }
}

private struct OverviewTiles: View {
  @Environment(AppModel.self) private var model
  let tiles: [OverviewTile]

  var body: some View {
    HStack(alignment: .top, spacing: Space.m) {
      ForEach(tiles) { tile in
        Button { open(tile.kind) } label: {
          VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.m) {
              Image(systemName: symbol(tile.kind))
                .font(.body.weight(.medium))
                .foregroundStyle(tile.urgent ? Theme.card : Theme.soft)
                .frame(width: 34, height: 34)
                .background(tile.urgent ? Theme.getsIn : Theme.background, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
              Text("\(tile.count)").font(.title.weight(.bold).monospacedDigit()).foregroundStyle(Theme.ink)
              Spacer(minLength: 0)
              Image(systemName: "chevron.right").font(.callout).foregroundStyle(Theme.keep)
            }
            VStack(alignment: .leading, spacing: 2) {
              Text(tile.label).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
              if let note = tile.note {
                Text(note)
                  .fontWeight(tile.urgent ? .semibold : .regular)
                  .foregroundStyle(tile.urgent ? Theme.getsIn : Theme.soft)
                  .fixedSize(horizontal: false, vertical: true)
              }
            }
            .font(.callout)
            .multilineTextAlignment(.leading)
          }
          .padding(Space.m)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .buttonStyle(OverviewCardButtonStyle())
      }
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  private func open(_ kind: OverviewTile.Kind) {
    switch kind {
    case .fixes: model.show(.todo)
    case .apps: model.showServices(.connections)
    case .keys: model.showWhatIf(model.report?.node("device")?.id)
    case .changes: model.show(.changes)
    }
  }

  private func symbol(_ kind: OverviewTile.Kind) -> String {
    switch kind {
    case .fixes: "shield"
    case .apps: "link"
    case .keys: "key"
    case .changes: "eye"
    }
  }
}

private struct OverviewFirstFixes: View {
  @Environment(AppModel.self) private var model
  let report: Report

  var body: some View {
    let l = model.l, total = report.map.findings.count
    VStack(alignment: .leading, spacing: Space.m) {
      SectionHeader(total == 0 ? l.overview.nothingFound : l.overview.firstTitle, symbol: "shield") {
        if total > 3 { TextLink(l.viewAll(total)) { model.show(.todo) } }
      }
      if total > 0 { RowList(report.overviewFixes) { FixRow(finding: $0) } }
      if let gap = report.overviewGap(l) {
        GapNote {
          VStack(alignment: .leading, spacing: Space.xs) {
            Text(gap)
            TextLink(l.overview.seeWhatToCheck) { model.show(.coverage) }
          }
        }
      }
    }
  }
}
