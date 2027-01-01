import AccessLensCore
import AppKit
import SwiftUI

public struct Card<Content: View>: View {
  private let padding: CGFloat
  private let content: Content

  public init(padding: CGFloat = Space.l, @ViewBuilder content: () -> Content) {
    self.padding = padding
    self.content = content()
  }

  public var body: some View {
    content
      .padding(padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(Theme.line.opacity(0.7), lineWidth: 1))
  }
}

public enum ChipTone {
  case neutral, high, medium, low, good, info, accent

  var ink: Color {
    switch self {
    case .neutral, .low: Theme.soft
    case .high: Theme.getsIn
    case .medium: Theme.riskText
    case .good: Theme.good
    case .info: Theme.read
    case .accent: Theme.accent
    }
  }
}

public struct Chip: View {
  private let text: String
  private let tone: ChipTone
  private let symbol: String?

  public init(_ text: String, tone: ChipTone = .neutral, symbol: String? = nil) {
    self.text = text
    self.tone = tone
    self.symbol = symbol
  }

  public var body: some View {
    HStack(spacing: 4) {
      if let symbol { Image(systemName: symbol).imageScale(.small) }
      Text(text)
    }
    .font(.caption.weight(.semibold))
    .foregroundStyle(tone.ink)
    .padding(.horizontal, 8)
    .padding(.vertical, 3)
    .background(tone.ink.opacity(0.12), in: Capsule())
    .fixedSize()
  }
}

extension Chip {
  public init(severity: Severity, _ l: L) {
    self.init(l.when(severity), tone: severity == .high ? .high : severity == .medium ? .medium : .low)
  }

  public init(verdict: Verdict, _ l: L, short: Bool = true) {
    let tone: ChipTone = verdict == .stop ? .high : verdict == .check ? .medium : verdict == .keep ? .good : .neutral
    self.init(verdict == .unknown && short ? l.verdictShortUnknown : l.verdict(verdict), tone: tone, symbol: Theme.verdictSymbol(verdict))
  }
}

public struct SectionHeader<Trailing: View>: View {
  private let title: String
  private let symbol: String?
  private let trailing: Trailing

  public init(_ title: String, symbol: String? = nil, @ViewBuilder trailing: () -> Trailing) {
    self.title = title
    self.symbol = symbol
    self.trailing = trailing()
  }

  public var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
      if let symbol { Image(systemName: symbol).foregroundStyle(Theme.soft) }
      Text(title).font(.title3.weight(.semibold)).foregroundStyle(Theme.ink)
      Spacer(minLength: Space.m)
      trailing
    }
    .accessibilityAddTraits(.isHeader)
  }
}

extension SectionHeader where Trailing == EmptyView {
  public init(_ title: String, symbol: String? = nil) {
    self.init(title, symbol: symbol) { EmptyView() }
  }
}

public struct Note: View {
  private let text: String
  public init(_ text: String) { self.text = text }

  public var body: some View {
    Text(text).font(.callout).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
  }
}

public struct GapNote<Content: View>: View {
  private let content: Content
  public init(@ViewBuilder content: () -> Content) { self.content = content() }

  public var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
      Image(systemName: "info.circle").foregroundStyle(Theme.riskText)
      content.font(.callout).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .padding(Space.m)
    .background(Theme.risk.opacity(0.35), in: RoundedRectangle(cornerRadius: Theme.smallCorner, style: .continuous))
  }
}

public struct TextLink: View {
  private let title: String
  private let symbol: String?
  private let action: () -> Void

  public init(_ title: String, symbol: String? = "arrow.right", action: @escaping () -> Void) {
    self.title = title
    self.symbol = symbol
    self.action = action
  }

