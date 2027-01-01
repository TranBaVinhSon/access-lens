import AccessLensCore
import SwiftUI

struct OverviewMapSection: View {
  @Environment(AppModel.self) private var model
  @State private var focus: NodeID?
  @State private var page = 0
  @State private var selected: OverviewLine.ID?
  let report: Report

  var body: some View {
    let l = model.l
    VStack(alignment: .leading, spacing: Space.m) {
      SectionHeader(l.overview.mapTitle, symbol: "link")
      Note(l.overview.mapNote)
      if let map = report.overviewMap(focus: focus, page: page, l) {
        Card(padding: 0) {
          VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Space.l) {
              HStack(spacing: Space.s) {
                focusMenu(map, l)
                Spacer(minLength: Space.m)
                if map.pages > 1 { pager(map, l) }
              }
              OverviewDiagram(report: report, map: map, selected: $selected)
              OverviewLegend()
            }
            .padding(Space.l)
            Divider().overlay(Theme.faint)
            Group {
              if let line = map.line(selected) {
                OverviewLineInspector(report: report, focus: map.focus, line: line).id(line.id)
              } else {
                OverviewFocusInspector(report: report, map: map)
              }
            }
            .padding(Space.l)
          }
        }
      } else {
        Card { Note(l.overview.mapEmpty) }
      }
    }
  }

  private func focusMenu(_ map: OverviewMap, _ l: L) -> some View {
    let choice = Binding(
      get: { map.focus.id },
      set: {
        focus = $0
        page = 0
        selected = nil
      })
    return HStack(spacing: Space.s) {
      Text(l.overview.focus).font(.callout).foregroundStyle(Theme.soft).fixedSize()
      Menu {
        Picker(l.overview.focus, selection: choice) {
          ForEach(report.overviewFocusChoices) { Text(report.name($0, l)).tag($0.id) }
        }
        .pickerStyle(.inline)
        .labelsHidden()
      } label: {
        HStack(spacing: 6) {
          Text(report.name(map.focus, l)).lineLimit(1)
          Image(systemName: "chevron.up.chevron.down").imageScale(.small).foregroundStyle(Theme.soft)
        }
      }
      .menuStyle(.button)
      .menuIndicator(.hidden)
      .buttonStyle(.secondary)
      .accessibilityLabel(l.overview.focus)
      .accessibilityValue(report.name(map.focus, l))
    }
  }

  private func pager(_ map: OverviewMap, _ l: L) -> some View {
    func turn(to page: Int) {
      self.page = page
      selected = nil
    }
    return HStack(spacing: Space.s) {
      Button(l.overview.previous) { turn(to: map.page - 1) }.disabled(map.page == 0)
      Text("\(map.page + 1)/\(map.pages)").font(.callout.monospacedDigit()).foregroundStyle(Theme.soft)
      Button(l.overview.next) { turn(to: map.page + 1) }.disabled(map.page == map.pages - 1)
    }
    .buttonStyle(.secondary)
    .fixedSize()
  }
}

private struct OverviewLegend: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    let l = model.l
    OverviewFlow(spacing: Space.l, lineSpacing: Space.xs) {
      entry(l.level(.full), .full)
      entry(l.level(.write), .write)
      entry(l.level(.read), .read)
      entry(l.overview.signInOrKey, nil)
    }
  }

  private func entry(_ label: String, _ tone: AccessTone?) -> some View {
    HStack(spacing: 6) {
      OverviewWire(from: CGPoint(x: 0, y: 2), to: CGPoint(x: 24, y: 2)).stroke(Theme.tone(tone), style: OverviewWire.style(tone, selected: false)).frame(width: 24, height: 4)
      Text(label).font(.caption).foregroundStyle(Theme.soft)
    }
  }
}

private enum OverviewEnd: Hashable {
  case middle
  case line(OverviewLine.ID)
}

private struct OverviewAnchors: PreferenceKey {
  static var defaultValue: [OverviewEnd: Anchor<CGRect>] { [:] }
  static func reduce(value: inout [OverviewEnd: Anchor<CGRect>], nextValue: () -> [OverviewEnd: Anchor<CGRect>]) {
    value.merge(nextValue()) { _, new in new }
  }
}

