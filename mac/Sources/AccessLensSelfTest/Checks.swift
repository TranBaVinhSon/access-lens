import Foundation

final class Checks {
  private(set) var passed = 0
  private(set) var failed: [String] = []

  func check(_ name: String, _ ok: @autoclosure () -> Bool, _ detail: @autoclosure () -> String = "") {
    if ok() {
      passed += 1
      print("  ok    \(name)")
    } else {
      failed.append(name)
      let more = detail()
      print("  FAIL  \(name)\(more.isEmpty ? "" : "\n        \(more)")")
    }
  }

  func equal<T: Equatable>(_ name: String, _ got: T, _ want: T) {
    check(name, got == want, "got \(got)\n        want \(want)")
  }

  func section(_ title: String) { print("\n\(title)") }

  func finish() -> Never {
    print("\n\(passed) of \(passed + failed.count) checks passed")
    exit(failed.isEmpty ? 0 : 1)
  }
}

let systemToolsOnly = ["PATH": "/usr/bin:/bin"]
