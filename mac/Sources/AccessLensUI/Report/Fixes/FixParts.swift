import AccessLensCore
import SwiftUI

struct FixIcon: View {
  @Environment(AppModel.self) private var model
  let finding: Finding
  var size: CGFloat = 40

  var body: some View {
    let symbol = Theme.findingSymbol(finding.icon), color = Theme.severity(finding.severity)
    if let service = model.report?.fixService(finding) {
      AvatarView(service, size: size)
        .overlay(alignment: .bottomTrailing) {
          Image(systemName: symbol)
            .font(.system(size: size * 0.24, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size * 0.5, height: size * 0.5)
            .background(Theme.card, in: Circle())
            .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
            .offset(x: size * 0.16, y: size * 0.16)
        }
        .accessibilityHidden(true)
    } else {
      Image(systemName: symbol)
        .font(.system(size: size * 0.42, weight: .medium))
        .foregroundStyle(color)
        .frame(width: size, height: size)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .accessibilityHidden(true)
    }
  }
}

struct FixCode: View {
  let text: String

  var body: some View {
    Text(text)
      .font(.callout.monospaced())
      .foregroundStyle(Theme.ink)
      .fixedSize(horizontal: false, vertical: true)
      .textSelection(.enabled)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, Space.m)
      .padding(.vertical, Space.s)
      .background(Theme.background, in: RoundedRectangle(cornerRadius: Theme.smallCorner, style: .continuous))
  }
}

struct FixInstruction: View {
  private let text: String
  init(_ text: String) { self.text = text }

  var body: some View {
    Text(text).font(.callout).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
  }
}

struct FixRemark: View {
  let text: String
  let symbol: String
  let color: Color

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
      Image(systemName: symbol).foregroundStyle(color)
      FixInstruction(text)
    }
    .font(.callout)
  }
}

private struct TickStyle: ToggleStyle {
  @Environment(\.isEnabled) private var isEnabled
  let busy: Bool

  func makeBody(configuration: Configuration) -> some View {
    let box = RoundedRectangle(cornerRadius: 5, style: .continuous)
    Button { configuration.isOn.toggle() } label: {
      HStack(spacing: 6) {
        if busy {
          ProgressView().controlSize(.small).frame(width: 18, height: 18)
        } else {
          box.fill(configuration.isOn ? Theme.accent : Theme.card)
            .overlay(box.strokeBorder(configuration.isOn ? Theme.accent : Theme.soft.opacity(0.7), lineWidth: 1.5))
            .overlay {
              if configuration.isOn { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.onAccent) }
            }
            .frame(width: 18, height: 18)
        }
        configuration.label.font(.callout.weight(.medium)).foregroundStyle(Theme.ink)
      }
      .opacity(isEnabled || busy ? 1 : 0.45)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .fixedSize()
    .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
  }
}

struct FixTick: View {
  @Environment(AppModel.self) private var model
  let isOn: Bool
  let busy: Bool
  let record: (Bool) -> Void

  var body: some View {
    Toggle(model.l.done, isOn: Binding(get: { isOn }, set: { record($0) }))
      .toggleStyle(TickStyle(busy: busy))
      .disabled(busy || model.busyFix != nil)
  }
}

struct FixDoneTick: View {
  @Environment(AppModel.self) private var model
  @State private var isAsking = false
  let finding: Finding
  let record: (Bool) async -> Void

  var body: some View {
    let w = model.l.fixes
    FixTick(isOn: model.isDone(finding), busy: model.busyFix == finding.id) { done in
      if !done && finding.action != nil && model.canRunFixes { isAsking = true } else { Task { await record(done) } }
    }
    .confirmationDialog(w.takeBackTitle, isPresented: $isAsking) {
      Button(w.takeBack) { Task { await record(false) } }
      Button(w.cancel, role: .cancel) {}
    } message: {
      if let action = finding.action { Text(w.takeBackNote(action.kind)) }
    }
  }
}

struct FixWay<Content: View>: View {
  private let title: String
  private let symbol: String
  private let content: Content

  init(_ title: String, symbol: String, @ViewBuilder content: () -> Content) {
    self.title = title
    self.symbol = symbol
    self.content = content()
  }

  var body: some View {
    Card {
      VStack(alignment: .leading, spacing: Space.m) {
        HStack(spacing: Space.s) {
          Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: 20)
          Text(title).foregroundStyle(Theme.ink)
        }
        .font(.headline)
        .accessibilityAddTraits(.isHeader)
        content
      }
    }
  }
}

struct FixAgentWay: View {
  @Environment(AppModel.self) private var model
  let title: String
  let note: String
  let request: String

  var body: some View {
    FixWay(title, symbol: "sparkles") {
      Note(note)
      CopyButton(model.l.fixes.copyRequest, text: model.agentRequest(request))
    }
  }
}

struct FixSteps: View {
  let steps: [String]

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s) {
      ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
          Text("\(index + 1)")
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.soft)
            .frame(width: 20, height: 20)
            .background(Theme.faint, in: Circle())
          FixInstruction(step)
        }
        .accessibilityElement(children: .combine)
      }
    }
  }
}

/// Lays labels side by side and starts a new line when they run out of room.
struct FixFlow: Layout {
  var spacing: CGFloat = 6

  private func frames(_ width: CGFloat, _ subviews: Subviews) -> [CGRect] {
    var frames: [CGRect] = [], x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0
    for view in subviews {
      let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
      if x > 0 && x + size.width > width {
        (x, y) = (0, y + lineHeight + spacing)
        lineHeight = 0
      }
      frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
      x += size.width + spacing
      lineHeight = max(lineHeight, size.height)
    }
    return frames
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let frames = frames(proposal.width ?? .infinity, subviews)
    return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for (view, frame) in zip(subviews, frames(bounds.width, subviews)) {
      view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
    }
  }
}

struct FixGoneSheet: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    SheetFrame(model.l.fixes.offTheMap) { EmptyView() } content: { EmptyView() }
  }
}

extension AppModel {
  /// Takes the message that the window would show as an alert. Over a sheet that alert waits behind it, so the sheet shows it itself.
  func takeNotice() -> String? {
    defer { notice = nil }
    return notice
  }

  func planText(for finding: Finding) async -> Result<String, FixFailure> {
    guard actsOutside else {
      let english = L(.en)
      let does = finding.action.map { english.fixes.willDo($0.kind, path: $0.path) } ?? ""
      return .success("Fix:    \(finding.title.en)  [\(finding.id)]\nWhy:    \(finding.why.en)\nDoes:   \(does)")
    }
    return await plan(for: finding).map(FixPlanText.forReader)
  }
}
