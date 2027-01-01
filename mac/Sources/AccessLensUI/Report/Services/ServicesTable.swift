import SwiftUI

struct ServicesTable<Item: Identifiable, Header: View, Row: View>: View {
  private let items: [Item]
  private let header: Header
  private let row: (Item) -> Row

  init(_ items: [Item], @ViewBuilder header: () -> Header, @ViewBuilder row: @escaping (Item) -> Row) {
    self.items = items
    self.header = header()
    self.row = row
  }

  var body: some View {
    Card(padding: 0) {
      LazyVStack(spacing: 0) {
        header
        ForEach(items) { item in
          VStack(spacing: 0) {
            if Header.self != EmptyView.self || item.id != items.first?.id { Divider().overlay(Theme.faint) }
            row(item)
          }
        }
      }
    }
  }
}

extension ServicesTable where Header == EmptyView {
  init(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) {
    self.init(items, header: { EmptyView() }, row: row)
  }
}

struct ServicesTableHeader: View {
  let titles: [String]
  let columns: ServicesColumns

  var body: some View {
    columns {
      ForEach(Array(titles.enumerated()), id: \.offset) { _, title in
        Text(title).font(.callout).foregroundStyle(Theme.soft).frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .padding(.horizontal, Space.l)
    .padding(.vertical, Space.s)
  }
}

/// Lays its views side by side in columns. Rows given the same columns line up, which a `Grid` can only do by making every row.
struct ServicesColumns: Layout {
  enum Width {
    case fixed(CGFloat)
    case share(CGFloat)
  }

  let widths: [Width]
  var spacing = Space.l

  init(_ widths: Width...) { self.widths = widths }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let proposed = proposal.width ?? Theme.pageWidth
    let total = proposed.isFinite ? proposed : Theme.pageWidth
    let heights = zip(subviews, columns(in: total)).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }
    return CGSize(width: total, height: heights.max() ?? 0)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var x = bounds.minX
    for (view, width) in zip(subviews, columns(in: bounds.width)) {
      view.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: width, height: nil))
      x += width + spacing
    }
  }

  private func columns(in total: CGFloat) -> [CGFloat] {
    var fixed = spacing * CGFloat(max(0, widths.count - 1)), shares: CGFloat = 0
    for width in widths {
      switch width {
      case .fixed(let points): fixed += points
      case .share(let part): shares += part
      }
    }
    let rest = max(0, total - fixed)
    return widths.map { width in
      switch width {
      case .fixed(let points): points
      case .share(let part): rest * part / shares
      }
    }
  }
}

/// Lays its views out like words: on one line while they fit, then on the next.
struct ServicesFlow: Layout {
  var spacing = Space.s

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let frames = frames(subviews, width: proposal.width ?? .infinity)
    return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for (view, frame) in zip(subviews, frames(subviews, width: bounds.width)) {
      view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
    }
  }

  private func frames(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
    var origin = CGPoint.zero, lineHeight: CGFloat = 0
    return subviews.map { view in
      let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
      if origin.x > 0 && origin.x + size.width > width {
        origin = CGPoint(x: 0, y: origin.y + lineHeight + spacing)
        lineHeight = 0
      }
      let frame = CGRect(origin: origin, size: size)
      origin.x += size.width + spacing
      lineHeight = max(lineHeight, size.height)
      return frame
    }
  }
}

extension String {
  var breakable: String {
    replacingOccurrences(of: #"([_/@])|(?=\.\w)"#, with: "$1\u{200B}", options: .regularExpression)
  }
}
