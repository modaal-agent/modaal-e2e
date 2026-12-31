// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation

/// Runs tests on one simulator, one after the other, and keeps what they show.
public final class Run {
  public enum Subject {
    /// A built app, installed anew for each `fresh` test.
    case app(URL)
    /// The app with this bundle id, as it runs on the simulator.
    case running(String)
  }

  private let simulator: Simulator
  private let app: App
  private let isAttached: Bool
  private let out: URL
  private let lock: Lock
  private let session: Session
  private let scratch: URL
  /// How far an iPhone Duo is open when a test starts that does not say it.
  private let pose: Pose?
  private let isStopped: () -> Bool
  private let report: (Event) -> Void

  /// How the pictures are written.
  public enum Pictures: String {
    case png, jpeg

    var ending: String { self == .png ? "png" : "jpg" }
  }

  /// Without a `pose` an iPhone Duo is closed when a test starts, and stays as it is for an app that runs already. `isStopped` is asked 10
  /// times a second while the run waits.
  public init(
    _ subject: Subject, on simulator: Simulator, xcode: Xcode, out: URL, cache: URL, pictures: Pictures = .png, pose: Pose? = nil,
    control: Control? = nil, isStopped: @escaping () -> Bool, report: @escaping (Event) -> Void
  ) throws {
    let files = FileManager.default
    (self.simulator, self.out, self.pose, self.isStopped, self.report) = (simulator, out, pose, isStopped, report)
    simulator.isStopped = isStopped
    let lock = try Lock(simulator.lock, of: simulator.name, isStopped)
    self.lock = lock
    try Run.take(out)
    try files.createDirectory(at: cache, withIntermediateDirectories: true)

    var app: App, isAttached = false
    switch subject {
    case .app(let url):
      app = try App(url)
      // On the app's own volume, where a copy takes no time and no room.
      scratch = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
      // A build during the run does not change what the next test installs.
      let copy = scratch.appending(path: url.lastPathComponent)
      try files.copyItem(at: url, to: copy)
      app = App(app, at: copy)
    case .running(let bundle):
      guard let url = simulator.container(bundle) else { throw Refusal("\(bundle) is not installed on \(simulator.name)") }
      guard simulator.process(of: bundle) != nil else { throw Refusal("\(bundle) does not run on \(simulator.name)") }
      (app, isAttached) = (try App(url), true)
      scratch = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: cache, create: true)
    }
    (self.app, self.isAttached) = (app, isAttached)

    let scratch = scratch
    session = Session(app, on: simulator, isAttached: isAttached, control: control, pictures: pictures.ending, isStopped: isStopped) {
      let build = try RunnerBuild(xcode, cache: cache, udid: simulator.udid, isStopped: isStopped) { report(.building) }
      let began = ContinuousClock.now
      let log = open(out.appending(path: "runner.log").path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
      defer { close(log) }
      let runner = try Runner(isStopped: isStopped) { line in
        let program = try build.start(on: simulator.udid, for: app, line: line, log: log, scratch: scratch)
        lock.note(program.pid)
        return program
      }
      report(.ready(simulator.place(pose ?? (isAttached ? runner.pose : .closed)), seconds: began.passed.rounded(to: 1)))
      return runner
    }
  }

  /// A run replaces the folders of its tests. So it takes a new folder, an empty one, or the one of an earlier run.
  private static func take(_ out: URL) throws {
    let files = FileManager.default, result = out.appending(path: "result.json")
    try files.createDirectory(at: out, withIntermediateDirectories: true)
    let isEmpty = try files.contentsOfDirectory(atPath: out.path).allSatisfy { $0 == ".DS_Store" }
    let schema = (try? JSON(Data(contentsOf: result)))?["schema"]?.string ?? ""
    guard isEmpty || schema.hasPrefix("e2e-results/") else { throw Refusal("\(out.path) holds other files: name a new folder with --out") }
    try? files.removeItem(at: out.appending(path: "runner.log"))
  }

  /// Runs the folder's tests, and writes `result.json` before the first and after each. Throws when the runner does not start.
  public func perform(_ tests: [Test], of folder: URL, command: String) throws -> Results {
    let began = ContinuousClock.now
    var results = Results(
      command: command, app: app.bundle, version: app.version, folder: folder.path, simulator: simulator.place(start()), began: Date())
    defer { try? FileManager.default.removeItem(at: scratch) }
    try results.write(to: out)
    if tests.contains(where: { obstacle($0) == nil }) {
      do { try session.start() } catch { if !isStopped() { throw error } }
      results.simulator = simulator.place(start())
    }
    for test in tests {
      results.tests.append(perform(test))
      results.seconds = began.passed.rounded(to: 1)
      try results.write(to: out)
    }
    session.quit()
    lock.note(nil)
    (results.seconds, results.isStopped) = (began.passed.rounded(to: 1), isStopped())
    try results.write(to: out)
    report(.finished(results))
    return results
  }

  /// How far an iPhone Duo is open when a test starts. An app that ran before the run keeps the pose that the runner found, unless the run
  /// names one.
  private func start(_ test: Test? = nil) -> Pose? { isAttached ? pose ?? session.found : test?.pose ?? pose ?? .closed }

