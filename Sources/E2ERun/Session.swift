// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation

/// The app on its simulator, with the runner: it performs a test's steps, one after the other.
final class Session {
  /// A step, or the start of a test, that did not do what it should.
  struct Failure: Error { let text: String }

  let simulator: Simulator
  private let app: App
  /// The app was there before the run: it is neither installed nor launched nor ended.
  private let isAttached: Bool
  private let control: Control?
  /// The ending of a picture's file: the runner writes the kind that it names.
  private let pictures: String
  private let isStopped: () -> Bool
  private let startRunner: () throws -> Runner
  private var runner: Runner?

  private var test: Test?
  private var folder = URL(filePath: "/")
  private var log: Int32 = -1
  private var pid: pid_t?
  private var isVoiceOverOn = false
  /// How far an iPhone Duo is open and how it is held, as this session moved it. `nil`: not known.
  private var pose: Pose?, held: String?
  /// How far it was open when the first runner started.
  private(set) var found: Pose?
  /// The app's language and region, such as `en_US`, and the language that VoiceOver has been given.
  private var locale = "", spoken: String?
  private var appearance: String?
  /// Where an app that hung was, for the test's results.
  private(set) var stack: String?
  /// What a step's result says beside what the runner noted. What the start of a test shows goes to the first step.
  private var remarks: [String] = []

  init(
    _ app: App, on simulator: Simulator, isAttached: Bool, control: Control?, pictures: String, isStopped: @escaping () -> Bool,
    startRunner: @escaping () throws -> Runner
  ) {
    (self.app, self.simulator, self.isAttached, self.control, self.pictures) = (app, simulator, isAttached, control, pictures)
    (self.isStopped, self.startRunner) = (isStopped, startRunner)
  }

  // MARK: A test

  /// Starts the runner, unless it waits for steps already. A run that was killed can have left VoiceOver on, or a sheet open.
  func start() throws {
    guard runner == nil else { return }
    runner = try startRunner()
    found = found ?? runner?.pose
    if !isAttached { _ = try? runner?.ask(["do": "clean"]) }
  }

  /// Brings the app to the test's first step. The order matters: an app asks the App Store for its products as it starts, so the
  /// store session is there before the launch, and the simulator has forgotten the app before the session starts. Without a `pose` the
  /// device stays as far open as it is.
  func begin(_ test: Test, folder: URL, pose: Pose?) throws {
    (self.test, self.folder, stack, isVoiceOverOn, remarks) = (test, folder, nil, false, [])
    locale = Session.locale(of: test.launch)
    log = open(folder.appending(path: "app.log").path, O_WRONLY | O_CREAT | O_TRUNC | O_APPEND, 0o644)
    try start()
    let pose = simulator.folds ? pose : nil
    guard test.isFresh, !isAttached else {
      if let pose { try begin(in: pose) }
      try attach()
      return try compare(pose)
    }

    // The inner screen of an iPhone Duo is wider than high when the device is held upright, for an app that allows only sideways too.
    let named = test.launch["orientation"]?.string, isInside = pose != nil && pose != .closed
    let way = named ?? (isInside ? "portrait" : app.orientation(on: simulator.device))
    // XCTest's turn waits for the end of the system's animations, 60 s at most. A fold can begin one that does not end before another app
    // comes to the front: it was so in 7 of 60 starts that closed a device which stood as a tent (iOS 27.3). So the turn comes before the
    // fold, and between the fold and the launch nothing waits for the system. A program of `--control` waits for no animation either, and turns
    // the device by what the lit screen shows: after the fold.
    if !isControlled { _ = try ask(turned(way)) }
    if let pose { try begin(in: pose) }
    if isControlled { _ = try ask(turned(way)) }

    let store: [String: JSON]? = test.store.map { store in
      store.merging(["do": "store.start", "config": .string(test.storekit?.path ?? "")]) { $1 }
    }
    if let store, simulator.container(app.bundle) != nil, simulator.storeFolder(app.bundle) == nil {
      _ = try ask(.object(store))  // `install` watches the app's folder go, so there has to be one.
    }
    try simulator.install(app)
    // In the order of their names `all` comes first, so the others count beside it.
    for (service, answer) in (test.launch["permissions"]?.object ?? [:]).sorted(by: { $0.key < $1.key }) {
      try simulator.answer(service, answer.string ?? "", for: app.bundle)
    }
    let look = test.launch["appearance"]?.string ?? "light"
    if look != appearance { try simulator.look(look) }
    appearance = look
    if let store {
      _ = try ask(.object(store))
      if simulator.storeFolder(app.bundle) == nil {
        throw Failure(text: "StoreKit testing does not work on the \(simulator.system) simulator. Install a newer iOS simulator in Xcode")
      }
    }
    if test.launch["voiceOver"]?.bool == true { try turnVoiceOver(on: true) }
    try launch(test.launch)
    // Now the app has a window that shows which screen it is on, and whether it turned.
    try compare(pose)
    if isControlled {
      try compare(way)
    } else if named != nil {
      noteTurn(try ask(turned(way), app: pid))
    }
  }