  public var body: some View {
    Button(action: action) {
      HStack(spacing: 4) {
        Text(title)
        if let symbol { Image(systemName: symbol).imageScale(.small) }
      }
      .font(.callout.weight(.medium))
      .foregroundStyle(Theme.accent)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

public struct PageLink: View {
  @Environment(AppModel.self) private var model
  private let title: String
  private let url: URL
  private let prominent: Bool

  public init(_ title: String, url: URL, prominent: Bool = false) {
    self.title = title
    self.url = url
    self.prominent = prominent
  }

  public var body: some View {
    let label = Label(title, systemImage: "arrow.up.right.square")
    if prominent {
      Button { model.open(url) } label: { label }.buttonStyle(.primary)
    } else {
      Button { model.open(url) } label: { label }.buttonStyle(.secondary)
    }
  }
}

public struct CopyButton: View {
  @Environment(AppModel.self) private var model
  @State private var copied = false
  private let title: String
  private let text: String
  private let symbol: String
  private let prominent: Bool

  public init(_ title: String, text: String, symbol: String = "doc.on.doc", prominent: Bool = false) {
    self.title = title
    self.text = text
    self.symbol = symbol
    self.prominent = prominent
  }

  public var body: some View {
    let button = Button {
      model.copy(text)
      copied = true
      Task {
        try? await Task.sleep(for: .seconds(1.3))
        copied = false
      }
    } label: {
      Label(copied ? model.l.copied : title, systemImage: copied ? "checkmark" : symbol)
    }
    if prominent { button.buttonStyle(.primary) } else { button.buttonStyle(.secondary) }
  }
}

public struct AvatarView: View {
  @Environment(AppModel.self) private var model
  private let node: Node
  private let size: CGFloat

  public init(_ node: Node, size: CGFloat = 28) {
    self.node = node
    self.size = size
  }

  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
    Group {
      switch Avatar(node, icons: model.report?.map.icons ?? [:]) {
      case .symbol(let type):
        Image(systemName: AvatarView.symbol(type))
          .font(.system(size: size * 0.5, weight: .medium))
          .foregroundStyle(Theme.soft)
          .frame(width: size, height: size)
          .background(Theme.faint, in: shape)
      case .image(let source):
        if let image = IconCache.image(source) {
          Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
            .padding(size * 0.14)
            .frame(width: size, height: size)
            .background(Color.white, in: shape)
            .overlay(shape.strokeBorder(Theme.line.opacity(0.6), lineWidth: 0.5))
        } else {
          letter(node.name.en.first.map { String($0).uppercased() } ?? "?", hue: 205, shape)
        }
      case .letter(let text, let hue):
        letter(text, hue: hue, shape)
      }
    }
    .accessibilityHidden(true)
  }

  private func letter(_ text: String, hue: Double, _ shape: RoundedRectangle) -> some View {
    Text(text)
      .font(.system(size: size * 0.46, weight: .semibold, design: .rounded))
      .foregroundStyle(Color(hue: hue / 360, saturation: 0.55, brightness: 0.42))
      .frame(width: size, height: size)
      .background(Color(hue: hue / 360, saturation: 0.22, brightness: 0.95), in: shape)
  }

  static func symbol(_ type: NodeType) -> String {
    switch type {
    case .device: "laptopcomputer"
    case .key: "key"
    case .package: "shippingbox"
    case .inbox: "envelope"
    default: "app"
    }
  }
}

@MainActor
enum IconCache {
  private static var images: [String: NSImage?] = [:]

  static func image(_ source: String) -> NSImage? {
    if let known = images[source] { return known }
    var image: NSImage?
    if let comma = source.firstIndex(of: ","), source.hasPrefix("data:image/") {
      let header = source[..<comma], payload = String(source[source.index(after: comma)...])
      let data = header.hasSuffix(";base64") ? Data(base64Encoded: payload) : payload.removingPercentEncoding?.data(using: .utf8)
      image = data.flatMap { NSImage(data: $0) }
    }
    images[source] = image
    return image
  }
}

public struct Page<Content: View>: View {
  private let content: Content
  public init(@ViewBuilder content: () -> Content) { self.content = content() }

  public var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.xl) { content }
        .frame(maxWidth: Theme.pageWidth, alignment: .leading)
        .padding(.horizontal, Space.xl)
        .padding(.vertical, Space.xl)
        .frame(maxWidth: .infinity)
    }
    .background(Theme.background)
  }
}

public struct LogRow: View {
  @Environment(AppModel.self) private var model
  private let line: LogLine
  public init(_ line: LogLine) { self.line = line }

  public var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.m) {
      VStack(alignment: .leading, spacing: 4) {
        if !line.time.isEmpty { Text(line.time).font(.callout).foregroundStyle(Theme.soft) }
        if line.isNew { Chip(model.l.isNew, tone: .accent) }
      }
      .frame(width: 64, alignment: .leading)
      VStack(alignment: .leading, spacing: 2) {
        Text(line.title).font(.body.weight(.medium)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
        if !line.detail.isEmpty {
          Text(line.detail).font(.callout).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
        }
      }
      .textSelection(.enabled)
      Spacer(minLength: 0)
    }
    .padding(.vertical, Space.s)
  }
}

public struct RowList<Item: Identifiable, Row: View>: View {
  private let items: [Item]
  private let row: (Item) -> Row

  public init(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) {
    self.items = items
    self.row = row
  }

  public var body: some View {
    Card(padding: 0) {
      VStack(spacing: 0) {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
          if index > 0 { Divider().overlay(Theme.faint) }
          row(item).padding(.horizontal, Space.l)
        }
      }
      .padding(.vertical, Space.xs)
    }
  }
}

public struct AskSection: View {
  @Environment(AppModel.self) private var model
  @State private var expanded = false
  private let limit: Int
  private let linksToChanges: Bool

  public init(limit: Int, linksToChanges: Bool) {
    self.limit = limit
    self.linksToChanges = linksToChanges
  }

