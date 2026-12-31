// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import Testing

@testable import E2EFormat

/// A file of the format, without the keys that every one has.
private func file(_ title: String = "A test", _ keys: [String: JSON] = [:], steps: [JSON] = [["do": "home"]]) -> JSON {
  .object(["schema": "e2e/1.1", "title": .string(title), "steps": .array(steps)].merging(keys) { $1 })
}

private func settings(_ keys: [String: JSON]) -> JSON { .object(["schema": "e2e/1.1"].merging(keys) { $1 }) }

/// The folder with these files, or a folder in it.
private func read(_ files: [String: JSON], _ path: String = "", device: Device = .iphone, pose: Pose = .closed) throws -> TestFolder {
  let scratch = try Scratch(files)
  defer { scratch.remove() }
  return TestFolder(scratch.url.appending(path: path), device: device, pose: pose)
}

extension TestFolder {
  fileprivate subscript(_ id: String) -> E2EFormat.Test? { tests.first { $0.id == id } }

  /// "test.json /steps/0 error: …", of the folder and its tests.
  fileprivate var said: [String] {
    (findings + tests.flatMap(\.findings)).map { "\($0.file.lastPathComponent) \($0.pointer) \($0.severity.rawValue): \($0.text)" }
  }
}

@Suite struct FolderTests {
  // MARK: Reading

  @Test func testsAreInTheOrderOfTheirNames() throws {
    let folder = try read(["b.json": file("B"), "a-10.json": file("Ten"), "a-2.json": file("Two"), "shared/x.json": file("Shared")])
    #expect(folder.tests.map(\.id) == ["a-2", "a-10", "b"])
    #expect(folder.tests.map(\.title) == ["Two", "Ten", "B"])
    #expect(folder.said.isEmpty)
  }

  /// The name of a test is the name of its results' folder too, and `..` would be the folder above.
  @Test func hiddenFilesAreNoTests() throws {
    let folder = try read(["a.json": file(), "...json": file(), "..json": file(), "._a.json": file(), ".b.json": file()])
    #expect(folder.tests.map(\.id) == ["a"])
  }

