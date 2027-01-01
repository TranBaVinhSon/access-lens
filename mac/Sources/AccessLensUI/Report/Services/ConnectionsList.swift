import AccessLensCore
import SwiftUI

struct ConnectionsList: View {
  @Environment(AppModel.self) private var model
  let report: Report
  let compact: Bool

  var body: some View {
    let l = model.l
    let lines = report.connectionLines(l)
    let titles = [l.services.fromColumn, l.services.toColumn, l.services.accessColumn, l.lastUsed]
    if lines.isEmpty {
      Card { Note(l.services.emptyMap) }
    } else {
      ServicesTable(lines) {
        ServicesTableHeader(titles: titles, columns: ConnectionRow.columns(compact))
      } row: {
        ConnectionRow(line: $0, compact: compact)
      }
    }
  }
}

private struct ConnectionRow: View {
  @Environment(AppModel.self) private var model
  let line: ConnectionLine
  let compact: Bool

  static func columns(_ compact: Bool) -> ServicesColumns {
    compact
      ? ServicesColumns(.share(1.1), .share(0.9), .share(1.3), .fixed(92))
      : ServicesColumns(.share(1.1), .share(0.9), .share(1.5), .fixed(92), .fixed(72))
  }

  var body: some View {
    let columns = ConnectionRow.columns(compact)
    columns {
      HStack(spacing: Space.m) {
        AvatarView(line.from)
        Text(line.fromName.breakable).font(.body.weight(.medium))
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Text(line.toName.breakable).frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .leading, spacing: Space.xs) {
        Chip(line.access, tone: tone)
        if !line.what.isEmpty { Text(line.what.breakable).font(.callout).foregroundStyle(Theme.soft) }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .leading, spacing: 6) {
        if !line.lastUsed.isEmpty { Text(line.lastUsed).font(.callout).foregroundStyle(Theme.soft) }
        if compact { removeButton }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if !compact { removeButton.frame(maxWidth: .infinity, alignment: .trailing) }
    }
    .foregroundStyle(Theme.ink)
    .padding(.horizontal, Space.l)
    .padding(.vertical, Space.m)
  }

  private var tone: ChipTone {
    switch line.tone {
    case .full: .high
    case .write: .medium
    case .read: .info
    case nil: .neutral
    }
  }

  private var removeButton: some View {
    HStack {
      if line.edge.removal != nil {
        Button(model.l.remove) { model.sheet = .removeConnection(line.edge.id) }.buttonStyle(.secondary).fixedSize()
      }
    }
  }
}