  /// Leaves nothing open that the next test would find. `failed` also keeps what the screen showed.
  func end(failed: Bool) -> (picture: String?, elements: String?) {
    defer {
      if log >= 0 { close(log) }
      (log, pid) = (-1, nil)
    }
    var picture: String?, elements: String?
    if failed, !isStopped(), let runner {
      if let found = try? runner.ask(["do": "elements"], isLast: true), found["ok"] == true {
        let screen: JSON = ["app": found["app"] ?? [], "system": found["system"] ?? []]
        elements = "elements.json"
        try? screen.text(indented: true).write(to: folder.appending(path: "elements.json"), atomically: true, encoding: .utf8)
      }
      let file = "failed.\(pictures)"
      let taken = try? runner.ask(["do": "screenshot", "path": .string(folder.appending(path: file).path)], isLast: true)
      if taken?["ok"] == true { picture = file }
    }
    // An app that ran before the run keeps its screen, and what the system shows over it.
    if !isAttached || isVoiceOverOn {
      do { _ = try runner?.ask(["do": isAttached ? "voiceOver.off" : "clean"], isLast: true) } catch { leaveRunner() }
    }
    if !isAttached {
      simulator.end(app.bundle)
      do { _ = try runner?.ask(Session.ended, isLast: true) } catch { leaveRunner() }
    }
    return (picture, elements)
  }

  /// For an app that has been ended from here. XCTest can hold it for running a moment longer, and the runner then looks for a window that has
  /// gone: on GitHub's Mac a test failed so at its start, right after the end of the one before it (iOS 27.3).
  private static let ended: JSON = ["do": "ended", "timeout": 10]

  func quit() {
    runner?.quit()
    runner = nil
    if spoken != nil { try? simulator.speak(nil) }
    spoken = nil
  }

  /// The next test starts another one.
  private func leaveRunner() {
    runner?.abandon()
    runner = nil
  }

  // MARK: Steps

  /// Whether the app has ended by itself, not by the step `end`.
  var hasAppEnded: Bool { pid.map { !Program.isAlive($0) } ?? false }

  /// Performs a step and adds to its result. Throws a `Failure` when the step failed.
  func perform(_ step: Step, _ result: inout Results.Step) throws {
    defer {
      if !remarks.isEmpty { result.warnings = remarks + (result.warnings ?? []) }
      remarks = []
    }
    // A touch outside the app can have started it again after the step `end`.
    if pid == nil, step.isInApp { try findApp(0) }
    switch step.verb.name {
    case "launch": try launch((test?.launch ?? [:]).merging(step.fields) { $1 })
    case "end":
      simulator.end(app.bundle)
      pid = nil
      _ = try ask(Session.ended)
    case "open":
      try simulator.open(step.fields["url"]?.string ?? "")
      // An app that had ended runs 0.45 s after its link was opened (iOS 27.2). The system can also ask first whether it may.
      if pid == nil { try findApp(2) }
    case "pause": try pause(step.fields["seconds"]?.number ?? 0)
    case "return": try attach()
    case "rotate": try rotate(step)
    case "fold": try fold(step)
    case "voiceOver.on": try turnVoiceOver(on: true)
    case "voiceOver.off": try turnVoiceOver(on: false)
    case "voiceOver": try compareVoiceOver(step)
    case "store.expect": try compareStore(step)
    case "screenshot":
      let name = (step.fields["name"]?.string ?? "").replacing(/[\/:]/, with: "-")
      let file = String(format: "%02d", result.number) + "-\(name).\(pictures)"
      try send(step, ["path": .string(folder.appending(path: file).path)], &result)
      (result.picture, result.screen) = (file, step.fields["screen"]?.string)
    default: try send(step, [:], &result)
    }
  }

