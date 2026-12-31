// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation

/// The runner in the simulator, as the command sees it: one step at a time, and an answer for each.
final class Runner {
  /// The runner does not answer any more. Another one can be started.
  struct Gone: Error { let text: String }

  /// Seconds for what is no step of a test, such as the launch or a list of the elements. VoiceOver came on after 17 s on a slow Mac, and XCTest
  /// goes on by itself after 60 s when the system's animations do not end.
  static let usualLimit = 75.0

  private let line = try? Line()
  private let program: Program
  private let isStopped: () -> Bool
  /// What it said of the device as it started, on an iPhone Duo.
  private let hello: JSON

  /// Starts it and waits until it asks for the first step: 5 to 9 s, about 20 s on a simulator's first use.
  init(isStopped: @escaping () -> Bool, start: (Line) throws -> Program) throws {
    guard let line else { throw Refusal("no port on 127.0.0.1") }
    self.isStopped = isStopped
    program = try start(line)
    let program = program, began = ContinuousClock.now
    do {
      hello = try line.accept {
        if isStopped() { throw Refusal.stopped }
        if program.hasEnded { throw Refusal("the runner ended before it was ready") }
        if began.passed > 180 { throw Refusal("the runner was not ready in 180 s") }
      }
    } catch {
      program.end()
      throw error
    }
  }

  /// Whether it can move the hinge.
  var folds: Bool { hello["angle"] != nil }

  /// How far the device was open, by the screen that was lit. The inner one stays lit from 180° down to 90°.
  var pose: Pose? {
    switch hello["screen"]?.string {
    case "cover": .closed
    case "inner": (hello["angle"]?.number ?? 180) < 135 ? .halfOpen : .open
    default: nil
    }
  }

  /// Sends a step and waits for its answer: `ok`, and `error` when it failed.
  ///
  /// XCTest reports neither an app that ends nor one that hangs. After a crash a touch passes and the next check waits its whole
  /// time, and for a busy app XCTest waits up to a minute at each touch. So this end watches the app's process and the time. When
  /// one of them decides, `stop` ends the waiting of the step that is still performed.
  ///
  /// `limit` is the most seconds the step may take. When they are over, `isHung` says whether the app is stuck. A step of an app that
  /// is not goes on for up to 70 s more: on a Mac with much to do everything takes longer, and XCTest waits up to 60 s for an app
  /// whose animations do not end. `isLast` is a step that also goes out when the run is stopped.
  func ask(_ step: JSON, limit: Double = usualLimit, app: pid_t? = nil, isLast: Bool = false, isHung: () -> Bool = { true }) throws -> JSON {
    guard let line else { throw Gone(text: "the runner has gone") }
    line.send(step)
    let began = ContinuousClock.now
    var verdict: (text: String, at: ContinuousClock.Instant)?, answer: JSON?, owed = 1, nextLook = limit
    func decide(_ text: String) {
      verdict = (text, .now)
      line.send(["do": "stop"])
      owed += 1
    }
    while owed > 0 {
      let next = try line.receive {
        if let verdict {
          if verdict.at.passed > (isStopped() ? 10 : 90) { throw Gone(text: "the runner did not answer any more: \(verdict.text)") }
        } else if !isLast, isStopped() {
          decide("stopped")
        } else if let app, !Program.isAlive(app) {
          decide("the app ended \(began.passed.short) s into the step")
        } else if began.passed > nextLook {
          if isHung() {
            decide("the \(app == nil ? "runner" : "app") did not answer for \(limit.rounded().plain) s")
          } else if began.passed > limit + 70 {
            decide("not done after \(began.passed.rounded().plain) s, while the app waited for events")
          } else {
            nextLook = began.passed + 5
          }
        }
      }
      guard let next else { throw Gone(text: verdict?.text ?? "the runner ended") }
      answer = answer ?? next
      owed -= 1
    }
    guard let verdict else { return answer ?? .null }
    var judged = answer?.object ?? [:]
    (judged["ok"], judged["error"]) = (false, .string(verdict.text))
    return .object(judged)
  }

  /// Ends the runner, and waits until its `xcodebuild` has ended too: one that is still closing ends the next runner.
  func quit() {
    _ = try? ask(["do": "quit"], limit: 10, isLast: true)
    if !program.wait(60) { program.end() }
  }

  /// Ends a runner that does not answer.
  func abandon() { program.end() }
}

extension Double {
  /// "0.3"
  var short: String { String(format: "%.1f", self) }
}
