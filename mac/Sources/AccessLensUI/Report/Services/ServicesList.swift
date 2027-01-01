import AccessLensCore
import SwiftUI

struct ServiceSearch {
  var bucket: UseBucket?
  var text = ""
  var order = ServiceOrder.recommended
}

struct ServicesList: View {
  @Environment(AppModel.self) private var model
  let report: Report
  let compact: Bool
  @Binding var search: ServiceSearch

  var body: some View {
    let l = model.l
    let query = ServiceQuery(verdict: model.servicesFilter, bucket: search.bucket, text: search.text, order: search.order)
    let found = report.services(matching: query, l)
    LastUseCard(report: report, chosen: $search.bucket)
    VStack(alignment: .leading, spacing: Space.m) {
      ServiceFilters(report: report, search: $search)
      if found.isEmpty {
        Card { Note(l.services.nothingMatches) }
      } else {
        ServicesTable(found) {
          ServicesTableHeader(titles: [l.services.serviceColumn, l.lastUsed, l.services.whatToDo], columns: ServiceRow.columns(compact))
        } row: { service in
          ServiceRow(service: service, report: report, compact: compact)
        }
      }
    }
  }
}

private struct LastUseCard: View {
  @Environment(AppModel.self) private var model
  let report: Report
  @Binding var chosen: UseBucket?

  var body: some View {
    let words = model.l.services
    Card {
      VStack(alignment: .leading, spacing: Space.m) {
        Text(words.whenTitle).font(.headline).foregroundStyle(Theme.ink)
        HStack(alignment: .top, spacing: Space.xl) {
          VStack(spacing: 0) {
            ForEach(report.useCounts) { bar($0, words) }
          }
          .padding(.horizontal, -Space.s)
          Note(words.whenNote(historyRead: report.map.stats.history)).padding(.top, 4).frame(maxWidth: .infinity, alignment: .leading)
        }
      }
    }
  }

  private func bar(_ use: UseCount, _ words: ServicesWords) -> some View {
    let isChosen = chosen == use.bucket
    return Button { chosen = isChosen ? nil : use.bucket } label: {
      HStack(spacing: Space.s) {
        Text(words.bucket(use.bucket)).fontWeight(isChosen ? .semibold : .regular).frame(width: 124, alignment: .leading)
        GeometryReader { space in
          if use.count > 0 {
            UnevenRoundedRectangle(bottomTrailingRadius: 3, topTrailingRadius: 3)
              .fill(use.bucket == .none ? Theme.keep : Theme.read)
              .frame(width: max(2, space.size.width * use.share))
          }
        }
        .frame(height: 12)
        Text("\(use.count)").fontWeight(.semibold).monospacedDigit().frame(width: 32, alignment: .trailing)
      }
      .font(.callout)
      .foregroundStyle(Theme.ink)
      .padding(.horizontal, Space.s)
      .padding(.vertical, 4)
      .background(isChosen ? Theme.accent.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel("\(words.bucket(use.bucket)): \(use.count)")
    .accessibilityAddTraits(isChosen ? .isSelected : [])
  }
}

private struct ServiceFilters: View {
  @Environment(AppModel.self) private var model
  let report: Report
  @Binding var search: ServiceSearch

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Space.l) {
        verdicts
        Spacer(minLength: 0)
        tools
      }
      VStack(alignment: .leading, spacing: Space.m) {
        ServicesFlow(spacing: 6) { verdictChips }
        tools
      }
    }
  }

  private var verdicts: some View {
    HStack(spacing: 6) { verdictChips }
  }

  @ViewBuilder private var verdictChips: some View {
    let l = model.l
    chip(l.services.all, nil)
    ForEach(report.serviceVerdicts, id: \.self) { chip(l.verdict($0), $0) }
  }

  private func chip(_ title: String, _ verdict: Verdict?) -> some View {
    let chosen = model.servicesFilter == verdict
    return Button { model.servicesFilter = verdict } label: {
      HStack(spacing: 6) {
        Text(title).fontWeight(.medium)
        Text("\(report.serviceCount(verdict))").fontWeight(.semibold).monospacedDigit().opacity(chosen ? 0.85 : 0.65)
      }
      .font(.callout)
      .foregroundStyle(chosen ? Theme.onAccent : Theme.ink)
      .padding(.horizontal, Space.m)
      .padding(.vertical, 5)
      .background(chosen ? Theme.accent : Theme.card, in: Capsule())
      .overlay(Capsule().strokeBorder(chosen ? .clear : Theme.line, lineWidth: 1))
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .fixedSize()
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }

  private var tools: some View {
    let words = model.l.services
    return HStack(spacing: Space.s) {
      SearchField(text: $search.text)
      Menu {
        Picker(words.orderLabel, selection: $search.order) {
          ForEach(ServiceOrder.allCases) { Text(words.order($0)).tag($0) }
        }
        .pickerStyle(.inline)
        .labelsHidden()
      } label: {
        HStack(spacing: 6) {
          Text(words.order(search.order))
          Image(systemName: "chevron.up.chevron.down").imageScale(.small).foregroundStyle(Theme.soft)
        }
      }
      .menuStyle(.button)
      .buttonStyle(.secondary)
      .menuIndicator(.hidden)
      .fixedSize()
      .help(words.orderLabel)
      .accessibilityLabel("\(words.orderLabel): \(words.order(search.order))")
    }
  }
}

private struct SearchField: View {
  @Environment(AppModel.self) private var model
  @FocusState private var focused: Bool
  @Binding var text: String

  var body: some View {
    let words = model.l.services
    let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
    HStack(spacing: 6) {
      Image(systemName: "magnifyingglass").foregroundStyle(Theme.soft)
      TextField(words.find, text: $text, prompt: Text(words.find).foregroundStyle(Theme.soft))
        .textFieldStyle(.plain)
        .foregroundStyle(Theme.ink)
        .focused($focused)
      if !text.isEmpty {
        Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.soft) }
          .buttonStyle(.plain)
          .help(words.clearSearch)
          .accessibilityLabel(words.clearSearch)
      }
    }
    .font(.callout)
    .padding(.horizontal, 9)
    .padding(.vertical, 5)
    .frame(width: 190)
    .background(Theme.card, in: shape)
    .overlay(shape.strokeBorder(focused ? Theme.accent : Theme.line, lineWidth: 1))
    .onTapGesture { focused = true }
  }
}
