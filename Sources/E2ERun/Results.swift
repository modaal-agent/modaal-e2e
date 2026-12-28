// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation

/// A run's `result.json`. Paths of pictures and logs count from its folder.
public struct Results: Codable, Sendable {
  public var schema = "e2e-results/1.0"
  public let command: String
  public let app: String
  public let version: String
  /// The folder of the tests.
  public let folder: String
  public let simulator: Place
  public let began: Date
  public var seconds = 0.0
  /// The user stopped it.
  public var isStopped = false
  public var tests: [Test] = []

  public struct Place: Codable, Sendable {
    public let udid, name: String
    /// "iPhone 17". `name` is the one that its owner gave this simulator.
    public let model: String
    public let system: String
    public let device: Device
  }

  public enum State: String, Codable, Sendable {
    case passed, failed
    /// The test is for the other kind of device.
    case skipped
    /// The check found an error in the test.
    case invalid
    /// The run was stopped, or broke off, before the test had ended.
    case stopped
  }

  public struct Test: Codable, Sendable {
    public let id, title, file: String
    public var state = State.passed
    public var seconds = 0.0
    public var error: String?
    public var steps: [Step] = []
    /// What the app printed.
    public var log: String?
    /// At the failure: the screen, its elements, and for an app that hung where each of its threads was.
    public var picture, elements, stack: String?
  }

  public struct Step: Codable, Sendable {
    public enum State: String, Codable, Sendable {
      case passed, failed
      /// It failed and is optional.
      case ignored
    }

    public let number: Int
    public let verb, says: String
    public let group: String?
    /// The file that holds the step, and where in it.
    public let file, pointer: String
    public var state = State.passed
    public var seconds = 0.0
    public var error: String?
    /// Runtime warnings of the app during the step.
    public var warnings: [String]?
    /// Of a `screenshot`.
    public var picture, screen: String?
    /// Of an `audit`.
    public var issues: [Issue]?

    public struct Issue: Codable, Sendable { public let says, more, on: String }
  }

  public var hasPassed: Bool { !isStopped && !tests.contains { [.failed, .invalid, .stopped].contains($0.state) } }

  func write(to folder: URL) throws {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    // Another program may read it while the run goes on.
    try encoder.encode(self).write(to: folder.appending(path: "result.json"), options: .atomic)
  }
}

/// What a run tells while it goes on.
public enum Event: Sendable {
  /// The runner is being built: the first time with this Xcode and this version of the command.
  case building
  case ready(Results.Place, seconds: Double)
  case began(E2EFormat.Test)
  case step(Results.Step, of: String)
  case ended(Results.Test)
  case finished(Results)

  /// The event on one line.
  public var line: String {
    switch self {
    case .building: Self.line(["event": "building"])
    case .ready(let simulator, let seconds):
      Self.line([
        "event": "ready", "udid": .string(simulator.udid), "name": .string(simulator.name), "model": .string(simulator.model),
        "system": .string(simulator.system), "device": .string(simulator.device.rawValue), "seconds": .number(seconds),
      ])
    case .began(let test):
      Self.line([
        "event": "began", "test": .string(test.id), "title": .string(test.title),
        "steps": .array(test.steps.map { .object(["says": .string($0.says), "group": $0.group.map(JSON.string)].compactMapValues { $0 }) }),
      ])
    case .step(let step, let test): Self.line(["event": "step", "test": .string(test), "step": Self.json(step)])
    case .ended(var test):
      {
        test.steps = []  // Each of them had an event of its own.
        return Self.line(["event": "ended", "test": .string(test.id), "result": Self.json(test)])
      }()
    case .finished(let results):
      Self.line([
        "event": "finished", "passed": .number(Double(results.tests.count { $0.state == .passed })), "seconds": .number(results.seconds),
        "failed": .number(Double(results.tests.count { [.failed, .invalid].contains($0.state) })), "isStopped": .bool(results.isStopped),
      ])
    }
  }

  private static func line(_ json: JSON) -> String { json.text() }

  private static func json(_ value: some Encodable) -> JSON {
    (try? JSONEncoder().encode(value)).flatMap { try? JSON($0) } ?? .null
  }
}