private struct OverviewWire: Shape {
  let from: CGPoint
  let to: CGPoint

  func path(in rect: CGRect) -> Path {
    Path { path in
      let middle = (from.x + to.x) / 2
      path.move(to: from)
      path.addCurve(to: to, control1: CGPoint(x: middle, y: from.y), control2: CGPoint(x: middle, y: to.y))
    }
  }

  static func style(_ tone: AccessTone?, selected: Bool) -> StrokeStyle {
    StrokeStyle(lineWidth: selected ? 3.5 : 1.75, lineCap: tone == .read ? .butt : .round, dash: tone == .read ? [6, 4] : [])
  }
}

private struct OverviewDiagram: View {
  @Environment(AppModel.self) private var model
  let report: Report
  let map: OverviewMap
  @Binding var selected: OverviewLine.ID?

  private let middleWidth: CGFloat = 112
  private let gutter: CGFloat = 36

  var body: some View {
    let l = model.l, name = report.name(map.focus, l)
    VStack(spacing: Space.s) {
      HStack(alignment: .lastTextBaseline, spacing: gutter) {
        heading(l.overview.getsInto(name), map.inboundCount)
        Color.clear.frame(width: middleWidth, height: 1)
        heading(l.overview.opens(name), map.outboundCount)
      }
      HStack(alignment: .center, spacing: gutter) {
        column(map.inbound, total: map.inboundCount, none: l.overview.nothingGetsIn)
        middle(name).frame(width: middleWidth)
        column(map.outbound, total: map.outboundCount, none: l.overview.opensNothing)
      }
      .frame(minHeight: 280)
      .backgroundPreferenceValue(OverviewAnchors.self) { anchors in
        GeometryReader { proxy in
          ForEach(map.lines) { line in
            if let end = anchors[.line(line.id)], let middle = anchors[.middle] { wire(line, proxy[end], proxy[middle]) }
          }
        }
        .accessibilityHidden(true)
      }
    }
  }