  private func message(_ step: Step) -> JSON { .object(step.fields.merging(["timeout": .number(step.timeout)]) { $1 }) }

  private func send(_ step: Step, _ more: [String: JSON], _ result: inout Results.Step) throws {
    // A step may take the time it waits, its own seconds, and 5 s more. After a touch that VoiceOver took, XCTest waits 5 to 6 s, `type`
    // can touch twice, and a new start of VoiceOver takes 7 s.
    let own = ["stays", "seconds", "hold"].compactMap { step.fields[$0]?.number }.reduce(0, +)
    let typed = Double(step.fields["text"]?.string?.count ?? 0) / 10
    let needsApp = !["home", "store.buy"].contains(step.verb.name)
    let answer = try reply(
      .object((message(step).object ?? [:]).merging(more) { $1 }), limit: step.timeout + own + typed + (isVoiceOverOn ? 30 : 5), app: needsApp ? pid : nil)
    result.warnings = answer["warnings"]?.strings
    result.issues = answer["issues"]?.array?.map {
      Results.Step.Issue(says: $0["says"]?.string ?? "", more: $0["more"]?.string ?? "", on: $0["on"]?.string ?? "")
    }
    if answer["ok"] != true { throw Failure(text: answer["error"]?.string ?? "the runner did not say why") }
  }

  // MARK: The device

  private static let folding = "This simulator folds with Xcode 27.3 and iOS 27.3 or later, or with --control"

  private static func isStillLit(_ wanted: Pose, _ seconds: Double) -> String {
    "the \(wanted == .closed ? "inner" : "cover") screen is still lit after \(seconds.plain) s"
  }

  private func fold(_ step: Step) throws {
    guard simulator.folds else { throw Failure(text: "\(simulator.model) does not fold") }
    if let wanted = step.fields["to"]?.string.flatMap(Pose.init) { return try fold(to: wanted, within: step.timeout) }
    pose = nil
    _ = try move(step.angle ?? 0, to: nil, within: step.timeout)
  }

  /// Folds the device before a test's first step. Another program is not called for what the device has already, because it is slow.
  private func begin(in wanted: Pose) throws {
    if runner?.folds != true {
      if wanted == pose { return }
      // Somebody may have opened the device by hand: `compare` sees it.
      if control == nil, wanted != .halfOpen { return }
    }
    // On GitHub's Macs, virtual machines with macOS 27.0, the Home Screen's animation did not end when the device opened, in 2 of 2 runs. After
    // that no angle of the hinge changed the screen any more (iOS 27.3). With an app in front the device opened there each time. So the
    // runner's own screen stands before the Home Screen meanwhile. An app that ran before the run is in front itself.
    if !isAttached, wanted != pose { _ = try ask(["do": "front"]) }
    try fold(to: wanted, within: 10)
  }

  /// A simulator can stay between its two screens, both dark, for this run and the next ones, until the hinge goes back and comes again.
  /// It came in 6 of 9 starts after a test that had folded to 120°, 45°, 90°, 30° and 90°, and in none of 75 others (iOS 27.3).
  private func fold(to wanted: Pose, within seconds: Double) throws {
    // From 40° or 45°, with the cover screen lit, 90° lit the inner one in 1 of 3 tries, and from 180° each time (iOS 27.3).
    let angles = wanted == .halfOpen && pose == nil ? [180, 90] : [wanted.angle]
    pose = nil
    for angle in angles {
      // On a busy Mac the other screen stood still after 1.7 s.
      if try move(angle, to: wanted, within: min(seconds, 5)) { continue }
      _ = try move(wanted == .closed ? 180 : 0, to: nil, within: 5)
      if try !move(angle, to: wanted, within: seconds) { throw Failure(text: Session.isStillLit(wanted, seconds)) }
      remarks.append("The simulator did not change its screen at first. The device was folded back and once more.")
    }
    pose = wanted
  }

