import Foundation

public struct ProcessSpec: Sendable {
  public var executable: URL
  public var arguments: [String]
  public var environment: [String: String]
  public var directory: URL?

  public init(executable: URL, arguments: [String] = [], environment: [String: String], directory: URL? = nil) {
    self.executable = executable
    self.arguments = arguments
    self.environment = environment
    self.directory = directory
  }
}

public struct ProcessResult: Sendable {
  public var exitCode: Int32
  public var output: String
  public var errors: String
  public var cancelled: Bool
  public var launchFailure: String?

  public var succeeded: Bool { exitCode == 0 && launchFailure == nil && !cancelled }
}

public enum ProcessRunner {
  private final class Collector: @unchecked Sendable {
    private let lock = NSLock()
    private var pending = Data()
    private var tail = Data()
    private let keep: Int
    private let onLine: (@Sendable (String) -> Void)?

    init(keep: Int, onLine: (@Sendable (String) -> Void)?) {
      self.keep = keep
      self.onLine = onLine
    }

    func feed(_ data: Data) {
      var lines: [String] = []
      lock.lock()
      tail.append(data)
      if tail.count > keep { tail.removeFirst(tail.count - keep) }
      pending.append(data)
      while let newline = pending.firstIndex(of: 0x0A) {
        lines.append(String(decoding: pending[pending.startIndex..<newline], as: UTF8.self))
        pending.removeSubrange(pending.startIndex...newline)
      }
      lock.unlock()
      lines.forEach { onLine?($0) }
    }

    func finish() -> String {
      lock.lock()
      let rest = pending
      pending = Data()
      let text = String(decoding: tail, as: UTF8.self)
      lock.unlock()
      if !rest.isEmpty { onLine?(String(decoding: rest, as: UTF8.self)) }
      return text
    }
  }

  private final class Gate: @unchecked Sendable {
    private let lock = NSLock()
    private var open = true
    private let group: DispatchGroup

    init(_ group: DispatchGroup) {
      self.group = group
      group.enter()
    }

    func leave() {
      lock.lock()
      let wasOpen = open
      open = false
      lock.unlock()
      if wasOpen { group.leave() }
    }
  }

  private final class Handle: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private(set) var cancelled = false

    func attach(_ process: Process) {
      lock.lock()
      self.process = process
      let stop = cancelled
      lock.unlock()
      if stop { halt(process) }
    }

    func cancel() {
      lock.lock()
      cancelled = true
      let process = self.process
      lock.unlock()
      if let process { halt(process) }
    }

    var wasCancelled: Bool {
      lock.lock()
      defer { lock.unlock() }
      return cancelled
    }

    private func halt(_ process: Process) {
      guard process.isRunning else { return }
      process.interrupt()
      DispatchQueue.global().asyncAfter(deadline: .now() + 4) {
        guard process.isRunning else { return }
        process.terminate()
        DispatchQueue.global().asyncAfter(deadline: .now() + 3) {
          if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
      }
    }
  }

  public static func run(
    _ spec: ProcessSpec, keep: Int = 64_000, onLine: (@Sendable (String) -> Void)? = nil
  ) async -> ProcessResult {
    let handle = Handle()
    return await withTaskCancellationHandler {
      await withCheckedContinuation { (continuation: CheckedContinuation<ProcessResult, Never>) in
        let process = Process()
        process.executableURL = spec.executable
        process.arguments = spec.arguments
        process.environment = spec.environment
        process.currentDirectoryURL = spec.directory
        process.standardInput = FileHandle.nullDevice
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        let stdout = Collector(keep: keep, onLine: onLine)
        let stderr = Collector(keep: 8_000, onLine: nil)

        let group = DispatchGroup()
        let readers = [(out, stdout), (err, stderr)].map { pipe, collector in
          let gate = Gate(group)
          pipe.fileHandleForReading.readabilityHandler = { reader in
            let data = reader.availableData
            if data.isEmpty {
              reader.readabilityHandler = nil
              gate.leave()
            } else {
              collector.feed(data)
            }
          }
          return (pipe.fileHandleForReading, gate)
        }
        group.enter()
        process.terminationHandler = { _ in
          group.leave()
          // A program the child left behind can hold the pipe open, so the end is not waited for long.
          DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
            for (reader, gate) in readers {
              reader.readabilityHandler = nil
              gate.leave()
            }
          }
        }

        do {
          try process.run()
        } catch {
          out.fileHandleForReading.readabilityHandler = nil
          err.fileHandleForReading.readabilityHandler = nil
          for (_, gate) in readers { gate.leave() }
          group.leave()
          continuation.resume(
            returning: ProcessResult(
              exitCode: -1, output: "", errors: "", cancelled: false, launchFailure: error.localizedDescription))
          return
        }
        handle.attach(process)
        try? out.fileHandleForWriting.close()
        try? err.fileHandleForWriting.close()

        group.notify(queue: .global()) {
          continuation.resume(
            returning: ProcessResult(
              exitCode: process.terminationStatus, output: stdout.finish(), errors: stderr.finish(),
              cancelled: handle.wasCancelled, launchFailure: nil))
        }
      }
    } onCancel: {
      handle.cancel()
    }
  }

  public static func run(_ spec: ProcessSpec, timeout: Duration) async -> ProcessResult {
    await withTaskGroup(of: ProcessResult?.self) { group in
      group.addTask { await run(spec) }
      group.addTask {
        try? await Task.sleep(for: timeout)
        return nil
      }
      let first = await group.next() ?? nil
      group.cancelAll()
      if let first { return first }
      let late = await group.next() ?? nil
      return late ?? ProcessResult(exitCode: -1, output: "", errors: "", cancelled: true, launchFailure: nil)
    }
  }
}
