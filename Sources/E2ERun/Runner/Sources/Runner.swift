// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only WITH GPL-3.0-linking-exception

import StoreKitTest
import XCTest

/// Performs the steps that the command on the Mac sends, one JSON line each, and answers each with one line. It names no app
/// and holds no test. docs/line.md in the repository describes the lines.
final class Runner: XCTestCase {
  private var bundle = ""
  var app = XCUIApplication()
  let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
  var store: SKTestSession?
  private var line: Line!
  private var warnings: [String] = []
  private var issue: String?

  func testSteps() throws {
    continueAfterFailure = true
    let environment = ProcessInfo.processInfo.environment
    line = try Line(port: UInt16(environment["E2E_PORT"] ?? "") ?? 0)
    bundle = environment["E2E_APP"] ?? ""
    app = XCUIApplication(bundleIdentifier: bundle)
    line.write([
      "token": environment["E2E_TOKEN"] ?? "", "os": UIDevice.current.systemVersion, "device": UIDevice.current.name,
    ])
    while let step = line.read() {
      // XCTest keeps the pictures of a test method until it returns, and this method is the whole run. With a pool per step
      // the runner stays at 80 MB; without one it grew by 150 MB a minute.
      line.write(autoreleasepool { answer(Step(step)) })
      if step["do"] as? String == "quit" { return }
    }
  }

  private func answer(_ step: Step) -> [String: Any] {
    (warnings, issue) = ([], nil)
    var answer: [String: Any]
    do {
      answer = try perform(step)
      if let issue { throw StepError(issue) }
      answer["ok"] = true
    } catch {
      answer = ["ok": false, "error": (error as? StepError)?.text ?? "\(error)"]
    }
    if !warnings.isEmpty { answer["warnings"] = warnings }
    return answer
  }

  /// XCTest records here what it finds wrong, and goes on. The command decides what a failed step means, so nothing ends the
  /// run. A runtime warning of the app comes here too, such as an audio session that is activated on the main thread.
  override func record(_ issue: XCTIssue) {
    // What follows the first line, or this mark in it, is a dump of the whole screen.
    let text = (issue.compactDescription.components(separatedBy: "\n")[0]).components(separatedBy: " Event dispatch snapshot:")[0]
    if issue.severity == .warning { warnings.append(text) } else { self.issue = text }
  }

  private func perform(_ step: Step) throws -> [String: Any] {
    switch step.verb {
    case "attach", "return": return try attach()
    case "home":
      // Not `XCUIDevice.shared.press(.home)`, which does nothing on an iPhone Duo's simulator (iOS 27.2).
      springboard.activate()
      if try wait(step.timeout, { app.state == .runningForeground ? nil : true }) == nil {
        throw StepError("the app is still in front after \(step.timeout.plain) s")
      }
    case "rotate": return try rotate(toLandscape: step.text("to") == "landscape", within: min(step.timeout, 5))
    case "tap", "doubleTap", "press", "type", "clear", "swipe", "drag", "scrollTo": try touch(step)
    case "expect": try expect(step)
    case "screenshot": try takePicture(step)
    case "elements":
      if app.state == .notRunning { throw StepError("the app does not run") }
      return ["app": isInFront ? elements(of: app) : [], "system": elements(of: springboard)]
    case "audit":
      try comesToFront(step.timeout)
      return ["issues": try audit(step.timeout)]
    case "clean": clean()
    case "stop", "quit": break
    case let verb where verb.hasPrefix("store."): return try perform(store: step)
    case let verb where verb.hasPrefix("voiceOver"): return try perform(voiceOver: step)
    default: throw StepError("the runner does not know \(step.verb)")
    }
    return [:]
  }

  /// The app was launched by the command. XCTest that saw an earlier process of the app end holds the app for "not running" until
  /// it hears of the new one, 50 to 60 ms later, and would launch it a second time, without its arguments and its log. On a Mac with a
  /// load of 750 it had not heard of it after 30 s, once in 470 launches.
  private func attach() throws -> [String: Any] {
    if try wait(90, { app.state == .notRunning ? nil : true }) == nil { throw StepError("XCTest did not see the app in 90 s") }
    app.activate()
    try fillScreen()
    // An XCUIApplication does not tell its process id, its description does. The command compares it with the one it launched.
    let text = app.debugDescription
    guard let found = text.range(of: #"pid: \d+"#, options: .regularExpression), let pid = Int(text[found].dropFirst(5)) else { return [:] }
    return ["pid": pid]
  }

  /// The controls of the app's window on an iPad. They belong to the system.
  var controls: XCUIElement { springboard.descendants(matching: .any).with(id: "window-controls:\(bundle)") }

  /// Makes the app's window as large as the iPad's screen. iPadOS opens an app as large as the last one was, so a window that one test
  /// made smaller would stay so for the next. And a point of a smaller window is touched at another place: XCTest counts it from the
  /// window's corner and touches it from the screen's (iPadOS 27.2).
  private func fillScreen() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { return }
    // SpringBoard's frame does not turn with an app that is held sideways.
    func sides(_ app: XCUIApplication) -> [CGFloat] { [app.frame.width, app.frame.height].sorted() }
    guard sides(app) != sides(springboard), controls.exists else { return }
    print("The app's window is \(sides(app)), the screen \(sides(springboard))")
    let zoom = springboard.buttons.with(id: "Zoom-button")
    if !zoom.exists { tap(controls) }
    // On GitHub's runner the menu with the button came 1 s after the tap.
    guard try wait(5, { zoom.exists ? true : nil }) != nil else { return }
    tap(zoom)
    _ = try wait(5) { sides(app) == sides(springboard) ? true : nil }
  }

