import Foundation

public struct AppEnvironment: Sendable {
  public var home: URL
  public var inventory: URL
  public var support: URL
  /// The skill as shipped inside the app. Never run from here, so the signed app is never written to.
  public var bundledSkill: URL?
  public var sampleMap: URL?
  public var isTestHome: Bool
  public var variables: [String: String]

  public init(
    home: URL, inventory: URL, support: URL, bundledSkill: URL?, sampleMap: URL?, isTestHome: Bool, variables: [String: String]
  ) {
    self.home = home
    self.inventory = inventory
    self.support = support
    self.bundledSkill = bundledSkill
    self.sampleMap = sampleMap
    self.isTestHome = isTestHome
    self.variables = variables
  }

  public var skill: URL { support.appendingPathComponent("skill", isDirectory: true) }
  public var map: URL { inventory.appendingPathComponent("map.json") }
  public var scanRecord: URL { inventory.appendingPathComponent("mac-app.json") }

  public static func live(
    bundle: Bundle = .main, variables: [String: String] = ProcessInfo.processInfo.environment
  ) -> AppEnvironment {
    let fakeHome = variables["ACCESS_LENS_HOME"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
    let home = fakeHome ?? FileManager.default.homeDirectoryForCurrentUser
    let inventory = variables["ACCESS_LENS_OUT"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
      ?? home.appendingPathComponent(".access-lens", isDirectory: true)
    return AppEnvironment(
      home: home,
      inventory: inventory,
      support: home.appendingPathComponent("Library/Application Support/Access Lens", isDirectory: true),
      bundledSkill: locate("access-lens", marker: "SKILL.md", in: bundle, override: variables["ACCESS_LENS_SKILL"]),
      sampleMap: locate("sample-map.json", marker: nil, in: bundle, override: nil),
      isTestHome: fakeHome != nil,
      variables: variables)
  }

  private static func locate(_ name: String, marker: String?, in bundle: Bundle, override: String?) -> URL? {
    let fm = FileManager.default
    func valid(_ url: URL) -> Bool {
      fm.fileExists(atPath: (marker.map { url.appendingPathComponent($0) } ?? url).path)
    }
    if let override, !override.isEmpty {
      let url = URL(fileURLWithPath: override)
      if valid(url) { return url }
    }
    if let packaged = bundle.resourceURL?.appendingPathComponent(name), bundle.bundleURL.pathExtension == "app", valid(packaged) {
      return packaged
    }
    var folder = (bundle.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])).resolvingSymlinksInPath()
    for _ in 0..<8 {
      folder.deleteLastPathComponent()
      for candidate in [folder.appendingPathComponent(name), folder.appendingPathComponent("mac/Resources/\(name)"), folder.appendingPathComponent("Resources/\(name)")]
      where valid(candidate) {
        return candidate
      }
    }
    return nil
  }

  public func childVariables(searchPath: [String]) -> [String: String] {
    var out = variables
    out["PATH"] = searchPath.joined(separator: ":")
    out["ACCESS_LENS_OUT"] = inventory.path
    out["PYTHONDONTWRITEBYTECODE"] = "1"
    return out
  }
}
