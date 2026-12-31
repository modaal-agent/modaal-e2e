// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation
import Testing

@testable import E2ERun

/// A folder with a simulator, an app and a runner that are none: the programs of `Stubs` in place of `simctl` and `xcodebuild`, and one for
/// `--control`.
/// `defer { stage.remove() }`
final class Stage: Sendable {
  let root: URL
  static let udid = "00000000-0000-0000-0000-00000000E2E1"
  static let bundle = "dev.example.app"

  var app: URL { root.appending(path: "App.app") }
  var out: URL { root.appending(path: "out") }
  var xcode: Xcode { Xcode(simctl: root.appending(path: "simctl").path, xcodebuild: root.appending(path: "xcodebuild").path, build: "0A0") }

  init(
    family: String = "iPhone", model: String = "iPhone 17", state: String = "Booted", runtime: String = "iOS-27-2", info: [String: Any] = [:]
  ) throws {
    // `resolvingSymlinksInPath` and the shell's `pwd` agree on /private/var.
    let temporary = URL.temporaryDirectory.path
    root = URL(filePath: (temporary.hasPrefix("/var/") ? "/private" : "") + temporary).appending(path: "e2e-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
    for name in ["simctl", "xcodebuild", "control"] {
      try FileManager.default.copyItem(at: repository.appending(path: "Tests/E2ETests/Stubs/\(name)"), to: root.appending(path: name))
    }
    try plist(["CFBundleIdentifier": Stage.bundle, "CFBundleShortVersionString": "1.2", "CFBundleVersion": "34"].merging(info) { $1 }, "App.app/Info.plist")
    try plist(["Runner": ["EnvironmentVariables": ["TERM": "dumb"]], "__xctestrun_metadata__": ["FormatVersion": 1]], "Runner.plist")
    let list: JSON = [
      "devices": [
        "com.apple.CoreSimulator.SimRuntime.\(runtime)": [
          [
            "udid": .string(Stage.udid), "name": "Stub", "state": .string(state), "deviceTypeIdentifier": "type",
            "dataPath": .string(root.appending(path: "device").path),
          ]
        ]
      ], "devicetypes": [["identifier": "type", "name": .string(model), "productFamily": .string(family)]],
    ]
    try write(list.text(), to: "list.json")
    try write("[]", to: "transactions.json")
    try write(#"{"products": [{"productID": "app.lifetime"}]}"#, to: "e2e/App.storekit")
  }

  func remove() { try? FileManager.default.removeItem(at: root) }

  func write(_ text: String, to path: String) throws {
    let file = root.appending(path: path)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try text.write(to: file, atomically: true, encoding: .utf8)
  }

  private func plist(_ value: [String: Any], _ path: String) throws {
    try PropertyListSerialization.data(fromPropertyList: value, format: .xml, options: 0).write(to: root.appending(path: path))
  }

  // MARK: Tests

  /// A test with these steps, in the folder of the tests.
  func test(_ id: String, _ steps: [JSON], _ keys: [String: JSON] = [:]) throws {
    let test: [String: JSON] = ["schema": "e2e/1.1", "title": .string("The test \(id)"), "steps": .array(steps)]
    try write(JSON.object(test.merging(keys) { $1 }).text(), to: "e2e/\(id).json")
  }

  static let store: [String: JSON] = ["store": ["config": "App.storekit"]]

  var simulator: Simulator { get throws { try Simulator(Stage.udid, simctl: xcode.simctl) } }

  func run(
    _ subject: Run.Subject? = nil, cache: String = "cache", pictures: Run.Pictures = .png, pose: Pose? = nil, isControlled: Bool = false,
    isStopped: @escaping () -> Bool = { false }, report: @escaping (Event) -> Void = { _ in }
  ) throws -> Run {
    try Run(
      subject ?? .app(app), on: simulator, xcode: xcode, out: out, cache: root.appending(path: cache), pictures: pictures, pose: pose,
      control: isControlled ? Control(root.appending(path: "control")) : nil, isStopped: isStopped, report: report)
  }

  /// Runs the folder's tests in the order of their names.
  @discardableResult func perform(
    _ subject: Run.Subject? = nil, pictures: Run.Pictures = .png, pose: Pose? = nil, isControlled: Bool = false,
    isStopped: @escaping () -> Bool = { false }, report: @escaping (Event) -> Void = { _ in }
  ) throws -> (results: Results, events: [Event]) {
    var events: [Event] = []
    let folder = TestFolder(root.appending(path: "e2e"), device: try simulator.device, pose: pose ?? .closed)
    let run = try run(subject, pictures: pictures, pose: pose, isControlled: isControlled, isStopped: isStopped) {
      events.append($0)
      report($0)
    }
    return (try run.perform(folder.tests, of: folder.url, command: "0.0.0"), events)
  }

  /// What the stubs were asked for, one call per line.
  var calls: [String] { ((try? String(contentsOf: root.appending(path: "calls"), encoding: .utf8)) ?? "").split(separator: "\n").map { short(String($0)) } }

  /// `<root>` in place of the stage's folder, `<copy>` in place of the one with the run's copy of the app.
  func short(_ text: String) -> String {
    text.replacing(root.path, with: "<root>").replacing(root.path.replacing(/^\/private/, with: ""), with: "<root>")
      .replacing(/\S*\/NSIRD_[^\/]*/, with: "<copy>")
  }
}
