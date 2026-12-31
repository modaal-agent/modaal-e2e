// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import E2ERun
import Foundation

/// What a person reads in the terminal.
struct Printer {
  private static let hasColor = isatty(STDOUT_FILENO) == 1 && ProcessInfo.processInfo.environment["NO_COLOR"] == nil

  private static func color(_ code: Int, _ text: String) -> String { hasColor ? "\u{1B}[\(code)m\(text)\u{1B}[0m" : text }
  private static func green(_ text: String) -> String { color(32, text) }
  private static func red(_ text: String) -> String { color(31, text) }
  private static func yellow(_ text: String) -> String { color(33, text) }
  private static func gray(_ text: String) -> String { color(90, text) }

  /// A path as short as it is from here.
  private static func short(_ url: URL) -> String {
    let here = FileManager.default.currentDirectoryPath + "/"
    return url.path.hasPrefix(here) ? String(url.path.dropFirst(here.count)) : url.path
  }

  // MARK: A check

  /// The tests with their titles, their steps when `withSteps`, and what is wrong.
  static func print(_ tests: [Test], of folder: TestFolder, withSteps: Bool) {
    let width = tests.map(\.id.count).max() ?? 0
    for test in tests {
      let device = test.folds ? "  (iPhone Duo only)" : test.device.map { "  (\($0.title) only)" } ?? ""
      Swift.print("\(test.id.padding(toLength: width, withPad: " ", startingAt: 0))  \(test.title)\(gray(device))")
      if withSteps {
        print(steps: test.steps)
        Swift.print("")
      }
    }
    if !withSteps { Swift.print("") }
    let findings = folder.findings + tests.flatMap(\.findings)
    var seen: Set<Finding> = []
    let shown = findings.filter { ($0.severity > .note || withSteps) && seen.insert($0).inserted }
    for finding in shown.sorted(by: { $0.severity > $1.severity }) {
      let kind = switch finding.severity { case .error: red("error"); case .warning: yellow("warning"); case .note: gray("note") }
      Swift.print("\(short(finding.file)) \(finding.pointer)\(finding.pointer.isEmpty ? "" : " ")\(kind): \(finding.text)")
    }
    let errors = shown.count { $0.severity == .error }, warnings = shown.count { $0.severity == .warning }
    let counts = [count(tests.count, "test"), errors == 0 ? "no errors" : count(errors, "error"), warnings == 0 ? nil : count(warnings, "warning")]
    Swift.print((shown.isEmpty ? "" : "\n") + counts.compactMap { $0 }.joined(separator: ", "))
  }

  private static func print(steps: [Step]) {
    var group: String?
    for step in steps {
      if let name = step.group, name != group { Swift.print("    \(name)") }
      group = step.group
      Swift.print("    \(group == nil ? "" : "  ")\(step.says)")
    }
  }

  private static func count(_ number: Int, _ name: String) -> String { "\(number) \(name)\(number == 1 ? "" : "s")" }

  // MARK: A run

  /// The group of the step before.
  private var group: String?

  mutating func print(_ event: Event, out: URL) {
    switch event {
    case .building: Swift.print("Building the runner for this Xcode …")
    case .ready(let simulator, let seconds):
      let pose = switch simulator.pose { case .open: ", open"; case .halfOpen: ", half open"; case .closed, nil: "" }
      Swift.print(Printer.gray("\(simulator.name), \(simulator.system)\(pose): ready after \(seconds.plain) s"))
    case .began(let test):
      group = nil
      Swift.print("\n\(test.id): \(test.title)")
    case .step(let step, _):
      if let name = step.group, name != group { Swift.print("    \(name)") }
      group = step.group
      let mark = switch step.state { case .passed: Printer.green("✓"); case .failed: Printer.red("✗"); case .ignored: Printer.gray("–") }
      Swift.print("  \(group == nil ? "" : "  ")\(mark) \(step.says)  \(Printer.gray("\(step.seconds.plain) s"))")
      if let error = step.error { Swift.print("      \(step.state == .failed ? Printer.red(error) : Printer.gray(error))") }
      for warning in step.warnings ?? [] { Swift.print("      \(Printer.yellow("warning")): \(warning)") }
    case .ended(let test):
      switch test.state {
      case .passed: Swift.print("  \(Printer.green("passed")) in \(test.seconds.plain) s")
      case .failed: Swift.print("  \(Printer.red("failed")) in \(test.seconds.plain) s" + (test.steps.last?.state == .failed ? "" : ": \(test.error ?? "")"))
      case .stopped: Swift.print("  \(Printer.yellow("stopped")): \(test.id)")
      case .skipped: Swift.print("\n\(test.id): \(Printer.gray("skipped, \(test.error ?? "")"))")
      case .invalid: Swift.print("\n\(test.id): \(Printer.red("not run")), \(test.error ?? "")")
      }
    case .finished(let results):
      let states = results.tests.map(\.state)
      Swift.print("\n" + results.tests.filter { [.failed, .invalid].contains($0.state) }.map { "\(Printer.red("✗")) \($0.id): \($0.error ?? "")\n" }.joined(), terminator: "")
      let ran = states.count { $0 != .skipped }, passed = states.count { $0 == .passed }
      Swift.print("\(passed) of \(Printer.count(ran, "test")) passed in \(results.seconds.plain) s" + (results.isStopped ? ", and the run was stopped" : ""))
      Swift.print("Results: \(Printer.short(out))")
    }
  }
}