  /// Gives the hinge an angle, and answers whether the pose's screen is lit then. Where XCTest cannot move the hinge, the program of
  /// `--control` does.
  private func move(_ angle: Double, to pose: Pose?, within seconds: Double) throws -> Bool {
    var line: [String: JSON] = ["do": "fold", "angle": .number(angle), "timeout": .number(seconds)]
    if let pose { line["screen"] = .string(pose.screen) }
    if runner?.folds != true {
      guard let control else { throw Failure(text: Session.folding) }
      try control("fold", angle.plain, on: simulator.udid, isStopped)
      line["isMoved"] = true
    }
    // The hinge may take 5 s, and the screen 5 s to stand still.
    let answer = try ask(.object(line), limit: seconds + 15, app: pid)
    remarks += answer["warnings"]?.strings ?? []
    return answer["isLit"] != false
  }

  /// Whether the app is on the screen that belongs to the pose.
  private func compare(_ pose: Pose?) throws {
    guard let pose else { return }
    let answer = try ask(["do": "fold", "screen": .string(pose.screen), "isMoved": true, "timeout": 10], app: pid)
    guard answer["isLit"] == false else { return }
    let isLeftAlone = runner?.folds != true && control == nil
    throw Failure(text: Session.isStillLit(pose, 10) + (isLeftAlone ? ". \(Session.folding)" : ""))
  }

  /// Whether an iPhone Duo can stand as a tent: its hinge has another angle than a pose's, or nobody knows it.
  private var canBeTent: Bool { simulator.folds && pose == nil }

  /// Whether another program turns the device, because XCTest does not.
  private var isControlled: Bool { control != nil && !simulator.turns }

  /// The runner's line for a turn. Where XCTest does not turn the device, the program of `--control` has turned it before.
  private func turned(_ way: String, within seconds: Double? = nil) throws -> JSON {
    var line: [String: JSON] = ["do": "rotate", "to": .string(way)]
    if let seconds { line["timeout"] = .number(seconds) }
    if canBeTent { line["isTent"] = true }
    if isControlled, let control {
      let way = way == "landscape" ? "landscapeLeft" : way
      if way != held {
        held = nil
        try control("rotate", way, on: simulator.udid, isStopped)
        held = way
      }
      line.merge(["to": .string(way), "isMoved": true]) { $1 }
    }
    return .object(line)
  }

  /// The program of `--control` is called once more when the app has not turned.
  private func turnedAgain(_ way: String) throws -> JSON {
    held = nil
    return try ask(turned(way), app: pid)
  }

  private func rotate(_ step: Step) throws {
    let way = step.fields["to"]?.string ?? ""
    var answer = try ask(turned(way, within: step.timeout), app: pid)
    // `hinge` 0.4.1 said that all was well, and the device had not turned: 2 of 143 turns with iOS 27.1 and 27.2, on a busy Mac.
    if isControlled, isLeftBehind(answer) { answer = try turnedAgain(way) }
    remarks += answer["warnings"]?.strings ?? []
    noteTurn(answer)
  }

  /// Whether the app stands as the device should be held. AXe turns the device by what the screen shows, and the closed device's Home Screen
  /// stays upright. So the program can have turned it otherwise before the app was in front.
  private func compare(_ way: String) throws {
    var answer = try ask(turned(way, within: 2), app: pid)
    if answer["isTurned"] == false { answer = try turnedAgain(way) }
    noteTurn(answer)
  }

  /// Whether the app has not turned and should have. On the inner screen of an iPhone Duo every app turns, whatever its `Info.plist` allows.
  private func isLeftBehind(_ answer: JSON) -> Bool {
    answer["isTurned"] == false && (app.turns(on: simulator.device) || pose.map { $0 != .closed } == true)
  }

