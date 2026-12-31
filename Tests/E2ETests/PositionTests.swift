// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation
import Testing

@testable import E2ERun

/// How the device is held, and how far an iPhone Duo is open.
@Suite struct PositionTests {
  private static let folding = "This simulator folds with Xcode 27.3 and iOS 27.3 or later, or with --control"

  /// An iPhone Duo. With iOS 27.3 XCTest moves its hinge, and the runner says where it is.
  private func duo(angle: Int? = 0, screen: String = "cover", ways: [String] = []) throws -> Stage {
    let info = ways.isEmpty ? [:] : ["UISupportedInterfaceOrientations": ways.map { "UIInterfaceOrientation\($0)" }]
    let stage = try Stage(model: "iPhone Duo", runtime: angle == nil ? "iOS-27-2-iPhone19-4" : "iOS-27-3", info: info)
    try stage.write((angle.map { #","angle":\#($0)"# } ?? "") + #","screen":"\#(screen)""#, to: "hello")
    return stage
  }

  /// What moved the device, when the runner's own screen came to the front, and the launches between. `sees` is the runner's look after somebody
  /// else moved the device.
  private func moves(_ stage: Stage) throws -> [String] {
    try stage.calls.compactMap { call in
      if call.hasPrefix("simctl launch") { return "launch" }
      if call.hasPrefix("control") { return call.replacing("\(Stage.udid) ", with: "") }
      guard call.hasPrefix("runner"), let line = try JSON(Data(call.dropFirst("runner".count).utf8)).object else { return nil }
      guard let verb = line["do"]?.string, ["fold", "rotate", "front"].contains(verb) else { return nil }
      let who = [line["isTent"] == true ? "tent" : nil, line["isMoved"] == true ? "sees" : nil]
      let words = who + [verb, line["angle"]?.number?.plain, line["screen"]?.string, line["to"]?.string]
      return words.compactMap { $0 }.joined(separator: " ")
    }
  }

  private static func fold(_ to: String) -> JSON { ["do": "fold", "to": .string(to)] }
  private static func launch(_ keys: [String: JSON]) -> [String: JSON] { ["launch": .object(keys)] }

  // MARK: Poses

  /// XCTest turns the device before it folds it: after a fold its turn can wait for a minute. Half open is reached from fully open while nobody
  /// knows how far the device is open, at the start of the run and after a step with an `angle`. There a turn says that it can be a tent.
  @Test func eachTestStartsInItsPose() throws {
    let stage = try duo()
    defer { stage.remove() }
    try stage.test("1", [tap("home.play")])
    try stage.test("2", [Self.fold("closed")], Self.launch(["pose": "open"]))
    try stage.test("3", [["do": "fold", "angle": 45]], Self.launch(["pose": "halfOpen"]))
    try stage.test("4", [tap("home.play")], Self.launch(["pose": "halfOpen"]))
    #expect(try stage.perform().results.hasPassed)
    #expect(try moves(stage) == [
      "tent rotate portrait", "front", "fold 0 cover", "launch", "sees fold cover",
      "rotate portrait", "front", "fold 180 inner", "launch", "sees fold inner", "fold 0 cover",
      "rotate portrait", "front", "fold 90 inner", "launch", "sees fold inner", "fold 45",
      "tent rotate portrait", "front", "fold 180 inner", "fold 90 inner", "launch", "sees fold inner",
    ])
  }

  /// A simulator can stay between its two screens until the hinge goes back and comes again.
  @Test func aFoldThatChangesNothingIsDoneOnceMore() throws {
    let stage = try duo()
    defer { stage.remove() }
    let remark = "The simulator did not change its screen at first. The device was folded back and once more."
    try stage.test("1", [tap("home.play"), Self.fold("open"), tap("home.play")])
    try stage.write("", to: "stuck")
    #expect(try stage.perform().results.tests[0].steps.map(\.warnings) == [nil, [remark], nil])
    #expect(try moves(stage).suffix(3) == ["fold 180 inner", "fold 0", "fold 180 inner"])
    try stage.write("", to: "stays-closed")
    #expect(try stage.perform().results.tests[0].error == "step 2, Open the device: the cover screen is still lit after 30 s")
  }

  /// The one of the run, for the tests that do not say it.
  @Test func aRunHasAPose() throws {
    let stage = try duo()
    defer { stage.remove() }
    try stage.test("1", [tap("home.play")])
    try stage.test("2", [tap("home.play")], Self.launch(["pose": "closed"]))
    let (results, events) = try stage.perform(pose: .open)
    #expect(results.hasPassed && results.simulator.pose == .open)
    #expect(events.contains { if case .ready(let place, _) = $0 { place.pose == .open } else { false } })
    #expect(try moves(stage).filter { $0.contains("fold") } == ["fold 180 inner", "sees fold inner", "fold 0 cover", "sees fold cover"])
    let file = try String(contentsOf: stage.out.appending(path: "result.json"), encoding: .utf8)
    #expect(try JSON(Data(file.utf8))["simulator"]?["pose"] == "open")
  }

  @Test func onlyAnIPhoneDuoHasAPose() throws {
    let stage = try Stage()
    defer { stage.remove() }
    try stage.test("1", [tap("home.play"), ["do": "fold", "to": "open", "optional": true]])
    try stage.test("2", [Self.fold("open")])
    try stage.test("3", [tap("home.play")], Self.launch(["pose": "closed"]))
    let results = try stage.perform().results
    #expect(results.simulator.pose == nil)
    #expect(results.tests.map(\.state) == [.passed, .skipped, .skipped])
    #expect(results.tests[0].steps.map(\.error) == [nil, "iPhone 17 does not fold"])
    #expect(results.tests[1...].map(\.error) == ["for iPhone Duo only", "for iPhone Duo only"])
    #expect(try moves(stage) == ["rotate portrait", "launch"])
  }

  /// The runner cannot use VoiceOver on the inner screen.
  @Test func aTestWithVoiceOverIsForTheCover() throws {
    let stage = try duo()
    defer { stage.remove() }
    try stage.test("1", [["do": "voiceOver.on"]])
    try stage.test("2", [tap("home.play")], Self.launch(["voiceOver": true, "pose": "closed"]))
    let tests = try stage.perform(pose: .open).results.tests
    #expect(tests.map(\.state) == [.skipped, .passed])
    #expect(tests[0].error == Test.coverOnly)
  }

  /// An app that runs already keeps the device as it is, unless the run names a pose.
  @Test(arguments: [(180, "inner", Pose.open), (90, "inner", .halfOpen), (30, "cover", .closed)]) func anAttachedRunSaysWhatItFound(
    _ angle: Int, _ screen: String, _ pose: Pose
  ) throws {
    let stage = try duo(angle: angle, screen: screen)
    defer { stage.remove() }
    try stage.test("1", [tap("home.play")])
    let simulator = try stage.simulator
    try simulator.install(try App(stage.app))
    _ = try simulator.launch(Stage.bundle, [], log: STDERR_FILENO)
    defer { simulator.end(Stage.bundle) }
    #expect(try stage.perform(.running(Stage.bundle)).results.simulator.pose == pose)
    #expect(try moves(stage) == ["launch"])
    #expect(try stage.perform(.running(Stage.bundle), pose: .open).results.simulator.pose == .open)
    #expect(try moves(stage) == ["launch", "fold 180 inner", "sees fold inner"])
  }

  // MARK: A program that moves the device

  /// It is called for what the device does not have yet: each call can take seconds. It turns the device after the fold, because AXe goes by
  /// what the lit screen shows.
  @Test func anotherProgramMovesTheDevice() throws {
    let stage = try duo(angle: nil)
    defer { stage.remove() }
    try stage.test("1", [tap("home.play")])
    try stage.test("2", [["do": "rotate", "to": "landscape"], Self.fold("halfOpen")], Self.launch(["pose": "open"]))
    try stage.test("3", [["do": "fold", "angle": 90]], Self.launch(["pose": "halfOpen", "orientation": "landscapeLeft"]))
    try stage.test("4", [tap("home.play")], Self.launch(["pose": "halfOpen"]))
    #expect(try stage.perform(isControlled: true).results.hasPassed)
    #expect(try moves(stage) == [
      "front", "control fold 0", "sees fold 0 cover", "control rotate portrait", "sees rotate portrait", "launch", "sees fold cover",
      "sees rotate portrait",
      "front", "control fold 180", "sees fold 180 inner", "sees rotate portrait", "launch", "sees fold inner", "sees rotate portrait",
      "control rotate landscapeLeft", "sees rotate landscapeLeft", "control fold 90", "sees fold 90 inner",
      "sees rotate landscapeLeft", "launch", "sees fold inner", "sees rotate landscapeLeft", "control fold 90", "sees fold 90",
      "front", "control fold 180", "sees fold 180 inner", "control fold 90", "sees fold 90 inner", "control rotate portrait", "sees rotate portrait",
      "launch", "sees fold inner", "sees rotate portrait",
    ])
  }

  /// AXe turns the device by what the screen shows, and the Home Screen before the launch can stand otherwise than the device.
  @Test func anAppThatStandsOtherwiseIsTurnedOnceMore() throws {
    let stage = try duo(angle: nil, ways: ["Portrait", "LandscapeLeft"])
    defer { stage.remove() }
    try stage.test("1", [tap("home.play")])
    try stage.write("", to: "no-turn")
    #expect(try stage.perform(isControlled: true).results.tests[0].steps.map(\.warnings) == [["The app did not turn with the device."]])
    #expect(try moves(stage).suffix(4) == ["sees fold cover", "sees rotate portrait", "control rotate portrait", "sees rotate portrait"])
  }

  /// `hinge` can say that all is well when the device has not turned. An app that allows only one way stays as it was.
  @Test(arguments: [(["Portrait", "LandscapeLeft"], 2), (["Portrait"], 1)]) func aTurnThatGotLostIsDoneOnceMore(_ ways: [String], _ calls: Int) throws {
    let stage = try duo(angle: nil, ways: ways)
    defer { stage.remove() }
    try stage.test("1", [["do": "rotate", "to": "landscape"]])
    try stage.write("", to: "lost-turn")
    #expect(try stage.perform(isControlled: true).results.tests[0].steps.map(\.warnings) == [nil])
    #expect(try moves(stage).filter { $0 == "control rotate landscapeLeft" }.count == calls)
  }

  /// Where XCTest moves the device itself, nobody else is asked.
  @Test func anotherProgramIsForWhatXcodeCannotDo() throws {
    let stage = try duo()
    defer { stage.remove() }
    try stage.test("1", [Self.fold("open"), ["do": "rotate", "to": "landscape"]])
    #expect(try stage.perform(isControlled: true).results.hasPassed)
    #expect(try moves(stage) == [
      "tent rotate portrait", "front", "fold 0 cover", "launch", "sees fold cover", "fold 180 inner", "rotate landscape",
    ])
  }

  @Test func aProgramThatDoesNotMoveTheDeviceIsNamed() throws {
    let stage = try duo(angle: nil)
    defer { stage.remove() }
    try stage.test("1", [Self.fold("open")])
    try stage.write("", to: "stays-closed")
    #expect(try stage.perform(isControlled: true).results.tests[0].error == "step 1, Open the device: the cover screen is still lit after 30 s")
    try stage.write("", to: "no-control")
    let test = try stage.perform(isControlled: true).results.tests[0]
    #expect(test.error == "control fold 0: the device has no hinge" && test.steps.isEmpty)
    #expect(try moves(stage).last == "control fold 0")
  }

  @Test func aStopEndsTheProgram() throws {
    let stage = try duo(angle: nil)
    defer { stage.remove() }
    try stage.test("1", [tap("home.play")])
    try stage.write("", to: "hangs-control")
    let began = Date.now
    let results = try stage.perform(isControlled: true, isStopped: { stage.calls.contains { $0.hasPrefix("control") } }).results
    #expect(Date.now.timeIntervalSince(began) < 30)  // It hangs for 60 s.
    #expect(results.isStopped && results.tests.map(\.state) == [.stopped])
  }

  @Test func onlyAProgramCanBeTheControl() throws {
    let stage = try Stage()
    defer { stage.remove() }
    for name in ["none", "list.json", "App.app"] {
      let refusal = #expect(throws: Refusal.self) { try Control(stage.root.appending(path: name)) }
      #expect(refusal?.text.hasSuffix("/\(name) is not a program: --control needs one that can be started") == true)
    }
  }

  // MARK: Nobody moves the device

  /// Somebody may have opened it by hand. So a test that starts open or closed begins, and the screen that is lit decides.
  @Test func withoutAWayToFoldTheScreenDecides() throws {
    let stage = try duo(angle: nil)
    defer { stage.remove() }
    try stage.test("1", [tap("home.play")])
    try stage.test("2", [tap("home.play")], Self.launch(["pose": "open"]))
    try stage.test("3", [tap("home.play")], Self.launch(["pose": "halfOpen"]))
    try stage.test("4", [Self.fold("open")])
    let tests = try stage.perform().results.tests
    #expect(tests.map(\.error) == [nil, nil, Self.folding, "step 1, Open the device: \(Self.folding)"])
    try stage.write("", to: "stays-closed")
    #expect(try stage.perform().results.tests[1].error == "the cover screen is still lit after 10 s. \(Self.folding)")
  }

  // MARK: How it is held

  /// The inner screen is wider than high while the device is held upright, for an app that allows only sideways too.
  @Test(arguments: [(Pose.closed, "landscape"), (.open, "portrait"), (.halfOpen, "portrait")]) func aSidewaysAppIsHeldForItsScreen(
    _ pose: Pose, _ way: String
  ) throws {
    let stage = try duo(ways: ["LandscapeLeft", "LandscapeRight"])
    defer { stage.remove() }
    try stage.test("1", [tap("home.play")])
    #expect(try stage.perform(pose: pose).results.hasPassed)
    #expect(try moves(stage).filter { $0.contains("rotate") } == ["tent rotate \(way)"])
  }

  /// There every app turns, whatever its `Info.plist` allows.
  @Test func anAppThatDoesNotTurnOnTheInnerScreenIsNoted() throws {
    let stage = try duo(ways: ["Portrait"])
    defer { stage.remove() }
    try stage.write("", to: "no-turn")
    let turn: JSON = ["do": "rotate", "to": "landscape"]
    try stage.test("1", [turn, Self.fold("open"), turn])
    #expect(try stage.perform().results.tests[0].steps.map(\.warnings) == [nil, nil, ["The app did not turn with the device."]])
  }

  /// The cover screen of a tent takes the other one of the two sideways ways, and the runner has to know that it can be one.
  @Test func aTurnSaysThatTheDeviceCanStandAsATent() throws {
    let stage = try duo()
    defer { stage.remove() }
    let turn: JSON = ["do": "rotate", "to": "landscapeRight"]
    try stage.test("1", [turn, ["do": "fold", "angle": 30], turn], Self.launch(["pose": "open"]))
    #expect(try stage.perform().results.hasPassed)
    #expect(try moves(stage).suffix(3) == ["rotate landscapeRight", "fold 30", "tent rotate landscapeRight"])
  }
}
