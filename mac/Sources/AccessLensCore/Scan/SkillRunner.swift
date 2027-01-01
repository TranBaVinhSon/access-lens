import CryptoKit
import Foundation

public enum SkillError: Error, CustomStringConvertible, Equatable {
  case skillMissing
  case pythonMissing
  case installFailed(String)
  case selfTestFailed(String)

  public var description: String {
    switch self {
    case .skillMissing: "The scanner that ships with the app is missing."
    case .pythonMissing: "Python \(PythonInstall.minimumVersionText) or newer was not found."
    case .installFailed(let why): "The scanner could not be set up: \(why)"
    case .selfTestFailed(let tail): "The scanner failed its own check, so nothing was scanned.\n\(tail)"
    }
  }
}

public struct SkillRunner: Sendable {
  public let environment: AppEnvironment
  public let toolchain: Toolchain

  public init(environment: AppEnvironment, toolchain: Toolchain) {
    self.environment = environment
    self.toolchain = toolchain
  }

  /// The file in the working copy that starts the Python the app checked. Every planned command begins with it.
  public static let launcher = "python3"

  public var variables: [String: String] { environment.childVariables(searchPath: toolchain.searchPath) }

  private var variablesWithoutFolderOverrides: [String: String] {
    variables.filter { !["ACCESS_LENS_HOME", "ACCESS_LENS_OUT"].contains($0.key) }
  }

  public func script(_ name: String, _ arguments: [String] = [], timeout: Duration = .seconds(600)) async -> ProcessResult {
    guard let python = toolchain.python else {
      return ProcessResult(exitCode: -1, output: "", errors: "", cancelled: false, launchFailure: SkillError.pythonMissing.description)
    }
    return await ProcessRunner.run(
      ProcessSpec(executable: python.path, arguments: ["scripts/\(name)"] + arguments, environment: variables, directory: environment.skill),
      timeout: timeout)
  }

  /// Replaces the working copy with the shipped skill and returns the digest of what it now holds.
  ///
  /// The copy is rebuilt every time, never checked and kept. An agent that may write to that folder can leave a file,
  /// a link or a compiled module there, and the next `fix.py` would run it with the person's full rights.
  @discardableResult
  public func install() throws -> String {
    guard let source = environment.bundledSkill else { throw SkillError.skillMissing }
    let fm = FileManager.default
    do {
      try fm.createDirectory(at: environment.support, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      let fresh = environment.support.appendingPathComponent("skill.new", isDirectory: true)
      try? fm.removeItem(at: fresh)
      for file in try SkillRunner.files(in: source) {
        let target = fresh.appendingPathComponent(file)
        try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: source.appendingPathComponent(file), to: target)
      }
      if let python = toolchain.python {
        let quoted = "'" + python.path.path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let launcher = fresh.appendingPathComponent(SkillRunner.launcher)
        try Data("#!/bin/sh\nexec \(quoted) \"$@\"\n".utf8).write(to: launcher)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: launcher.path)
      }
      try? fm.removeItem(at: environment.skill)
      try fm.moveItem(at: fresh, to: environment.skill)
      return try SkillRunner.digest(of: environment.skill)
    } catch let error as SkillError {
      throw error
    } catch {
      throw SkillError.installFailed(error.localizedDescription)
    }
  }

  public func selfTestIfNeeded(digest: String) async throws {
    let marker = environment.support.appendingPathComponent("selftest-passed")
    if (try? String(contentsOf: marker, encoding: .utf8)) == digest { return }
    guard let python = toolchain.python else { throw SkillError.pythonMissing }
    let result = await ProcessRunner.run(
      ProcessSpec(executable: python.path, arguments: ["scripts/selftest.py"], environment: variablesWithoutFolderOverrides, directory: environment.skill),
      timeout: .seconds(600))
    guard result.succeeded else {
      let tail = (result.output + result.errors).split(whereSeparator: \.isNewline).suffix(6).joined(separator: "\n")
      throw SkillError.selfTestFailed(result.launchFailure ?? tail)
    }
    try? digest.write(to: marker, atomically: true, encoding: .utf8)
  }

  static func files(in folder: URL) throws -> [String] {
    let root = folder.resolvingSymlinksInPath().path
    guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
    var out: [String] = []
    for case let url as URL in walker {
      let path = url.resolvingSymlinksInPath().path
      guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true, path.hasPrefix(root + "/") else { continue }
      let relative = String(path.dropFirst(root.count + 1))
      if relative.contains("__pycache__") || relative.hasSuffix(".pyc") || relative.hasSuffix(".DS_Store") { continue }
      // The launcher is the app's own file, so the digest stays that of the shipped skill.
      if relative == launcher { continue }
      out.append(relative)
    }
    return out.sorted()
  }

  public static func digest(of folder: URL) throws -> String {
    var hash = SHA256()
    for file in try files(in: folder) {
      hash.update(data: Data(file.utf8))
      hash.update(data: try Data(contentsOf: folder.appendingPathComponent(file)))
    }
    return hash.finalize().map { String(format: "%02x", $0) }.joined()
  }
}