  /// Why a test is not run at all.
  private func obstacle(_ test: Test) -> (Results.State, String)? {
    if let device = test.device, device != simulator.device { return (.skipped, "for \(device.title) only") }
    if test.folds, !simulator.folds { return (.skipped, "for iPhone Duo only") }
    if let error = test.findings.first(where: { $0.severity == .error }) {
      return (.invalid, "\(error.file.lastPathComponent) \(error.pointer): \(error.text)")
    }
    if !test.isFresh, !isAttached { return (.skipped, "for --attach only: it goes on with the app as it runs") }
    if test.store != nil, isAttached { return (.skipped, "for --app only: its store begins before the app's launch") }
    if test.isForCover, simulator.folds, let pose = start(test), pose != .closed { return (.skipped, Test.coverOnly) }
    return nil
  }

  private func perform(_ test: Test) -> Results.Test {
    var result = Results.Test(id: test.id, title: test.title, file: test.file.path)
    if let (state, error) = obstacle(test) {
      (result.state, result.error) = (state, error)
    } else if isStopped() {
      result.state = .stopped
    } else {
      perform(test, &result)
    }
    report(.ended(result))
    return result
  }

  private func perform(_ test: Test, _ result: inout Results.Test) {
    let began = ContinuousClock.now, folder = out.appending(path: test.id)
    func path(_ file: String?) -> String? { file.map { "\(test.id)/\($0)" } }
    try? FileManager.default.removeItem(at: folder)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    report(.began(test))
    do {
      try session.begin(test, folder: folder, pose: isAttached ? pose : start(test))
      for (index, step) in test.steps.enumerated() {
        let began = ContinuousClock.now
        var row = Results.Step(
          number: index + 1, verb: step.verb.name, says: step.says, group: step.group, file: step.file.path, pointer: step.pointer)
        var failure: String?
        do { try session.perform(step, &row) } catch { failure = Run.text(error) }
        if failure != nil, isStopped() { break }
        // A step can pass without the app, and an optional one may fail. The test does not go on after a crash.
        let hasEnded = session.hasAppEnded
        if hasEnded, failure == nil { failure = "the app ended \(began.passed.short) s into the step" }
        (row.seconds, row.picture) = (began.passed.rounded(to: 2), path(row.picture))
        if let failure { (row.state, row.error) = (step.isOptional && !hasEnded ? .ignored : .failed, failure) }
        result.steps.append(row)
        report(.step(row, of: test.id))
        if row.state == .failed {
          (result.state, result.error) = (.failed, "step \(row.number), \(row.says): \(failure ?? "")")
          break
        }
      }
      // What the last touch did can take a moment to go wrong.
      let last = ContinuousClock.now
      while result.state == .passed, last.passed < 0.5, !isStopped() {
        if session.hasAppEnded { (result.state, result.error) = (.failed, "the app ended after the last step") }
        usleep(20_000)
      }
    } catch {
      if !isStopped() { (result.state, result.error) = (.failed, Run.text(error)) }
    }
    if isStopped() { result.state = .stopped }
    let end = session.end(failed: result.state == .failed)
    (result.picture, result.elements, result.stack, result.log) = (path(end.picture), path(end.elements), path(session.stack), path("app.log"))
    result.seconds = began.passed.rounded(to: 1)
  }

  private static func text(_ error: any Error) -> String {
    (error as? Session.Failure)?.text ?? (error as? Refusal)?.text ?? error.localizedDescription
  }
}

/// One run at a time on a simulator: a second runner ends the first.
private final class Lock {
  private let file: Int32

  init(_ url: URL, of simulator: String, _ isStopped: () -> Bool) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    file = open(url.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
    guard file >= 0, flock(file, LOCK_EX | LOCK_NB) == 0 else { throw Refusal("another run uses \(simulator)") }
    // A command that was killed leaves its `xcodebuild`, which ends by itself some seconds later, and a new runner with it.
    var bytes = [UInt8](repeating: 0, count: 32)
    let count = max(read(file, &bytes, bytes.count), 0)
    if let pid = pid_t(String(decoding: bytes[..<count], as: UTF8.self)) {
      let began = ContinuousClock.now
      while Lock.isXcodebuild(pid) {
        if isStopped() { throw Refusal.stopped }
        if began.passed > 60 { throw Refusal("the xcodebuild of an earlier run still uses \(simulator): process \(pid)") }
        usleep(100_000)
      }
    }
  }

  deinit { close(file) }

  /// The `xcodebuild` that uses the simulator now, or none.
  func note(_ pid: pid_t?) {
    ftruncate(file, 0)
    lseek(file, 0, SEEK_SET)
    if let pid { _ = String(pid).withCString { write(file, $0, strlen($0)) } }
  }

  private static func isXcodebuild(_ pid: pid_t) -> Bool {
    var path = [UInt8](repeating: 0, count: Int(MAXPATHLEN) * 4)
    let count = proc_pidpath(pid, &path, UInt32(path.count))
    return count > 0 && String(decoding: path[..<Int(count)], as: UTF8.self).hasSuffix("/xcodebuild")
  }
}

extension Simulator {
  func place(_ pose: Pose?) -> Results.Place {
    Results.Place(udid: udid, name: name, model: model, system: system, device: device, pose: folds ? pose : nil)
  }
}

extension Double {
  func rounded(to places: Double) -> Double { (self * pow(10, places)).rounded() / pow(10, places) }
}