  private func heading(_ text: String, _ count: Int) -> some View {
    Text(count > 0 ? "\(text) · \(count)" : text)
      .font(.callout.weight(.semibold))
      .foregroundStyle(Theme.soft)
      .lineLimit(2)
      .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder
  private func column(_ lines: [OverviewLine], total: Int, none: String) -> some View {
    VStack(spacing: Space.s) {
      ForEach(lines) { line in
        OverviewNeighbor(report: report, line: line, selected: selected == line.id) { selected = line.id }
          .anchorPreference(key: OverviewAnchors.self, value: .bounds) { [.line(line.id): $0] }
      }
      if total == 0 {
        Text(none)
          .font(.callout)
          .foregroundStyle(Theme.soft)
          .multilineTextAlignment(.center)
          .padding(Space.l)
          .frame(maxWidth: .infinity)
          .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
      }
    }
    .frame(maxWidth: .infinity)
  }

  private func middle(_ name: String) -> some View {
    Button { selected = nil } label: {
      VStack(spacing: Space.m) {
        AvatarView(map.focus, size: 46)
          .frame(width: 80, height: 80)
          .background(Theme.card, in: Circle())
          .overlay(Circle().strokeBorder(selected == nil ? Theme.ink : Theme.line, lineWidth: selected == nil ? 2 : 1))
          .background(Circle().fill(Theme.faint).padding(-8))
          .anchorPreference(key: OverviewAnchors.self, value: .bounds) { [.middle: $0] }
        Text(name)
          .font(.body.weight(.semibold))
          .foregroundStyle(Theme.ink)
          .multilineTextAlignment(.center)
          .lineLimit(3)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected == nil ? .isSelected : [])
  }

  private func wire(_ line: OverviewLine, _ end: CGRect, _ middle: CGRect) -> some View {
    let inbound = line.side == .inbound
    let shape = OverviewWire(
      from: CGPoint(x: inbound ? end.maxX : end.minX, y: end.midY), to: CGPoint(x: inbound ? middle.minX - 9 : middle.maxX + 9, y: middle.midY))
    return Button { selected = line.id } label: {
      shape
        .stroke(Theme.tone(line.connection.tone), style: OverviewWire.style(line.connection.tone, selected: selected == line.id))
        .contentShape(shape.stroke(style: StrokeStyle(lineWidth: 12)))
    }
    .buttonStyle(.plain)
    .focusable(false)
    .zIndex(selected == line.id ? 1 : 0)
  }
}

private struct OverviewNeighbor: View {
  @Environment(AppModel.self) private var model
  let report: Report
  let line: OverviewLine
  let selected: Bool
  let select: () -> Void

  var body: some View {
    let l = model.l, it = line.connection, name = report.name(it.other, l), detail = report.subtitle(it, l)
    Button(action: select) {
      HStack(spacing: 10) {
        AvatarView(it.other, size: 30)
        VStack(alignment: .leading, spacing: 1) {
          Text(name).font(.callout.weight(.semibold)).foregroundStyle(Theme.ink)
          Text(detail).font(.caption).foregroundStyle(Theme.soft).truncationMode(it.kind == .key ? .middle : .tail)
        }
        .lineLimit(2)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        if let finding = report.finding(for: it) {
          Image(systemName: "exclamationmark.circle.fill")
            .font(.callout)
            .foregroundStyle(finding.isOverviewUrgent ? Theme.getsIn : Theme.riskLine)
            .accessibilityLabel(l(finding.title))
        }
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 8)
      .frame(minHeight: 49)
    }
    .buttonStyle(OverviewCardButtonStyle(selected: selected, corner: 10))
    .help("\(name): \(detail)")
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

private struct OverviewFocusInspector: View {
  @Environment(AppModel.self) private var model
  let report: Report
  let map: OverviewMap

  var body: some View {
    let l = model.l, node = map.focus, name = report.name(node, l)
    OverviewInspectorFrame(node: node, name: name, detail: node.domain ?? l(node.note) ?? "") {
      OverviewFlow(spacing: Space.xl, lineSpacing: Space.m) {
        OverviewFactView(l.overview.verdict) { Chip(verdict: node.verdict ?? .unknown, l) }
        ForEach(report.overviewFacts(map, l), id: \.label) { OverviewFactView($0) }
      }
      if let reason = l(node.reason) { Text(reason).font(.callout).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true) }
      Note(l.overview.hint)
      OverviewFlow {
        Button(l.overview.details) { model.sheet = .service(node.id) }.buttonStyle(.primary)
        OverviewWhatIfButton(report: report, node: node)
      }
    }
  }
}

private struct OverviewLineInspector: View {
  @Environment(AppModel.self) private var model
  let report: Report
  let focus: Node
  let line: OverviewLine

  var body: some View {
    let l = model.l, it = line.connection, other = report.name(it.other, l), middle = report.name(focus, l)
    let finding = report.finding(for: it), tags = report.overviewTags(it, l)
    OverviewInspectorFrame(node: it.other, name: other, detail: line.side == .inbound ? "\(other) → \(middle)" : "\(middle) → \(other)") {
      OverviewFlow(spacing: Space.xl, lineSpacing: Space.m) {
        OverviewFactView(l.overview.access) { Chip(report.levelText(it, l), tone: chipTone(it.tone)) }
        ForEach(report.overviewFacts(it, l), id: \.label) { OverviewFactView($0) }
      }
      if !tags.isEmpty {
        VStack(alignment: .leading, spacing: 6) {
          if it.kind == .access { Text(l.overview.itCan).font(.caption).foregroundStyle(Theme.soft) }
          OverviewFlow(spacing: 6, lineSpacing: 6) {
            ForEach(tags, id: \.self) { tag in
              Text(tag)
                .font(.callout)
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, Space.s)
                .padding(.vertical, 3)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
          }
        }
      }
      if it.kind == .key && it.other.note != nil { OverviewKeyPlaces(file: report.keyFile(it.other, l), more: Array(it.other.places.dropFirst())) }
      if let finding { warning(finding, l) }
      if it.removal != nil || it.other.type.isReal {
        OverviewFlow {
          if let removal = it.removal {
            Button { model.sheet = .removeConnection(removal.edge.id) } label: { Label(l.overview.remove(it.kind), systemImage: "minus.circle") }
              .buttonStyle(AppButtonStyle(finding?.isOverviewUrgent == true ? .danger : .primary))
          }
          if it.other.type.isReal {
            OverviewWhatIfButton(report: report, node: it.other)
            Button(l.overview.details) { model.sheet = .service(it.other.id) }.buttonStyle(.secondary)
          }
        }
      }
    }
  }

  private func chipTone(_ tone: AccessTone?) -> ChipTone {
    switch tone {
    case .full: .high
    case .write: .medium
    case .read: .info
    case nil: .neutral
    }
  }

  private func warning(_ finding: Finding, _ l: L) -> some View {
    let urgent = finding.isOverviewUrgent
    let shape = RoundedRectangle(cornerRadius: Theme.smallCorner, style: .continuous)
    return VStack(alignment: .leading, spacing: 2) {
      Text(l(finding.say) ?? l(finding.title)).font(.callout.weight(.semibold)).foregroundStyle(urgent ? Theme.getsIn : Theme.riskInk)
      Text(l(finding.why)).font(.callout).foregroundStyle(urgent ? Theme.ink : Theme.riskInk)
      TextLink(l.seeFix) { model.showFix(finding.id) }.padding(.top, Space.xs)
    }
    .fixedSize(horizontal: false, vertical: true)
    .padding(Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(urgent ? Color.clear : Theme.risk.opacity(0.6), in: shape)
    .overlay(shape.strokeBorder(urgent ? Theme.getsIn.opacity(0.6) : Theme.riskLine.opacity(0.7), lineWidth: 1))
  }
}

private struct OverviewInspectorFrame<Content: View>: View {
  let node: Node
  let name: String
  let detail: String
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: Space.l) {
      HStack(spacing: Space.m) {
        AvatarView(node, size: 40)
        VStack(alignment: .leading, spacing: 2) {
          Text(name).font(.headline).foregroundStyle(Theme.ink)
          if !detail.isEmpty { Text(detail).font(.callout).foregroundStyle(Theme.soft) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
      }
      content
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct OverviewFactView<Value: View>: View {
  private let label: String
  private let value: Value

  init(_ label: String, @ViewBuilder value: () -> Value) {
    self.label = label
    self.value = value()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Space.xs) {
      Text(label).font(.caption).foregroundStyle(Theme.soft)
      value.font(.callout.weight(.medium)).foregroundStyle(Theme.ink).frame(minHeight: 22)
    }
    .accessibilityElement(children: .combine)
  }
}

extension OverviewFactView where Value == Text {
  init(_ fact: OverviewFact) { self.init(fact.label) { Text(fact.value) } }
}

private struct OverviewKeyPlaces: View {
  @State private var expanded = false
  let file: String
  let more: [String]

  var body: some View {
    VStack(alignment: .leading, spacing: Space.xs) {
      if more.isEmpty {
        Text(file).foregroundStyle(Theme.ink)
      } else {
        TextLink(file, symbol: expanded ? "chevron.up" : "chevron.down") { expanded.toggle() }
        if expanded { ForEach(more, id: \.self) { Text($0).foregroundStyle(Theme.soft) } }
      }
    }
    .font(.callout)
    .fixedSize(horizontal: false, vertical: true)
    .textSelection(.enabled)
  }
}

private struct OverviewWhatIfButton: View {
  @Environment(AppModel.self) private var model
  let report: Report
  let node: Node

  var body: some View {
    if report.overviewReaches(node.id) {
      Button { model.showWhatIf(node.id) } label: { Label(model.l.whatIfQuestion(report.name(node, model.l)), systemImage: "scope") }
        .buttonStyle(.secondary)
    }
  }
}

extension Finding {
  fileprivate var isOverviewUrgent: Bool { severity == .high || verdict == .stop }
}
