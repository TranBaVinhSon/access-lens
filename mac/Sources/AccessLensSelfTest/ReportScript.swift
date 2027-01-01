import AccessLensCore
import Foundation
import JavaScriptCore

final class ReportScript {
  private let context: JSContext
  private(set) var problem: String?

  init?(report: URL, mapJSON: String) {
    guard let html = try? String(contentsOf: report, encoding: .utf8),
      let start = html.range(of: "\"use strict\";"),
      let end = html.range(of: "/* ---------- icons and letters", range: start.upperBound..<html.endIndex),
      let context = JSContext()
    else { return nil }
    self.context = context
    context.exceptionHandler = { [weak self] _, error in self?.problem = error?.toString() }
    let words = html[start.lowerBound..<end.lowerBound].replacingOccurrences(of: "/*DATA*/null", with: mapJSON)
    context.evaluateScript("var navigator={language:\"en\"},document={querySelector(){return null}};")
    context.evaluateScript(String(words))
    if problem != nil { return nil }
  }

  func value(_ expression: String, _ lang: Lang) -> Any? {
    problem = nil
    guard let text = context.evaluateScript("LANG=\"\(lang.rawValue)\";JSON.stringify(\(expression))")?.toString(),
      problem == nil, let data = text.data(using: .utf8)
    else { return nil }
    return try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
  }

  func word(_ key: String, _ arguments: [Any], _ lang: Lang) -> String? {
    guard let data = try? JSONSerialization.data(withJSONObject: arguments),
      let json = String(data: data, encoding: .utf8)
    else { return nil }
    return value("t(\"\(key)\",...\(json))", lang) as? String
  }
}

struct WordCase {
  let key: String
  let arguments: [Any]
  let swift: (L) -> String

  init(_ key: String, _ arguments: [Any] = [], _ swift: @escaping (L) -> String) {
    self.key = key
    self.arguments = arguments
    self.swift = swift
  }
}

let sharedWords: [WordCase] = [
  WordCase("level.full") { $0.level(.full) },
  WordCase("level.admin") { $0.level(.admin) },
  WordCase("level.write") { $0.level(.write) },
  WordCase("level.read") { $0.level(.read) },
  WordCase("level.identity") { $0.level(.identity) },
  WordCase("notChecked") { $0.notChecked },
  WordCase("signin") { $0.signsYouIn },
  WordCase("signsIn") { $0.signsYouIn },
  WordCase("keyHere") { $0.keyHere },
  WordCase("keyStored") { $0.keyStored },
  WordCase("readMail") { $0.readMail },
  WordCase("noRecord") { $0.noRecord },
  WordCase("alsoIn", ["~/.npmrc", 3]) { $0.alsoIn("~/.npmrc", 3) },
  WordCase("nMore", [4]) { $0.nMore(4) },
]
