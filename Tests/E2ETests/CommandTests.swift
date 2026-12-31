// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation
import Testing

@testable import E2ERun

/// The program itself: what it prints, and its exit status.
@Suite struct CommandTests {
  private final class Here {}

  private func e2e(_ words: String...) throws -> Program.Answer {
    try Program.call(Bundle(for: Here.self).bundleURL.deletingLastPathComponent().appending(path: "e2e").path, words)
  }

  /// As the command writes it: `/tmp` for a checkout in `/private/tmp`.
  private static let sample = repository.appending(path: "Sample").standardizedFileURL.path

  @Test func checkPrintsTheTestsAndWhatIsWrong() throws {
    let all = try e2e("check", "--tests", "\(Self.sample)/failing")
    #expect(all.status == 0)
    #expect(all.text == """
      app-in-the-background      Fails: a step looks into the app while it is in the background
      crash                      Fails: the app ends in a step
      crash-in-an-optional-step  Fails: the app ends in a step that may fail
      hang                       Fails: the app stops answering in a step
      works-after-the-others     Passes: the runner goes on after the tests before it
      wrong-text                 Fails: the greeting names another person

      6 tests, no errors

      """)

    let one = try e2e("check", "\(Self.sample)/e2e/free-week-ends.json")
    #expect(one.status == 0)
    #expect(one.text == """
      free-week-ends  The free week ends after the customer stopped the renewal
          A subscription renews every 900 s
          Buy monthly outside the app
          Sign in as Ann
            Type “Ann” into signin.name
            Tap signin.continue
            home.greeting shows “Hello, Ann”
          home.access has the value “subscribed”
          The customer owns monthly, the subscription renews
          Stop the renewal of monthly
          No subscription renews
          End monthly
          Go to the Home Screen
          Come back to the app
          home.access has the value “none”

      1 test, no errors

      """)
  }

  @Test func checkFailsForAnError() throws {
    let scratch = try Scratch(["a.json": ["schema": "e2e/1.0", "title": "A", "steps": [["do": "fly"], ["do": "pause", "seconds": 1]]]])
    defer { scratch.remove() }
    let answer = try e2e("check", "--tests", scratch.url.path)
    #expect(answer.status == 1)
    #expect(answer.text.contains("a.json /steps/0/do error: is not a verb. The verbs: use, tap,"))
    #expect(answer.text.hasSuffix("\n1 test, 1 error\n"))

    let listing = try JSON(Data(try e2e("check", "--tests", scratch.url.path, "--json").text.utf8))
    #expect(listing["schema"] == "e2e-check/1.0")
    let test = try #require(listing["tests"]?.array?.first)
    #expect((test["id"], test["canRun"], test["hasStore"], test["isFresh"]) == ("a", false, false, true))
    #expect(test["steps"]?.array?.map { $0["says"] } == ["Wait 1 s"])
    #expect(test["findings"]?.array?.map { $0["severity"] } == ["error", "note"])
  }

  /// What other programs read to say why a test does not run on a device.
  @Test func theListingSaysWhichDeviceATestIsFor() throws {
    func test(_ launch: JSON, _ step: JSON) -> JSON { ["schema": "e2e/1.1", "title": "A", "launch": launch, "steps": [step]] }
    let scratch = try Scratch([
      "folds.json": test([:], ["do": "fold", "to": "open"]), "home.json": test([:], ["do": "home"]),
      "may-fold.json": test([:], ["do": "fold", "to": "open", "optional": true]), "pose.json": test(["pose": "halfOpen"], ["do": "home"]),
      "voice.json": test(["voiceOver": true], ["do": "home"]),
    ])
    defer { scratch.remove() }
    let listing = try JSON(Data(try e2e("check", "--tests", scratch.url.path, "--json").text.utf8))
    #expect(listing["tests"]?.array?.map { [$0["id"], $0["pose"], $0["folds"], $0["isForCover"]] } == [
      ["folds", nil, true, false], ["home", nil, false, false], ["may-fold", nil, false, false], ["pose", "halfOpen", true, false],
      ["voice", nil, false, true],
    ])
    #expect(try e2e("check", "--tests", scratch.url.path).text == """
      folds     A  (iPhone Duo only)
      home      A
      may-fold  A
      pose      A  (iPhone Duo only)
      voice     A

      5 tests, no errors

      """)
  }

  @Test func checkReadsTheTestsAsARunWithThisPose() throws {
    let (closed, open) = (try e2e("check", "\(Self.sample)/e2e/sideways.json"), try e2e("check", "\(Self.sample)/e2e/sideways.json", "--pose", "open"))
    #expect(closed.text.contains("\n    The app has turned: its window is wider than high\n"))
    #expect(open.text.contains("\n    The app has turned: on the inner screen its window is higher than wide\n"))
  }

  @Test func theSchemaAndTheReferenceAreTheCommittedOnes() throws {
    try Golden.compare(e2e("schema").text, with: "Schema/e2e-1.1.schema.json")
    try Golden.compare(e2e("reference").text, with: "docs/reference.md")
  }

  @Test(arguments: [
    ([], "e2e: say what to do"), (["fly"], "e2e: fly is not a command"), (["check", "--fast"], "e2e: --fast is not an option here"),
    (["check", "--tests"], "e2e: --tests needs a value"), (["check", "--device", "watch"], "e2e: --device is iphone or ipad"),
    (["check", "--pose", "half"], "e2e: --pose is closed, halfOpen or open"),
    (["check", "--device", "ipad", "--pose", "open"], "e2e: --pose is for an iPhone Duo"),
    (["check", "--tests", "/none"], "e2e: there is no folder /none: name the folder of the tests with --tests"),
    (["check", "--tests", "\(sample)/LICENSE"], "e2e: there is no folder \(sample)/LICENSE: name the folder of the tests with --tests"),
    (["check", "--tests", "\(sample)/failing", "\(sample)/e2e/hang.json"],
      "e2e: there is no test \(sample)/e2e/hang.json in \(sample)/failing. The tests: app-in-the-background, crash, crash-in-an-optional-step, hang, works-after-the-others, wrong-text"),
    (["check", "--tests", "\(sample)/failing", "x"], "e2e: there is no test x in \(sample)/failing. The tests: app-in-the-background, crash, crash-in-an-optional-step, hang, works-after-the-others, wrong-text"),
    (["run"], "e2e: name a booted simulator with --udid: xcrun simctl list devices booted"),
    (["run", "--udid", "x"], "e2e: name the app with --app, or the one that runs with --attach"),
    (["run", "--udid", "x", "--app", "x", "--pictures", "gif"], "e2e: --pictures is png or jpeg"),
  ] as [([String], String)]) func aCallThatIsNotUnderstoodSaysWhy(_ words: [String], _ says: String) throws {
    let answer = try Program.call(Bundle(for: Here.self).bundleURL.deletingLastPathComponent().appending(path: "e2e").path, words)
    #expect(answer.status == 2 && answer.text.isEmpty)
    #expect(answer.error == "\(says)\ne2e --help says how it is called.")
  }

  @Test func aProgramReadsWhyNothingStarted() throws {
    let answer = try e2e("run", "--json", "--udid", "x")
    #expect(answer.status == 2)
    #expect(try JSON(Data(answer.text.utf8)) == ["event": "refused", "error": "name the app with --app, or the one that runs with --attach"])
  }
}