  /// The answer to a turn. The next check of a test fails when the app has not turned, and its error does not say why.
  private func noteTurn(_ answer: JSON) {
    guard isLeftBehind(answer) else { return }
    remarks.append(
      simulator.turns || control != nil
        ? "The app did not turn with the device." : "This simulator does not turn. An iPhone Duo's turns with iOS 27.3 and later, or with --control.")
  }

  // MARK: The app

  private func launch(_ launch: [String: JSON]) throws {
    // Always named, so that a price or a date reads the same on every Mac: a new simulator takes the Mac's own language and region.
    locale = Session.locale(of: launch)
    let arguments = (launch["arguments"]?.strings ?? []) + ["-AppleLanguages", "(\(launch["language"]?.string ?? "en"))", "-AppleLocale", locale]
    pid = try simulator.launch(app.bundle, arguments, log: log)
    let began = ContinuousClock.now
    // An app that was stuck has been ended from here. The error says that.
    do { try attach() } catch where hasAppEnded && stack == nil {}
    if hasAppEnded { throw Failure(text: "the app ended \(began.passed.short) s after its launch") }
  }

  private static func locale(of launch: [String: JSON]) -> String {
    locale(launch["language"]?.string ?? "en", in: launch["region"]?.string ?? "US")
  }

  /// `pt_PT` for `pt-BR` in Portugal: iOS takes the first region it finds, so the language's own goes. Its script stays: `zh-Hant_US` for
  /// `zh-TW` in the United States.
  static func locale(_ language: String, in region: String) -> String {
    let given = Locale.Language(identifier: language), code = given.languageCode?.identifier ?? language
    let own = Locale.Language.Components(identifier: language).script, usual = Locale.Language(identifier: code).script
    let script = own ?? (given.script == usual ? nil : given.script)
    return "\(code)\(script.map { "-\($0.identifier)" } ?? "")_\(region)"
  }

  /// Takes the app if it runs, or comes to run in these seconds.
  private func findApp(_ seconds: Double) throws {
    let began = ContinuousClock.now
    repeat {
      pid = simulator.process(of: app.bundle)
      if pid != nil { return try attach() }
      usleep(100_000)
    } while began.passed < seconds && !isStopped()
  }

  private func attach() throws {
    if pid == nil { pid = simulator.process(of: app.bundle) }
    guard let pid else { throw Failure(text: "the app does not run") }
    let seen = try ask(["do": "attach"], app: pid)["pid"]?.number
    if let seen, pid_t(seen) != pid { throw Failure(text: "XCTest launched the app again: its process is \(seen.plain), and simctl's was \(pid)") }
  }

  private func turnVoiceOver(on: Bool) throws {
    if on { try giveVoiceOverItsLanguage() }
    _ = try ask(["do": on ? "voiceOver.on" : "voiceOver.off"])
    isVoiceOverOn = on
  }

  /// VoiceOver's own words are in the simulator's language, and a new simulator has the Mac's: "Double tap to edit." in the United States
  /// is "Double-tap to edit." in the Netherlands (iOS 27.2). So VoiceOver gets the app's language before it starts.
  private func giveVoiceOverItsLanguage() throws {
    let language = locale.replacing("_", with: "-")
    if isAttached || isVoiceOverOn || language == spoken { return }
    try simulator.speak(language)
    spoken = language
  }

  private func pause(_ seconds: Double) throws {
    let began = ContinuousClock.now
    while began.passed < seconds {
      if isStopped() { throw Failure(text: "stopped") }
      if let pid, !Program.isAlive(pid) { throw Failure(text: "the app ended \(began.passed.short) s into the step") }
      usleep(20_000)
    }
  }

  /// VoiceOver's announcements can come between the elements, and nothing marks them: on a busy Mac "Keyboard visible" stood after the
  /// last element (iOS 27.2). A second reading does not have them.
  private func compareVoiceOver(_ step: Step) throws {
    try giveVoiceOverItsLanguage()  // The reading turns VoiceOver on when it is off.
    var reads: JSON = []
    for _ in 1...2 {
      reads = try ask(message(step), limit: step.timeout, app: pid)["reads"] ?? []
      if reads == step.fields["reads"] { return }
    }
    throw Failure(text: "VoiceOver reads \(reads.text())")
  }

