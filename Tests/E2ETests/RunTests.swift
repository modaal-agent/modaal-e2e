// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation
import Testing

@testable import E2ERun

@Suite struct RunTests {
  // MARK: The order of things

  /// Golden/calls.txt: the store session before the launch, the installation after the simulator's App Store has forgotten the app.
  @Test func theCallsOfTwoTests() throws {
    let stage = try Stage()
    defer { stage.remove() }
    let launch: JSON = [
      "arguments": ["-Day", "8"], "language": "de", "region": "AT", "appearance": "dark", "permissions": ["photos": "grant", "all": "revoke"], "voiceOver": true,
    ]
    try stage.test("a", [tap("home.play"), ["do": "launch", "arguments": []], ["do": "end"], ["do": "launch"]], Stage.store.merging(["launch": launch]) { $1 })
    try stage.test("b", [["do": "home"], ["do": "return"], ["do": "open", "url": "example://round/3"], ["do": "screenshot", "name": "A/B"]], Stage.store)
    #expect(try stage.perform().results.hasPassed)
    try Golden.compare(stage.calls.joined(separator: "\n") + "\n", with: "Tests/E2ETests/Golden/calls.txt")
  }

  /// Golden/events.jsonl and Golden/result.json: what another program reads. Times are 0 there.
  @Test func theEventsAndTheResultOfARun() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.write(#"{"schema": "e2e/1.0", "title": "Look around", "steps": [{"do": "tap", "on": {"id": "warns"}}, {"do": "audit"}]}"#, to: "e2e/shared/look.json")
    try stage.test("1-passes", [["do": "use", "steps": "look"], tap("wrong", ["optional": true]), ["do": "screenshot", "name": "Home", "screen": "home"]])
    try stage.test("2-fails", [tap("home.play"), tap("wrong"), tap("home.play")])
    try stage.test("3-has-an-error", [["do": "store.confirm"]])
    try stage.test("4-is-for-the-ipad", [["do": "home"]], ["device": "ipad"])
    let (results, events) = try stage.perform()
    #expect(!results.hasPassed)

    func plain(_ text: String) -> String {
      stage.short(text).replacing(/"seconds"( ?: ?)[\d.]+/) { "\"seconds\"\($0.1)0" }.replacing(/\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ/, with: "2026-01-01T00:00:00Z")
    }
    try Golden.compare(plain(events.map(\.line).joined(separator: "\n") + "\n"), with: "Tests/E2ETests/Golden/events.jsonl")
    let file = try String(contentsOf: stage.out.appending(path: "result.json"), encoding: .utf8)
    try Golden.compare(plain(file) + "\n", with: "Tests/E2ETests/Golden/result.json")

    #expect(try String(contentsOf: stage.out.appending(path: "1-passes/app.log"), encoding: .utf8) == "the app says hello\r\n")
    #expect(FileManager.default.fileExists(atPath: stage.out.appending(path: "1-passes/04-Home.png").path))
    #expect(FileManager.default.fileExists(atPath: stage.out.appending(path: "2-fails/failed.png").path))
  }

