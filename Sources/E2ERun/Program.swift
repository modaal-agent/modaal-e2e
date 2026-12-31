// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation

/// Why a run cannot start, or cannot go on.
public struct Refusal: Error, CustomStringConvertible {
  public let text: String
  public init(_ text: String) { self.text = text }
  public var description: String { text }

  /// The user stopped the run.
  static let stopped = Refusal("stopped")
}

/// A program that the command starts.
final class Program {
  let pid: pid_t
  private var status: Int32?

  /// Starts it in a process group of its own. A Ctrl-C in the terminal then reaches the command alone, which ends its programs in
  /// the right order: the runner has to clear the store before its `xcodebuild` ends.
  init(_ path: String, _ arguments: [String], output: Int32, errors: Int32? = nil) throws {
    var actions: posix_spawn_file_actions_t?, attributes: posix_spawnattr_t?
    posix_spawn_file_actions_init(&actions)
    posix_spawnattr_init(&attributes)
    defer {
      posix_spawn_file_actions_destroy(&actions)
      posix_spawnattr_destroy(&attributes)
    }
    posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
    posix_spawn_file_actions_adddup2(&actions, output, 1)
    posix_spawn_file_actions_adddup2(&actions, errors ?? output, 2)
    posix_spawnattr_setpgroup(&attributes, 0)
    // A caller that blocks or ignores a signal hands this on, and the program could then not be ended.
    var signals = sigset_t(), none = sigset_t()
    sigfillset(&signals)
    [SIGKILL, SIGSTOP].forEach { sigdelset(&signals, $0) }
    sigemptyset(&none)
    posix_spawnattr_setsigdefault(&attributes, &signals)
    posix_spawnattr_setsigmask(&attributes, &none)
    let flags = POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_CLOEXEC_DEFAULT
    posix_spawnattr_setflags(&attributes, Int16(flags))

    var words = ([path] + arguments).map { strdup($0) } + [nil]
    defer { words.forEach { free($0) } }
    var pid: pid_t = 0
    let failure = posix_spawn(&pid, path, &actions, &attributes, &words, environ)
    if failure != 0 { throw Refusal("cannot start \(path): \(String(cString: strerror(failure)))") }
    self.pid = pid
  }

  var hasEnded: Bool {
    if status == nil {
      var found: Int32 = 0
      if waitpid(pid, &found, WNOHANG) != 0 { status = found }
    }
    return status != nil
  }

  /// Whether it ended in time.
  @discardableResult func wait(_ seconds: Double = .infinity) -> Bool {
    let began = ContinuousClock.now
    while !hasEnded {
      if began.passed > seconds { return false }
      usleep(20_000)
    }
    return true
  }

  /// The same, for a wait that ends when the user stops the run: the program is ended then.
  func wait(_ seconds: Double = .infinity, _ isStopped: () -> Bool) throws -> Bool {
    let began = ContinuousClock.now
    while !wait(0.1) {
      if isStopped() {
        end()
        throw Refusal.stopped
      }
      if began.passed > seconds { return false }
    }
    return true
  }

  /// Asks it to end, and ends it when it does not.
  func end(_ seconds: Double = 10) {
    for signal in [SIGTERM, SIGKILL] where !hasEnded {
      kill(pid, signal)
      wait(seconds)
    }
  }

  struct Answer {
    /// Its exit status, or minus the signal that ended it.
    let status: Int32
    var isDone: Bool { status == 0 }
    let text: String
    /// What it said was wrong.
    let error: String
  }

  /// Runs a program to its end. One that does not come to it in `limit` seconds is ended, or when `isStopped` says that the user
  /// stops the run. `name` stands for it in a refusal.
  static func call(
    _ path: String, _ arguments: [String], limit: Double = 120, called name: String? = nil, isStopped: () -> Bool = { false }
  ) throws -> Answer {
    let output = try scratch(), errors = try scratch()
    defer { [output, errors].forEach { close($0) } }
    let program = try Program(path, arguments, output: output, errors: errors)
    guard try program.wait(limit, isStopped) else {
      program.end()
      throw Refusal("\(name ?? "\(URL(filePath: path).lastPathComponent) \(arguments.first ?? "")") was not done after \(limit.plain) s")
    }
    let status = program.status ?? 0
    return Answer(
      status: status & 0x7f == 0 ? status >> 8 & 0xff : -(status & 0x7f), text: text(output),
      error: text(errors).trimmingCharacters(in: .whitespacesAndNewlines))
  }

  /// A file without a name: unlike a pipe it takes any amount while nobody reads.
  private static func scratch() throws -> Int32 {
    let path = FileManager.default.temporaryDirectory.appending(path: "e2e-\(UUID().uuidString)").path
    let file = open(path, O_RDWR | O_CREAT | O_EXCL, 0o600)
    if file < 0 { throw Refusal("cannot write \(path): \(String(cString: strerror(errno)))") }
    unlink(path)
    return file
  }

  private static func text(_ file: Int32) -> String {
    lseek(file, 0, SEEK_SET)
    return String(decoding: FileHandle(fileDescriptor: file).readDataToEndOfFile(), as: UTF8.self)
  }

  /// Whether a process runs. One that has ended stays in the system's list until its parent has taken note of it: an app until the
  /// simulator has, on a busy Mac a second later. `kill(pid, 0)` finds it there.
  static func isAlive(_ pid: pid_t) -> Bool {
    var process = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride, name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    guard sysctl(&name, UInt32(name.count), &process, &size, nil, 0) == 0, size > 0 else { return false }
    return Int32(process.kp_proc.p_stat) != SZOMB && process.kp_proc.p_flag & P_WEXIT == 0
  }
}

extension ContinuousClock.Instant {
  /// Seconds since then.
  var passed: Double {
    let duration = duration(to: .now).components
    return Double(duration.seconds) + Double(duration.attoseconds) / 1e18
  }
}