  /// Compares the store's purchases with the step until they agree or its time is over.
  private func compareStore(_ step: Step) throws {
    let began = ContinuousClock.now
    while true {
      let rows = try ask(["do": "store.transactions"])["transactions"]?.array ?? []
      guard let wrong = Purchases(rows, at: Date()).difference(from: step.fields) else { return }
      if began.passed > step.timeout { throw Failure(text: wrong) }
      usleep(250_000)
    }
  }

  // MARK: The runner

  /// The runner's answer, whether the step passed or not.
  private func reply(_ message: JSON, limit: Double, app: pid_t?) throws -> JSON {
    guard let runner else { throw Failure(text: "the runner has gone") }
    if let app, !Program.isAlive(app) { throw Failure(text: "the app had ended before the step") }
    do {
      return try runner.ask(message, limit: limit, app: app) { app == nil || isAppStuck() }
    } catch let gone as Runner.Gone {
      leaveRunner()
      throw Failure(text: gone.text)
    }
  }

  private func ask(_ message: JSON, limit: Double = Runner.usualLimit, app: pid_t? = nil) throws -> JSON {
    let answer = try reply(message, limit: limit, app: app)
    if answer["ok"] != true { throw Failure(text: answer["error"]?.string ?? "the runner did not say why") }
    return answer
  }

  /// Whether the app's main thread is stuck. If so, keeps where each of its threads is, and ends the app, which frees the runner.
  private func isAppStuck() -> Bool {
    guard let pid else { return false }
    let file = folder.appending(path: "stack.txt")
    _ = try? Program.call("/usr/bin/sample", [String(pid), "1", "-file", file.path])
    let text = try? String(contentsOf: file, encoding: .utf8)
    if let text, Session.waitsForEvents(text) {
      try? FileManager.default.removeItem(at: file)
      return false
    }
    if text != nil { stack = "stack.txt" }
    simulator.end(app.bundle)
    return true
  }

  /// Whether the main thread came back to its run loop in the second that `sample` looked at. It is the first thread of the text.
  static func waitsForEvents(_ sample: String) -> Bool {
    guard let graph = sample.range(of: "Call graph:\n") else { return false }
    let main = sample[graph.upperBound...].split(separator: /\n\n|\n    \d+ Thread_/, maxSplits: 1).first
    return main?.contains("__CFRunLoopServiceMachPort") == true
  }
}

/// The store's purchases at one moment.
struct Purchases {
  let owned, pending: [String]
  let renews: Bool
  /// Days from a subscription's purchase to its end.
  let lasts: Double

  init(_ rows: [JSON], at now: Date) {
    let good = rows.filter {
      $0["isPurchased"] == true && $0["isRefunded"] == false && ($0["expires"]?.number ?? .infinity) > now.timeIntervalSince1970
    }
    func products(_ rows: [JSON]) -> [String] { Set(rows.compactMap { $0["product"]?.string }).sorted() }
    (owned, pending) = (products(good), products(rows.filter { $0["isPending"] == true }))
    renews = good.contains { $0["renews"] == true }
    lasts = good.compactMap { row in row["expires"]?.number.map { ($0 - (row["purchased"]?.number ?? 0)) / 86400 } }.max() ?? 0
  }

  /// In words, or `nil` when all is as the step says.
  func difference(from step: [String: JSON]) -> String? {
    func list(_ products: [String]) -> String { products.isEmpty ? "none" : products.joined(separator: ", ") }
    var wrong: [String] = []
    if let wanted = step["owned"]?.strings, wanted.sorted() != owned { wrong.append("owned: \(list(owned))") }
    if let wanted = step["pending"]?.strings, wanted.sorted() != pending { wrong.append("waiting: \(list(pending))") }
    if let wanted = step["renews"]?.bool, wanted != renews { wrong.append(renews ? "renews" : "does not renew") }
    if let wanted = step["lasts"]?.number, abs(wanted - lasts) > 0.01 { wrong.append("lasts \(((lasts * 100).rounded() / 100).plain) days") }
    return wrong.isEmpty ? nil : "the store has " + wrong.joined(separator: ", ")
  }
}