  /// Turns the device, and waits until the app's window has turned with it. On a slow Mac that took 1.6 s at most; a window that does not
  /// turn costs all the `seconds`.
  private func rotate(toLandscape: Bool, within seconds: Double) throws -> [String: Any] {
    XCUIDevice.shared.orientation = toLandscape ? .landscapeLeft : .portrait
    guard isInFront else { return [:] }
    let isTurned = try wait(seconds) { () -> Bool? in
      let size = window.frame.size
      // An open iPhone Duo, 951 × 669 points, is wider than high when it is held upright. No other iPhone's short side has more than 466.
      let isOpen = UIDevice.current.userInterfaceIdiom == .phone && min(size.width, size.height) > 600
      return (size.width > size.height) == (toLandscape != isOpen) ? true : nil
    } != nil
    try screenSettled(around: window.frame)
    return ["isTurned": isTurned]
  }

  /// Closes what a test left open. Each of them spoils the next test: VoiceOver, the App Store's sheet, and its message after a
  /// purchase, which keeps the purchase from the app until it is closed.
  private func clean() {
    turnVoiceOverOff()
    for button in [springboard.buttons.with(id: "dismiss"), springboard.alerts.buttons.firstMatch] where button.exists { _ = try? close(button, 10) }
    issue = nil
    store?.resetToDefaultState()
    store?.clearTransactions()
    store = nil
  }

  // MARK: The front

  /// Whether the app can be asked for its elements. iOS suspends an app 0.3 s after it left the front, and XCTest then waits for an
  /// answer for about 100 s (iOS 27.2).
  var isInFront: Bool { app.state == .runningForeground }

  /// Waits for the app, for a step that asks for its window first.
  func comesToFront(_ timeout: Double) throws {
    if try wait(timeout, { isInFront ? true : nil }) == nil { throw StepError("\(Runner.isAway) after \(timeout.plain) s") }
  }

  static let isAway = "the app is in the background"

  // MARK: Time

  /// Looks until `look` gives a value. `nil`: it gave none in time. XCTest's own waiting functions look once a second, the first
  /// time after a second.
  func wait<Value>(_ seconds: Double, every pause: Double = 0.05, _ look: () throws -> Value?) throws -> Value? {
    let end = Date(timeIntervalSinceNow: seconds)
    while true {
      if let value = try look() { return value }
      if Date() > end { return nil }
      try rest(pause)
    }
  }

  /// XCTest gives some things up after a time of its own: an audit when the app does not answer for 15 s, and VoiceOver when it does not
  /// start or stop. On a busy Mac they take longer, so they are asked for again.
  func again(_ seconds: Double, _ work: () throws -> Void) throws {
    var problem = ""
    let isDone = try wait(seconds) { () -> Bool? in
      do { try work() } catch {
        problem = error.localizedDescription
        return nil
      }
      return true
    }
    if isDone == nil { throw StepError(problem) }
  }

  /// The command sends its next line, `stop`, while a step still waits, once it knows that the waiting is of no use: the app has
  /// ended, or the user stops the run.
  func rest(_ seconds: Double) throws {
    let end = Date(timeIntervalSinceNow: seconds)
    repeat {
      if line.isAsked { throw StepError("stopped") }
      RunLoop.current.run(until: min(end, Date(timeIntervalSinceNow: 0.1)))
    } while Date() < end
  }
}

struct StepError: Error {
  let text: String
  init(_ text: String) { self.text = text }
}

/// A line of the command. The command has checked it: a key that a verb needs is there.
struct Step {
  private let fields: [String: Any]
  init(_ fields: [String: Any]) { self.fields = fields }

  var verb: String { fields["do"] as? String ?? "" }
  var timeout: Double { number("timeout") ?? 30 }
  func text(_ key: String) -> String? { fields[key] as? String }
  func number(_ key: String) -> Double? { fields[key] as? Double }
  func flag(_ key: String) -> Bool { fields[key] as? Bool ?? false }
  func place(_ key: String) -> Place? { (fields[key] as? [String: Any]).map(Place.init) }
  /// Whether every place it touches is in the app.
  var isInApp: Bool { ["on", "to", "from"].allSatisfy { place($0)?.app == nil } }
}

/// An element, a point of the app's window, or a point of an element.
struct Place {
  let id: String?, label: String?
  /// "system", or the bundle id of another app.
  let app: String?
  /// Fractions of the window, or of the element.
  let at: CGVector?

  init(_ fields: [String: Any]) {
    (id, label, app) = (fields["id"] as? String, fields["label"] as? String, fields["in"] as? String)
    at = (fields["at"] as? [Double]).flatMap { $0.count == 2 ? CGVector(dx: $0[0], dy: $0[1]) : nil }
  }

  var isElement: Bool { id != nil || label != nil }
  /// Its point, or its middle.
  var middle: CGVector { at ?? CGVector(dx: 0.5, dy: 0.5) }
}