  public var body: some View {
    let l = model.l
    let lines = model.report?.askLines(l) ?? []
    if !lines.isEmpty {
      VStack(alignment: .leading, spacing: Space.m) {
        SectionHeader(l.askTitle, symbol: "eye") {
          if linksToChanges && lines.count > limit { TextLink(l.viewAll(lines.count)) { model.show(.changes) } }
        }
        Note(l.askNote)
        RowList(expanded ? lines : Array(lines.prefix(limit))) { LogRow($0) }
        if !linksToChanges && !expanded && lines.count > limit {
          TextLink(l.showAll(lines.count), symbol: "chevron.down") { expanded = true }
        }
      }
    }
  }
}

public struct AppButtonStyle: ButtonStyle {
  public enum Kind { case primary, secondary, danger }

  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.controlSize) private var controlSize
  private let kind: Kind

  public init(_ kind: Kind) { self.kind = kind }

  public func makeBody(configuration: Configuration) -> some View {
    let big = controlSize == .large || controlSize == .extraLarge
    let shape = RoundedRectangle(cornerRadius: big ? 10 : 7, style: .continuous)
    let ink: Color = kind == .primary ? Theme.onAccent : kind == .danger ? Theme.getsIn : Theme.ink
    let fill: Color = kind == .primary ? Theme.accent : Theme.card
    configuration.label
      .font((big ? Font.body : Font.callout).weight(kind == .primary ? .semibold : .medium))
      .foregroundStyle(ink)
      .padding(.horizontal, controlSize == .extraLarge ? 22 : big ? 16 : 11)
      .padding(.vertical, controlSize == .extraLarge ? 12 : big ? 8 : 5)
      .background(fill, in: shape)
      .overlay(shape.strokeBorder(kind == .primary ? Color.clear : kind == .danger ? Theme.getsIn.opacity(0.5) : Theme.line, lineWidth: 1))
      .overlay(shape.fill(Color.black.opacity(configuration.isPressed ? 0.12 : 0)))
      .opacity(isEnabled ? 1 : 0.4)
      .contentShape(shape)
  }
}

extension ButtonStyle where Self == AppButtonStyle {
  public static var primary: AppButtonStyle { AppButtonStyle(.primary) }
  public static var secondary: AppButtonStyle { AppButtonStyle(.secondary) }
  public static var danger: AppButtonStyle { AppButtonStyle(.danger) }
}

struct WindowBackground: NSViewRepresentable {
  func makeNSView(context: Context) -> NSView {
    let view = NSView()
    DispatchQueue.main.async { [weak view] in
      guard let window = view?.window else { return }
      window.titlebarAppearsTransparent = true
      window.backgroundColor = NSColor(Theme.background)
    }
    return view
  }

  func updateNSView(_ view: NSView, context: Context) {}
}

public struct AppSwitchStyle: ToggleStyle {
  @Environment(\.isEnabled) private var isEnabled

  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    Button { configuration.isOn.toggle() } label: {
      HStack(spacing: Space.s) {
        Capsule()
          .fill(configuration.isOn ? Theme.accent : Theme.line)
          .frame(width: 34, height: 20)
          .overlay(alignment: configuration.isOn ? .trailing : .leading) {
            Circle().fill(Color.white).shadow(color: .black.opacity(0.2), radius: 1, y: 0.5).padding(2)
          }
          .animation(.easeOut(duration: 0.15), value: configuration.isOn)
        configuration.label
      }
      .opacity(isEnabled ? 1 : 0.45)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
  }
}

extension ToggleStyle where Self == AppSwitchStyle {
  public static var appSwitch: AppSwitchStyle { AppSwitchStyle() }
}

struct FlowLayout: Layout {
  var spacing: CGFloat = Space.s
  var lineSpacing: CGFloat?
  var alignment: VerticalAlignment = .top

  private struct Line {
    var frames: [CGRect] = []
    var height: CGFloat = 0
  }

  private func lines(_ subviews: Subviews, width: CGFloat) -> [Line] {
    var lines = [Line()], x: CGFloat = 0
    for subview in subviews {
      let natural = subview.sizeThatFits(.unspecified)
      let size = natural.width > width ? subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) : natural
      if x > 0 && x + size.width > width {
        lines.append(Line())
        x = 0
      }
      lines[lines.count - 1].frames.append(CGRect(origin: CGPoint(x: x, y: 0), size: size))
      lines[lines.count - 1].height = max(lines[lines.count - 1].height, size.height)
      x += size.width + spacing
    }
    return lines
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let lines = lines(subviews, width: proposal.width ?? .infinity)
    let height = lines.map(\.height).reduce(0, +) + (lineSpacing ?? spacing) * CGFloat(lines.count - 1)
    return CGSize(width: lines.flatMap(\.frames).map(\.maxX).max() ?? 0, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var y = bounds.minY, index = subviews.startIndex
    for line in lines(subviews, width: bounds.width) {
      for frame in line.frames {
        let room = line.height - frame.height
        let offset = alignment == .center ? room / 2 : alignment == .bottom ? room : 0
        subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: y + offset), proposal: ProposedViewSize(frame.size))
        index = subviews.index(after: index)
      }
      y += line.height + (lineSpacing ?? spacing)
    }
  }
}
