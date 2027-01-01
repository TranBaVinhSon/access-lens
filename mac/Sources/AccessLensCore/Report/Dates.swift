import Foundation

public struct MapDate: Sendable, Comparable, Hashable {
  public let instant: Date
  public let isDay: Bool

  public init?(_ text: String?) {
    guard let text, !text.isEmpty else { return nil }
    if text.utf8.count == 10 {
      let parts = text.split(separator: "-").compactMap { Int($0) }
      guard parts.count == 3,
        let date = MapDate.utc.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
      else { return nil }
      instant = date
      isDay = true
      return
    }
    guard let date = (try? Date(text, strategy: .iso8601))
      ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    else { return nil }
    instant = date
    isDay = false
  }

  public static func < (a: MapDate, b: MapDate) -> Bool { a.instant < b.instant }

  static let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
  }()

  private func style(_ lang: Lang, zone: TimeZone) -> Date.FormatStyle {
    Date.FormatStyle(locale: lang.locale, calendar: Calendar(identifier: .gregorian), timeZone: isDay ? MapDate.utc.timeZone : zone)
  }

  /// "Dec 29, 2026" or "2026年12月29日".
  public func day(_ lang: Lang, zone: TimeZone = .current) -> String {
    instant.formatted(style(lang, zone: zone).year().month(.abbreviated).day())
  }

  /// "Dec 29" or "12月29日".
  public func short(_ lang: Lang, zone: TimeZone = .current) -> String {
    instant.formatted(style(lang, zone: zone).month(.abbreviated).day())
  }

  /// "Dec 2026" or "2026年12月".
  public func monthYear(_ lang: Lang, zone: TimeZone = .current) -> String {
    instant.formatted(style(lang, zone: zone).year().month(.abbreviated))
  }
}

public struct ReportClock: Sendable {
  public let generated: MapDate?
  public var zone: TimeZone = .current

  public init(generated: String, zone: TimeZone = .current) {
    self.generated = MapDate(generated)
    self.zone = zone
  }

  public func daysAgo(_ text: String?) -> Int? {
    guard let then = MapDate(text), let generated else { return nil }
    return max(0, Int((generated.instant.timeIntervalSince(then.instant) / 86_400).rounded()))
  }

  public func day(_ text: String?, _ l: L) -> String { MapDate(text)?.day(l.lang, zone: zone) ?? "" }

  public func day(_ moment: Date, _ l: L) -> String {
    moment.formatted(
      Date.FormatStyle(locale: l.lang.locale, calendar: Calendar(identifier: .gregorian), timeZone: zone).year().month(.abbreviated).day())
  }
  public func short(_ text: String?, _ l: L) -> String { MapDate(text)?.short(l.lang, zone: zone) ?? "" }

  /// "Today", "12 days ago", "5 months ago", "Dec 2024", or "No record".
  public func relative(_ text: String?, _ l: L) -> String {
    guard let date = MapDate(text), let n = daysAgo(text) else { return l.noRecord }
    if n < 2 { return l.pick("Today", "今日") }
    if n < 60 { return l.pick("\(n) days ago", "\(n)日前") }
    if n < 700 {
      let months = Int((Double(n) / 30.4).rounded())
      return l.pick("\(months) months ago", "\(months)か月前")
    }
    return date.monthYear(l.lang, zone: zone)
  }
}
