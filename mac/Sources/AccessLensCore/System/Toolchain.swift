import Foundation

public struct AgentInstall: Sendable, Equatable, Identifiable {
  public var kind: AgentKind
  public var path: URL
  public var version: String?
  public var id: AgentKind { kind }

  public init(kind: AgentKind, path: URL, version: String? = nil) {
    self.kind = kind
    self.path = path
    self.version = version
  }
}

public struct PythonInstall: Sendable, Equatable {
  public var path: URL
  public var version: [Int]

  public init(path: URL, version: [Int]) {
    self.path = path
    self.version = version
  }

  static let minimumVersion = [3, 9]
  static var minimumVersionText: String { minimumVersion.map(String.init).joined(separator: ".") }

  public var isSupported: Bool { version.lexicographicallyPrecedes(PythonInstall.minimumVersion) == false }
  public var versionText: String { version.map(String.init).joined(separator: ".") }
}

public struct Toolchain: Sendable {
  public var searchPath: [String]
  public var python: PythonInstall?
  public var agents: [AgentInstall]

  public init(searchPath: [String], python: PythonInstall?, agents: [AgentInstall]) {
    self.searchPath = searchPath
    self.python = python
    self.agents = agents
  }

  public func agent(_ kind: AgentKind) -> AgentInstall? { agents.first { $0.kind == kind } }

  public static func discover(_ environment: AppEnvironment) async -> Toolchain {
    let searchPath = await resolveSearchPath(environment)
    let variables = environment.childVariables(searchPath: searchPath)

    var agents: [AgentInstall] = []
    for kind in AgentKind.allCases {
      guard let path = find(kind.executable, in: searchPath) else { continue }
      let result = await ProcessRunner.run(
        ProcessSpec(executable: path, arguments: ["--version"], environment: variables), timeout: .seconds(15))
      let version = result.output.split(whereSeparator: \.isNewline).first.map(String.init)
      agents.append(AgentInstall(kind: kind, path: path, version: result.exitCode == 0 ? version : nil))
    }
    return Toolchain(searchPath: searchPath, python: await findPython(in: searchPath, variables), agents: agents)
  }

  /// An app opened from Finder gets a bare PATH, so the login shell is asked for the real one.
  static func resolveSearchPath(_ environment: AppEnvironment) async -> [String] {
    // An entry that is not a full path would be looked up in whatever folder the app happens to start in.
    let inherited = (environment.variables["PATH"] ?? "/usr/bin:/bin").split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
    if environment.isTestHome { return inherited }

    var entries: [String] = []
    let shell = environment.variables["SHELL"].flatMap { $0.isEmpty ? nil : $0 } ?? "/bin/zsh"
    let result = await ProcessRunner.run(
      ProcessSpec(
        executable: URL(fileURLWithPath: shell),
        arguments: ["-ilc", "printf '\\n__AL_PATH__%s__AL_END__\\n' \"$PATH\""],
        environment: environment.variables),
      timeout: .seconds(8))
    if let start = result.output.range(of: "__AL_PATH__"),
      let end = result.output.range(of: "__AL_END__", range: start.upperBound..<result.output.endIndex)
    {
      entries = result.output[start.upperBound..<end.lowerBound].split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
    }
    let home = environment.home.path
    let usual = ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.claude/local", "\(home)/.npm-global/bin", "\(home)/.bun/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
    for entry in inherited + usual where !entries.contains(entry) { entries.append(entry) }
    return entries
  }

  public static func find(_ name: String, in searchPath: [String]) -> URL? {
    searchPath.lazy
      .map { URL(fileURLWithPath: $0).appendingPathComponent(name) }
      .first { FileManager.default.isExecutableFile(atPath: $0.path) }
  }

  private static func findPython(in searchPath: [String], _ variables: [String: String]) async -> PythonInstall? {
    let fm = FileManager.default
    for entry in searchPath {
      let path = URL(fileURLWithPath: entry).appendingPathComponent("python3")
      guard fm.isExecutableFile(atPath: path.path) else { continue }
      // Without developer tools, Apple's /usr/bin/python3 only opens an install dialog. Do not start it.
      if path.path == "/usr/bin/python3" && !hasDeveloperTools { continue }
      let result = await ProcessRunner.run(
        ProcessSpec(
          executable: path, arguments: ["-c", "import sys; print('.'.join(map(str, sys.version_info[:3])))"],
          environment: variables),
        timeout: .seconds(15))
      let version = result.output.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".").compactMap { Int($0) }
      guard result.exitCode == 0, version.count == 3 else { continue }
      let install = PythonInstall(path: path, version: version)
      if install.isSupported { return install }
    }
    return nil
  }

  private static var hasDeveloperTools: Bool {
    let fm = FileManager.default
    return fm.fileExists(atPath: "/Library/Developer/CommandLineTools/usr/bin/python3")
      || fm.fileExists(atPath: "/Applications/Xcode.app/Contents/Developer/usr/bin/python3")
  }
}