  /// So several apps can have one folder of tests.
  @Test func theFolderCanBeALink() throws {
    let scratch = try Scratch(["common/a.json": file("A")])
    defer { scratch.remove() }
    let link = scratch.url.appending(path: "e2e")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: scratch.url.appending(path: "common"))
    #expect(TestFolder(link).tests.map(\.file.path) == [link.appending(path: "a.json").path])
  }

  @Test func aTestHasTheKeysOfItsFile() throws {
    let folder = try read([
      "all.json": file(
        "All", ["about": "Why", "target": "App", "device": "ipad", "launch": ["language": "de"], "store": ["config": "/App.storekit", "storefront": "DEU"]],
        steps: [tap("a")]),
      "running.json": file("Running", ["start": "running"]),
    ])
    let all = try #require(folder["all"]), running = try #require(folder["running"])
    #expect((all.about, all.target, all.device) == ("Why", "App", .ipad))
    #expect(all.launch == ["language": "de"])
    #expect(all.store == ["config": "/App.storekit", "storefront": "DEU"])
    #expect(all.isFresh)
    #expect(running.store == nil && running.device == nil && !running.isFresh && running.canRun)
  }

  @Test(arguments: [
    ([:], [["do": "home"]], false, false), (["launch": ["pose": "closed"]], [["do": "home"]], true, false), ([:], [["do": "fold", "to": "open"]], true, false),
    ([:], [["do": "fold", "angle": 30, "optional": true]], false, false), (["launch": ["voiceOver": true]], [["do": "home"]], false, true),
    ([:], [["do": "voiceOver.on"]], false, true), ([:], [["do": "voiceOver.off"]], false, false),
    (["launch": ["voiceOver": true, "pose": "closed"]], [["do": "fold", "to": "closed"]], true, true),
  ] as [([String: JSON], [JSON], Bool, Bool)])
  func aTestSaysWhichDevicesItIsFor(_ keys: [String: JSON], _ steps: [JSON], _ folds: Bool, _ isForCover: Bool) throws {
    let folder = try read(["test.json": file("A", keys, steps: steps)]), test = try #require(folder["test"])
    #expect(folder.said.isEmpty)
    #expect((test.folds, test.isForCover) == (folds, isForCover))
  }

  // MARK: Shared steps and values

  @Test func useIsReplacedByTheSharedSteps() throws {
    let folder = try read([
      "settings.json": settings(["values": ["name": "Ann", "door": "front"]]),
      "test.json": file(steps: [["do": "use", "steps": "enter", "with": ["name": "Bob"]], tap("${door}.close")]),
      "shared/enter.json": file("Enter as ${name}", steps: [["do": "use", "steps": "open"], ["do": "type", "on": ["id": "name"], "text": "${name}"]]),
      "shared/open.json": file("Open the door", steps: [tap("${door}.open")]),
    ])
    let test = try #require(folder["test"])
    #expect(folder.said.isEmpty)
    #expect(test.steps.map(\.says) == ["Tap front.open", "Type “Bob” into name", "Tap front.close"])
    #expect(test.steps.map(\.group) == ["Enter as Bob", "Enter as Bob", nil])
    #expect(test.steps.map { "\($0.file.lastPathComponent)\($0.pointer)" } == ["open.json/steps/0", "enter.json/steps/1", "test.json/steps/1"])
  }

  @Test func aDeviceCanHaveSharedStepsOfItsOwn() throws {
    let files: [String: JSON] = [
      "test.json": file(steps: [["do": "use", "steps": "touch"]]), "shared/touch.json": file(steps: [tap("small")]),
      "shared/touch.ipad.json": file(steps: [tap("large")]),
    ]
    let iPhone = try read(files, device: .iphone), iPad = try read(files, device: .ipad)
    #expect(iPhone["test"]?.steps.map(\.says) == ["Tap small"])
    #expect(iPad["test"]?.steps.map(\.says) == ["Tap large"])

    // A test for one kind of device has that one's steps wherever it is read.
    let own = try read(files.merging(["test.json": file("Own", ["device": "ipad"], steps: [["do": "use", "steps": "touch"]])]) { $1 }, device: .iphone)
    #expect(own["test"]?.steps.map(\.says) == ["Tap large"])
  }

  @Test func anOpenDeviceCanHaveSharedStepsOfItsOwn() throws {
    let use: [JSON] = [["do": "use", "steps": "touch"]]
    let files: [String: JSON] = [
      "any.json": file(steps: use), "closed.json": file("A", ["launch": ["pose": "closed"]], steps: use), "half.json": file("A", ["launch": ["pose": "halfOpen"]], steps: use),
      "ipad.json": file("A", ["device": "ipad"], steps: use), "shared/touch.json": file(steps: [tap("small")]), "shared/touch.open.json": file(steps: [tap("inner")]),
      "shared/touch.ipad.json": file(steps: [tap("large")]),
    ]
    let closed = try read(files), open = try read(files, pose: .open)
    #expect(closed.tests.map { $0.steps.map(\.says) } == [["Tap small"], ["Tap small"], ["Tap inner"], ["Tap large"]])
    #expect(open.tests.map { $0.steps.map(\.says) } == [["Tap inner"], ["Tap small"], ["Tap inner"], ["Tap large"]])
  }

  // MARK: Settings

  @Test func aFolderHasWhatItIncludesUnlessItHasItItself() throws {
    let folder = try read([
      "common/settings.json": settings(["values": ["door": "front", "name": "Ann"], "defaults": ["launch": ["language": "de", "region": "AT"]]]),
      "common/both.json": file("Common"), "common/common.json": file(steps: [["do": "use", "steps": "open"], ["do": "use", "steps": "close"]]),
      "common/shared/open.json": file(steps: [tap("${door}.open.common")]), "common/shared/close.json": file(steps: [tap("${door}.close.common")]),
      "app/settings.json": settings(["include": ["../common"], "values": ["door": "back"], "defaults": ["launch": ["language": "fr"]]]),
      "app/both.json": file("App", ["launch": ["appearance": "dark"]]), "app/shared/open.json": file(steps: [tap("${door}.open.${name}")]),
    ], "app")
    #expect(folder.said.isEmpty)
    #expect(folder.tests.map(\.id) == ["both", "common"])
    #expect(folder["both"]?.title == "App")
    #expect(folder["both"]?.launch == ["language": "fr", "region": "AT", "appearance": "dark"])
    #expect(folder["common"]?.launch == ["language": "fr", "region": "AT"])
    #expect(folder["common"]?.steps.map(\.says) == ["Tap back.open.Ann", "Tap back.close.common"])
  }

  @Test func aPackageOfTheAppCanHoldTheFolder() throws {
    let scratch = try Scratch([
      "build/SourcePackages/checkouts/Common/e2e/a.json": file("From the build"), "near/Tests/a.json": file("From a folder"),
      "app/settings.json": settings(["include": [["package": "common"]]]), "own/settings.json": settings(["include": [["package": "Common", "folder": "Tests"]]]),
    ])
    defer { scratch.remove() }
    let app = scratch.url.appending(path: "build/Build/Products/Debug-iphonesimulator/App.app")
    let built = TestFolder(scratch.url.appending(path: "app"), packages: Packages(checkouts: [Packages.ofBuild(of: app)]))
    #expect(built.tests.map(\.title) == ["From the build"])
    let named = TestFolder(scratch.url.appending(path: "own"), packages: Packages(named: ["Common": scratch.url.appending(path: "near")]))
    #expect(named.tests.map(\.title) == ["From a folder"])

    #expect(TestFolder(scratch.url.appending(path: "app")).said == [
      "settings.json /include/0 error: the package common is not here. Name the app's build with `--app`, its packages with `--packages`, or this one with `--package common=<folder>`"
    ])
  }

  @Test func aStoresDefaultsAreForTestsWithAStore() throws {
    let products: JSON = ["products": [["productID": "a"]]]
    let scratch = try Scratch([
      "e2e/settings.json": settings(["defaults": ["store": ["config": "../App.storekit", "dialogs": "on"]]]), "e2e/without.json": file("Without"),
      "e2e/with.json": file("With", ["store": ["dialogs": "off"]]), "e2e/own.json": file("Own", ["store": ["config": "Own.storekit"]]),
      "bare/test.json": file("Bare", ["store": [:]]), "App.storekit": products, "e2e/Own.storekit": products,
    ])
    defer { scratch.remove() }
    let app = scratch.url.appending(path: "App.storekit"), folder = TestFolder(scratch.url.appending(path: "e2e"))
    #expect(folder.said.isEmpty)
    #expect(folder["with"]?.store?["dialogs"] == "off")
    #expect(folder["with"]?.storekit?.path == app.path)
    #expect(folder["own"]?.store?["dialogs"] == "on")
    #expect(folder["own"]?.storekit?.path == scratch.url.appending(path: "e2e/Own.storekit").path)
    #expect(folder["without"]?.store == nil && folder["without"]?.storekit == nil)
    #expect(TestFolder(scratch.url.appending(path: "bare")).said == [
      "test.json /store error: has no .storekit file: name it with `--storekit`, or as its `config`"
    ])
    #expect(TestFolder(scratch.url.appending(path: "bare"), storekit: app)["test"]?.storekit?.path == app.path)
  }

  // MARK: What is wrong

  @Test(arguments: [
    (["schema": "e2e/1.0", "title": "A"], "test.json  error: has no `steps`"),
    (["schema": "e2e/1.0", "title": "A", "steps": []], "test.json /steps error: is not a list of steps"),
    (["schema": "e2e/1.0", "title": "A", "steps": [["do": "home"]], "tag": "x"], "test.json /tag error: is not a key here. The keys: schema, title, about, target, device, start, launch, store, steps"),
    (["schema": "e2e/1.7", "title": "A", "steps": [["do": "home"]]], "test.json /schema error: is e2e/1.7, and this command reads e2e/1.1. Update the command"),
    (["schema": "e2e/2.0", "title": "A", "steps": [["do": "home"]]], "test.json /schema error: is e2e/2.0, and this command reads e2e/1.1. Update the command"),
    (["schema": "e2e", "title": "A", "steps": [["do": "home"]]], "test.json /schema error: is not `e2e/1.1`"),
    (["schema": "e2e/1.0", "title": "A", "steps": [["do": "fold", "to": "open"]]],
      "test.json /steps/0/do error: `fold` came with e2e/1.1. Name this version as the file's `schema`"),
    (["schema": "e2e/1.0", "title": "A", "steps": [["do": "rotate", "to": "faceUp"]]],
      "test.json /steps/0/to error: `faceUp` came with e2e/1.1. Name this version as the file's `schema`"),
    (["schema": "e2e/1.0", "title": "A", "launch": ["pose": "open"], "steps": [["do": "home"]]],
      "test.json /launch/pose error: `pose` came with e2e/1.1. Name this version as the file's `schema`"),
    (["schema": "e2e/1.1", "title": "A", "launch": ["orientation": "faceUp"], "steps": [["do": "home"]]],
      "test.json /launch/orientation error: is not one of: portrait, landscape, landscapeLeft, landscapeRight, portraitUpsideDown"),
    (["schema": "e2e/1.1", "title": "A", "launch": ["pose": "open", "voiceOver": true], "steps": [["do": "home"]]],
      "test.json /launch/pose error: is `open`, and VoiceOver works on the cover screen only (iOS 27.3)"),
    (["schema": "e2e/1.1", "title": "A", "steps": [["do": "voiceOver.on"], ["do": "fold", "to": "closed"], ["do": "fold", "angle": 30]]],
      "test.json /steps/2 error: opens the device, and VoiceOver works on the cover screen only (iOS 27.3)"),
    (["schema": "e2e/1.0", "title": "A", "steps": [["do": "home"]], "launch": ["permissions": ["photo": "grant"]]],
      "test.json /launch/permissions/photo error: is not one of: all, calendar, contacts, contacts-limited, location, location-always, media-library, microphone, motion, photos, photos-add, reminders, siri"),
    (["schema": "e2e/1.0", "title": "A", "steps": [["do": "home"]], "launch": ["permissions": ["photos": "yes"]]],
      "test.json /launch/permissions/photos error: is not one of: grant, revoke, reset"),
    (["schema": "e2e/1.0", "title": "A", "steps": [["do": "use", "steps": "none"]]], "test.json /steps/0/steps error: there is no shared/none.json here or in an included folder"),
    (["schema": "e2e/1.0", "title": "A", "steps": [["do": "tap", "on": ["id": "${where}"]]]],
      "test.json /steps/0/on/id error: has no value for `${where}`: it comes from `with`, or from `values` in settings.json"),
    (["schema": "e2e/1.0", "title": "A", "steps": [["do": "store.refund", "product": "a"]]], "test.json /steps/0 error: needs a `store` in the test: `\"store\": {}`"),
    (["schema": "e2e/1.0", "title": "A", "start": "running", "store": [:], "steps": [["do": "home"]]],
      "test.json /store error: needs a `fresh` start: a store session begins before the app's launch"),
  ] as [(JSON, String)]) func aTestWithAnErrorSaysWhereAndWhat(_ test: JSON, _ says: String) throws {
    let folder = try read(["test.json": test])
    #expect(folder.said == [says])
    #expect(folder["test"]?.canRun == false)
  }

  @Test func aFileThatIsNoJSONSaysWhere() throws {
    let scratch = try Scratch()
    defer { scratch.remove() }
    try scratch.write("{ \"schema\": \"e2e/1.0\" \"title\": 1 }", to: "test.json")
    let folder = TestFolder(scratch.url)
    try #require(folder.said.count == 1)
    #expect(folder.said[0].hasPrefix("test.json  error: is not JSON: "))
    #expect(folder["test"]?.canRun == false)
  }

  /// A file names the version it needs, not the one of the test that uses it.
  @Test func sharedStepsNameAVersionOfTheirOwn() throws {
    let folder = try read([
      "test.json": ["schema": "e2e/1.0", "title": "A", "steps": [["do": "use", "steps": "new"], ["do": "use", "steps": "old"]]],
      "shared/new.json": file(steps: [["do": "fold", "to": "open"]]),
      "shared/old.json": ["schema": "e2e/1.0", "title": "B", "steps": [["do": "fold", "to": "open"]]],
    ])
    #expect(folder.said == ["old.json /steps/0/do error: `fold` came with e2e/1.1. Name this version as the file's `schema`"])
  }

  @Test func aPoseIsForOneTestOrForARun() throws {
    let folder = try read(["settings.json": settings(["defaults": ["launch": ["pose": "open"]]]), "test.json": file()])
    #expect(folder.said == [
      "settings.json /defaults/launch/pose error: is for one test: with it all tests of the folder are skipped on a device that does not fold. `--pose` is for a whole run"
    ])
  }

  @Test func foldersAndStepsThatIncludeThemselvesAreFound() throws {
    let folder = try read([
      "a/settings.json": settings(["include": ["../b"]]), "b/settings.json": settings(["include": ["../a", "../c"]]),
      "b/test.json": file(steps: [["do": "use", "steps": "x"]]), "b/shared/x.json": file(steps: [["do": "use", "steps": "y"]]),
      "b/shared/y.json": file(steps: [["do": "use", "steps": "x"]]),
    ], "a")
    let said = folder.said
    try #require(said.count == 3)
    #expect(said[0] == "settings.json /include/0 error: includes a folder that includes this one")
    #expect(said[1].hasPrefix("settings.json /include/1 error: there is no folder ") && said[1].hasSuffix("/c"))
    #expect(said[2] == "y.json /steps/0/steps error: uses itself")
  }

  @Test func aProductHasToBeInTheAppsFile() throws {
    let scratch = try Scratch([
      "App.storekit": [
        "products": [["productID": "app.lifetime"]], "subscriptionGroups": [["subscriptions": [["productID": "app.monthly"]]]],
        "nonRenewingSubscriptions": [["productID": "app.season"]],
      ],
      "test.json": file(
        "A", ["store": ["config": "App.storekit"]],
        steps: [
          ["do": "store.buy", "product": "app.monthly"], ["do": "store.buy", "product": "app.season"], ["do": "store.buy", "product": "app.weekly"],
          ["do": "store.expect", "owned": ["app.lifetime", "app.yearly"]],
        ]),
      "none.json": file("B", ["store": ["config": "None.storekit"]]),
    ])
    defer { scratch.remove() }
    let said = TestFolder(scratch.url).said
    try #require(said.count == 3)
    #expect(said[0].hasPrefix("none.json /store error: cannot read /") && said[0].contains("/None.storekit: "))
    #expect(said[1] == "test.json /steps/2/product error: `app.weekly` is not in App.storekit. It has: app.lifetime, app.monthly, app.season")
    #expect(said[2] == "test.json /steps/3/owned error: `app.yearly` is not in App.storekit. It has: app.lifetime, app.monthly, app.season")
  }

  // MARK: What can go wrong

  @Test func aStepThatDependsOnTheDeviceHasANote() throws {
    let steps: [JSON] = [["do": "pause", "seconds": 1.5], ["do": "tap", "on": ["at": [0.5, 0.5]]], ["do": "tap", "on": ["id": "a", "at": [0.5, 0.5]]]]
    let folder = try read(["test.json": file(steps: steps)])
    #expect(folder.said == [
      "test.json /steps/0 note: waits 1.5 s, however fast the app is", "test.json /steps/1/on note: is a place of the window: it fits the devices it was measured on",
    ])
    #expect(folder["test"]?.canRun == true)
  }

  @Test func aLaunchIsOfNoUseToARunningApp() throws {
    let folder = try read(["test.json": file("A", ["start": "running", "launch": ["language": "de"]])])
    #expect(folder.said == ["test.json /launch warning: is not used: the test goes on with the app as it is"])
  }

  private static let access: JSON = ["do": "expect", "on": ["id": "access"], "text": "none"]
  private static let other: JSON = ["do": "expect", "on": ["id": "title"]]
  private static let held: JSON = ["do": "expect", "on": ["id": "access"], "text": "none", "stays": 3]
  private static let isThere: JSON = ["do": "expect", "on": ["id": "access"]]
  private static let isGone: JSON = ["do": "expect", "on": ["id": "access"], "gone": true]

  @Test(arguments: [
    ([access, tap("buy"), access], 2), ([access, tap("buy"), ["do": "screenshot", "name": "A"], access], 3), ([access, other, tap("buy"), access], 3),
    ([access, access], nil), ([access, tap("buy"), other, access], nil), ([access, tap("buy"), held], nil), ([access, ["do": "launch"], access], nil),
    ([access, ["do": "voiceOver.expect", "says": "A"], access], nil), ([access, tap("buy"), isThere], 2), ([isThere, tap("buy"), access], nil),
    ([isGone, tap("buy"), isGone], 2), ([isGone, isThere, tap("buy"), isGone], nil), ([isThere, tap("buy"), isGone, isThere, tap("buy"), isGone], nil),
  ] as [([JSON], Int?)]) func anExpectationThatWasAlreadySoHasAWarning(_ steps: [JSON], _ step: Int?) throws {
    let folder = try read(["test.json": file(steps: steps)])
    let text = "was already so before the step in front of it. Add `\"stays\": 3`, or first expect something that the step brings"
    #expect(folder.said == (step.map { ["test.json /steps/\($0) warning: \(text)"] } ?? []))
    #expect(folder["test"]?.canRun == true)
  }
}