  @Test func theNameOfAPictureSaysItsKind() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [["do": "screenshot", "name": "Home"], tap("wrong")])
    let test = try stage.perform(pictures: .jpeg).results.tests[0]
    #expect((test.steps[0].picture, test.picture) == ("1/01-Home.jpg", "1/failed.jpg"))
    #expect(try FileManager.default.contentsOfDirectory(atPath: stage.out.appending(path: "1").path).filter { $0.hasSuffix("g") && $0 != "app.log" }.sorted() == ["01-Home.jpg", "failed.jpg"])
  }

  // MARK: The app and the runner end

  @Test func anAppThatEndsIsNamedAtItsStep() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [tap("crash"), tap("home.play")])
    try stage.test("2", [["do": "end"], tap("home.play")])
    try stage.test("3", [tap("home.play")])
    let tests = try stage.perform().results.tests
    #expect(tests.map(\.state) == [.failed, .passed, .passed])
    #expect(tests[0].steps.count == 1)
    #expect(tests[0].error?.wholeMatch(of: /step 1, Tap crash: the app ended \d\.\d s into the step/) != nil, "\(tests[0].error ?? "")")
    #expect(stage.calls.filter { $0 == "xcodebuild test" }.count == 1)
  }

  /// Whether an app that ended right after the second step was noticed during this step or after it.
  private func isEndLater(_ error: String?) -> Bool {
    error?.wholeMatch(of: /the app ended after the last step|step 2, Tap crash later: the app ended \d\.\d s into the step/) != nil
  }

  /// The first needs nothing of the app, the second may fail, and the third has its answer when the app ends.
  @Test func aTestWhoseAppHasEndedDoesNotPass() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [["do": "open", "url": "crash://now"], tap("home.play")])
    try stage.test("2", [tap("crash", ["optional": true]), tap("home.play")])
    try stage.test("3", [tap("home.play"), tap("crash later")])
    try stage.test("4", [tap("home.play"), ["do": "end"]])
    let tests = try stage.perform().results.tests
    #expect(tests.map(\.state) == [.failed, .failed, .failed, .passed])
    #expect(tests.map(\.steps.count) == [1, 1, 2, 2])
    #expect(tests[0].error?.hasPrefix("step 1, Open crash://now: the app ended ") == true, "\(tests[0].error ?? "")")
    #expect(tests[1].error?.hasPrefix("step 1, Tap crash: the app ended ") == true)
    #expect(isEndLater(tests[2].error), "\(tests[2].error ?? "")")
  }

  /// Its process stays in the system's list then, and is no running app.
  @Test func anAppHasEndedAlsoWhenTheSimulatorTakesNoNoteOfIt() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.write("", to: "busy")
    try stage.test("1", [tap("crash"), tap("home.play")])
    try stage.test("2", [tap("home.play"), tap("crash later")])
    let tests = try stage.perform().results.tests
    #expect(tests[0].error?.hasPrefix("step 1, Tap crash: the app ended ") == true, "\(tests[0].error ?? "")")
    #expect(isEndLater(tests[1].error), "\(tests[1].error ?? "")")
  }

  @Test func anAppThatEndsAsItStartsIsNamedWithoutAStep() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.write("", to: "ends")
    try stage.test("1", [tap("home.play")])
    let test = try stage.perform().results.tests[0]
    #expect(test.state == .failed && test.steps.isEmpty)
    #expect(test.error?.wholeMatch(of: /the app ended \d\.\d s after its launch/) != nil, "\(test.error ?? "")")
  }

  @Test func aLinkStartsAnAppThatHasEnded() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [["do": "end"], ["do": "open", "url": "example://round/3"], tap("crash")])
    let test = try stage.perform().results.tests[0], calls = stage.calls
    #expect(test.error?.hasPrefix("step 3, Tap crash: the app ended ") == true, "\(test.error ?? "")")
    let link = try #require(calls.firstIndex { $0.contains("openurl") })
    #expect(calls[link...].prefix(3).map { $0.split(separator: " ")[1] } == ["openurl", "spawn", #"{"do":"attach"}"#])
  }

  @Test func anAppThatHangsIsEnded() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [tap("hang", ["timeout": 0.1])])
    try stage.test("2", [tap("home.play")])
    let tests = try stage.perform().results.tests
    #expect(tests.map(\.state) == [.failed, .passed])
    #expect(tests[0].error == "step 1, Tap hang: the app did not answer for 5 s")
    #expect(tests[0].stack == "1/stack.txt")
    let calls = stage.calls, step = try #require(calls.firstIndex { $0.contains("hang") })
    #expect(calls[step...].prefix { !$0.contains("clean") }.contains("simctl terminate \(Stage.udid) dev.example.app"))
  }

  /// The step may take 5.1 s and takes 6.5 s.
  @Test func aSlowStepGoesOnWhileTheAppWaitsForEvents() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.write("", to: "events")
    try stage.test("1", [tap("slow", ["timeout": 0.1])])
    let test = try stage.perform().results.tests[0]
    #expect(test.state == .passed && test.stack == nil, "\(test.error ?? "")")
    #expect(!FileManager.default.fileExists(atPath: stage.out.appending(path: "1/stack.txt").path))
  }

  @Test func aRunnerThatGoesIsReplaced() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [tap("gone")])
    try stage.test("2", [tap("home.play")])
    let tests = try stage.perform().results.tests
    #expect(tests.map(\.state) == [.failed, .passed])
    #expect(tests[0].error == "step 1, Tap gone: the runner ended")
    let calls = stage.calls, gone = try #require(calls.firstIndex { $0.contains("gone") })
    #expect(calls[gone + 1] == "simctl terminate \(Stage.udid) dev.example.app")
    #expect(stage.calls.filter { $0 == "xcodebuild test" }.count == 2)
    #expect(stage.calls.filter { $0 == "xcodebuild build" }.count == 1)
  }

  @Test func theAppXCTestSeesHasToBeTheOneThatWasLaunched() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.write("7", to: "other.pid")
    try stage.test("1", [tap("home.play")])
    let test = try stage.perform().results.tests[0]
    #expect(test.state == .failed && test.steps.isEmpty)
    #expect(test.error?.hasPrefix("XCTest launched the app again: its process is 7, and simctl's was ") == true)
  }

  @Test func aSimulatorThatRefusesALaunchIsAskedAgain() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.write("", to: "no-launch")
    try stage.test("1", [tap("home.play")])
    #expect(try stage.perform().results.hasPassed)
    #expect(stage.calls.filter { $0.hasPrefix("simctl launch") }.count == 2)
  }

  // MARK: Stopping

  @Test func aStopEndsTheStepThatWaits() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [tap("home.play"), tap("hang")])
    try stage.test("2", [tap("home.play")])
    let began = Date.now
    let results = try stage.perform(isStopped: { stage.calls.contains { $0.contains("hang") } }).results
    #expect(Date.now.timeIntervalSince(began) < 15)  // As long as the step could take.
    #expect(results.isStopped && !results.hasPassed)
    #expect(results.tests.map(\.state) == [.stopped, .stopped])
    #expect(results.tests[0].steps.map(\.state) == [.passed])
    #expect(results.tests[0].error == nil)
    #expect(stage.calls.suffix(4) == [
      #"runner {"do":"clean"}"#, "simctl terminate \(Stage.udid) dev.example.app", #"runner {"do":"ended","timeout":10}"#, #"runner {"do":"quit"}"#,
    ])
  }

  /// The build of the runner, and a `simctl` that does not come to its end.
  @Test(arguments: ["hangs-build", "hangs-install", "hangs-launch"]) func aStopEndsWhateverTheRunWaitsFor(_ hang: String) throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.write("", to: hang)
    try stage.test("1", [tap("home.play")])
    let word = hang.dropFirst("hangs-".count), began = Date.now
    let results = try stage.perform(isStopped: { stage.calls.contains { $0.split(separator: " ")[1] == word } }).results
    #expect(Date.now.timeIntervalSince(began) < 30)  // It hangs for 60 s.
    #expect(results.isStopped && results.tests.map(\.state) == [.stopped])
  }

  // MARK: Steps that the command performs

  @Test(arguments: [
    (["do": "open", "url": "nobody://home"], "nothing opens nobody://home"),
    (["do": "voiceOver", "reads": ["Play Button"]], #"VoiceOver reads ["Welcome Heading","Play Button"]"#),
    (["do": "store.expect", "owned": ["app.lifetime"], "timeout": 0.1], "the store has owned: none"),
  ] as [(JSON, String)]) func aStepThatFailsSaysWhy(_ step: JSON, _ says: String) throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [step], Stage.store)
    let test = try stage.perform().results.tests[0]
    #expect(test.steps.first?.error == says)
  }

  /// The runner reads the screen once more when the list differs.
  @Test func anAnnouncementAmongTheElementsDoesNotCount() throws {
    let stage = try Stage()
    defer { stage.remove() }
    let step: JSON = ["do": "voiceOver", "reads": ["Welcome Heading", "Play Button"]]
    try stage.test("1", [step, step])
    #expect(try stage.perform().results.hasPassed)
    #expect(stage.calls.filter { $0.contains("reads") }.count == 3)
  }

  private static let bothWays = [
    "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait", "UIInterfaceOrientationLandscapeLeft"]
  ]

  /// The step that turns the device has the warning. When the test itself says how the device is held, its first step has it.
  @Test func anAppThatDoesNotTurnIsNoted() throws {
    let stage = try Stage(info: Self.bothWays)
    defer { stage.remove() }
    let turn: JSON = ["do": "rotate", "to": "landscape"], note = "The app did not turn with the device."
    try stage.test("1", [tap("home.play"), turn, tap("home.play")])
    try stage.test("2", [tap("warns"), tap("home.play")], ["launch": ["orientation": "landscape"]])
    func warnings() throws -> [[[String]]] { try stage.perform().results.tests.map { $0.steps.map { $0.warnings ?? [] } } }
    #expect(try warnings() == [[[], [], []], [["The audio session is activated on the main thread."], []]])
    try stage.write("", to: "no-turn")
    #expect(try warnings() == [[[], [note], []], [[note, "The audio session is activated on the main thread."], []]])
  }

  @Test func anAppThatAllowsOneWayNeedNotTurn() throws {
    let stage = try Stage(info: ["UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"]])
    defer { stage.remove() }
    try stage.write("", to: "no-turn")
    try stage.test("1", [["do": "rotate", "to": "landscape"]], ["launch": ["orientation": "landscape"]])
    #expect(try stage.perform().results.tests[0].steps[0].warnings == nil)
  }

  @Test(arguments: [
    ("iOS-27-2", "This simulator does not turn. An iPhone Duo's turns with iOS 27.3 and later, or with --control."),
    ("iOS-27-3", "The app did not turn with the device."),
  ]) func aSimulatorThatDoesNotTurnIsNamed(_ runtime: String, _ note: String) throws {
    let stage = try Stage(model: "iPhone Duo", runtime: runtime, info: Self.bothWays)
    defer { stage.remove() }
    try stage.write("", to: "no-turn")
    try stage.test("1", [["do": "rotate", "to": "landscape"]])
    #expect(try stage.perform().results.tests[0].steps[0].warnings == [note])
  }

  @Test func aStepAfterTheAppsEndNamesIt() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [["do": "end"], ["do": "return"]])
    #expect(try stage.perform().results.tests[0].error == "step 2, Come back to the app: the app does not run")
  }

  @Test func theStoreHasWhatTheStepNames() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.write(#"[{"product":"app.lifetime","isPurchased":true,"isRefunded":false,"isPending":false,"renews":false,"purchased":0}]"#, to: "transactions.json")
    try stage.test("1", [["do": "store.expect", "owned": ["app.lifetime"], "renews": false, "pending": []]], Stage.store)
    #expect(try stage.perform().results.hasPassed)
  }

  @Test func aSimulatorWithoutStoreTestingIsNamed() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.write("", to: "no-store")
    try stage.test("1", [tap("home.play")], Stage.store)
    #expect(try stage.perform().results.tests[0].error == "StoreKit testing does not work on the iOS 27.2 simulator. Install a newer iOS simulator in Xcode")
  }

  // MARK: The app as it runs

  @Test func anAttachedAppIsNeitherInstalledNorEnded() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [tap("home.play")])
    #expect(throws: Refusal.self) { try stage.run(.running(Stage.bundle)) }
    let simulator = try stage.simulator
    try simulator.install(try App(stage.app))
    #expect(throws: Refusal.self) { try stage.run(.running(Stage.bundle)) }
    let pid = try simulator.launch(Stage.bundle, [], log: STDERR_FILENO), before = stage.calls.count
    #expect(try stage.perform(.running(Stage.bundle)).results.hasPassed)
    let calls = stage.calls.dropFirst(before)
    #expect(!calls.contains { $0.contains("install ") || $0.contains("launch --") || $0.contains("terminate") || $0.contains("clean") })
    #expect(Program.isAlive(pid))
    simulator.end(Stage.bundle)
  }

  @Test func whatAnAttachedTestTurnsOnGoesOffAfterIt() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [["do": "voiceOver.on"], tap("home.play")])
    let simulator = try stage.simulator
    try simulator.install(try App(stage.app))
    _ = try simulator.launch(Stage.bundle, [], log: STDERR_FILENO)
    #expect(try stage.perform(.running(Stage.bundle)).results.hasPassed)
    #expect(stage.calls.suffix(2) == [#"runner {"do":"voiceOver.off"}"#, #"runner {"do":"quit"}"#])
    simulator.end(Stage.bundle)
  }

  /// A test that goes on with the app as it runs, and one whose store begins before the launch.
  @Test func aTestIsSkippedInTheOtherKindOfRun() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [tap("home.play")], ["start": "running"])
    try stage.test("2", [tap("home.play")], Stage.store)
    let installed = try stage.perform().results.tests
    #expect(installed.map(\.state) == [.skipped, .passed])
    #expect(installed[0].error == "for --attach only: it goes on with the app as it runs")
    _ = try stage.simulator.launch(Stage.bundle, [], log: STDERR_FILENO)
    let attached = try stage.perform(.running(Stage.bundle)).results.tests
    #expect(attached.map(\.state) == [.passed, .skipped])
    #expect(attached[1].error == "for --app only: its store begins before the app's launch")
    try stage.simulator.end(Stage.bundle)
  }

  // MARK: Runs that do not start

  @Test func nothingStartsWhenNoTestCanRun() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [["do": "store.confirm"]])
    try stage.test("2", [["do": "store.confirm"]], ["device": "ipad"])
    try stage.test("3", [["do": "home"]], ["store": [:]])
    let results = try stage.perform().results
    #expect(results.tests.map(\.state) == [.invalid, .skipped, .invalid])
    #expect(results.tests[2].error == "3.json /store: has no .storekit file: name it with `--storekit`, or as its `config`")
    #expect(stage.calls.isEmpty)
  }

  @Test func aRunnerThatDoesNotBuildEndsTheRun() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.write("", to: "no-build")
    try stage.test("1", [tap("home.play")])
    let refusal = #expect(throws: Refusal.self) { try stage.perform() }
    #expect(refusal?.text.hasPrefix("the runner does not build with Xcode 0A0. ") == true)
    #expect(refusal?.text.hasSuffix("Runner.swift:1:1: error: the stub does not build") == true)
  }

  @Test func aSimulatorHasOneRunAtATime() throws {
    let stage = try Stage()
    defer { stage.remove() }
    let first = try stage.run()
    let refusal = #expect(throws: Refusal.self) { try stage.run(cache: "another cache") }
    #expect(refusal?.text == "another run uses Stub")
    withExtendedLifetime(first) {}
  }

  /// A run notes its `xcodebuild` in the lock's file, and the next one waits for the process that is named there.
  @Test func aRunThatEndedLeavesNothingToWaitFor() throws {
    let stage = try Stage()
    defer { stage.remove() }
    func noted() -> String? { try? String(contentsOf: stage.root.appending(path: "device/tmp/e2e.lock"), encoding: .utf8) }
    try stage.test("1", [tap("home.play")])
    var seen: [String] = []
    try stage.perform(isStopped: { seen.append(noted() ?? ""); return false })
    #expect(seen.contains { Int32($0) != nil })
    #expect(noted() == "")
  }

  /// A run replaces the folders of its tests.
  @Test func aRunTakesNoFolderWithOtherFiles() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [tap("home.play")])
    try stage.write("mine", to: "out/1/letter.txt")
    let refusal = #expect(throws: Refusal.self) { try stage.run() }
    #expect(refusal?.text == "\(stage.out.path) holds other files: name a new folder with --out")
    #expect(FileManager.default.fileExists(atPath: stage.out.appending(path: "1/letter.txt").path))

    try FileManager.default.removeItem(at: stage.out)
    try stage.write("", to: "out/.DS_Store")
    // Before the first test, so that the folder of a run that was killed is known for one.
    var isWritten = false
    for _ in 1...2 {
      try stage.perform(report: { if case .began = $0 { isWritten = FileManager.default.fileExists(atPath: stage.out.appending(path: "result.json").path) } })
      #expect(isWritten)
    }
  }

  @Test func theRunnerOfASecondXcodeStaysInTheCache() throws {
    let stage = try Stage()
    defer { stage.remove() }
    func runner(_ letter: String, usedAt date: Date? = nil) throws -> URL {
      let folder = "cache/runner-9Z9-\(String(repeating: letter, count: 12))"
      try stage.write("", to: "\(folder)/lock")
      if let date {
        try stage.write("", to: "\(folder)/built")
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: stage.root.appending(path: "\(folder)/built").path)
      }
      return stage.root.appending(path: folder)
    }
    let old = try runner("a", usedAt: .now - 200), other = try runner("b", usedAt: .now - 100), ended = try runner("c"), building = try runner("d")
    try stage.write("mine", to: "cache/runner-notes/a.txt")
    let lock = open(building.appending(path: "lock").path, O_RDWR)
    defer { close(lock) }
    #expect(flock(lock, LOCK_EX) == 0)

    try stage.test("1", [tap("home.play")])
    try stage.perform()
    let left = try FileManager.default.contentsOfDirectory(atPath: stage.root.appending(path: "cache").path)
    #expect(left.count == 4 && left.contains("runner-notes") && left.contains { $0.hasPrefix("runner-0A0-") })
    #expect(left.contains(other.lastPathComponent) && left.contains(building.lastPathComponent))
    #expect(!left.contains(old.lastPathComponent) && !left.contains(ended.lastPathComponent))
  }

  @Test func onlyABootedSimulatorIsTaken() throws {
    let off = try Stage(state: "Shutdown"), watch = try Stage(family: "Apple Watch"), stage = try Stage()
    defer { [off, watch, stage].forEach { $0.remove() } }
    #expect(#expect(throws: Refusal.self) { try off.simulator }?.text == "the simulator Stub is not booted: xcrun simctl bootstatus \(Stage.udid) -b")
    #expect(#expect(throws: Refusal.self) { try watch.simulator }?.text == "Stub is no iPhone and no iPad")
    #expect(#expect(throws: Refusal.self) { try Simulator("x", simctl: stage.xcode.simctl) }?.text == "there is no simulator x: xcrun simctl list devices")
    let simulator = try stage.simulator
    #expect((simulator.name, simulator.model, simulator.system, simulator.device) == ("Stub", "iPhone 17", "iOS 27.2", .iphone))
  }

  /// Xcode names a runtime that a single model runs after this model.
  @Test func theSystemsVersionStandsBeforeTheModel() throws {
    let stage = try Stage(runtime: "iOS-27-2-iPhone19-4")
    defer { stage.remove() }
    #expect(try stage.simulator.system == "iOS 27.2")
  }
}
