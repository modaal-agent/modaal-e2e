// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import CryptoKit
import Foundation

/// The programs of the selected Xcode.
public struct Xcode {
  public let simctl: String
  let xcodebuild: String
  /// "27B52"
  let build: String
}

extension Xcode {
  /// `DEVELOPER_DIR` selects another Xcode than `xcode-select` does.
  public init() throws {
    let found = try Program.call("/usr/bin/xcrun", ["--find", "simctl"])
    guard found.isDone else { throw Refusal("no Xcode is selected: sudo xcode-select -s /Applications/Xcode.app") }
    let simctl = found.text.trimmingCharacters(in: .whitespacesAndNewlines)
    let developer = URL(filePath: simctl).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let version = (try? Data(contentsOf: developer.deletingLastPathComponent().appending(path: "version.plist"))) ?? Data()
    let plist = (try? PropertyListSerialization.propertyList(from: version, format: nil) as? [String: Any]) ?? [:]
    self.init(simctl: simctl, xcodebuild: developer.appending(path: "usr/bin/xcodebuild").path, build: plist["ProductBuildVersion"] as? String ?? "unknown")
  }
}

/// The runner's project, built once for each Xcode and each version of its sources, in the cache folder.
struct RunnerBuild {
  /// The project is part of this program.
  static let files: [(path: String, bytes: [UInt8])] = [
    ("Runner.xcodeproj/project.pbxproj", PackageResources.project_pbxproj),
    ("Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme", PackageResources.Runner_xcscheme),
    ("Sources/Elements.swift", PackageResources.Elements_swift),
    ("Sources/Expect.swift", PackageResources.Expect_swift),
    ("Sources/Line.swift", PackageResources.Line_swift),
    ("Sources/Position.swift", PackageResources.Position_swift),
    ("Sources/Runner.swift", PackageResources.Runner_swift),
    ("Sources/Stillness.swift", PackageResources.Stillness_swift),
    ("Sources/Store.swift", PackageResources.Store_swift),
    ("Sources/Touches.swift", PackageResources.Touches_swift),
    ("Sources/VoiceOver.swift", PackageResources.VoiceOver_swift),
  ]

  private let xcode: Xcode
  private let folder: URL
  private var products: URL { folder.appending(path: "DerivedData/Build/Products") }

  /// `isBuilding` is called when there is something to build: 5 s, and longer on a busy Mac.
  init(_ xcode: Xcode, cache: URL, udid: String, isStopped: () -> Bool, isBuilding: () -> Void) throws {
    var hash = SHA256()
    for file in RunnerBuild.files {
      hash.update(data: Data(file.path.utf8))
      hash.update(data: file.bytes)
    }
    let version = hash.finalize().prefix(6).map { String(format: "%02x", $0) }.joined()
    self.xcode = xcode
    folder = cache.appending(path: "runner-\(xcode.build)-\(version)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

    // Two runs that start together build it once.
    let lock = open(folder.appending(path: "lock").path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
    defer { close(lock) }
    while flock(lock, LOCK_EX | LOCK_NB) != 0 {
      if isStopped() { throw Refusal.stopped }
      usleep(100_000)
    }
    let mark = folder.appending(path: "built")
    if !FileManager.default.fileExists(atPath: mark.path) {
      isBuilding()
      try build(udid, isStopped)
    }
    try Data().write(to: mark)  // Its date says when the runner was used last.
    prune(cache)
  }

  private func build(_ udid: String, _ isStopped: () -> Bool) throws {
    let project = folder.appending(path: "Project"), log = folder.appending(path: "build.log")
    try? FileManager.default.removeItem(at: project)
    for file in RunnerBuild.files {
      let url = project.appending(path: file.path)
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data(file.bytes).write(to: url)
    }
    let output = open(log.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
    defer { close(output) }
    let program = try Program(
      xcode.xcodebuild,
      [
        "build-for-testing", "-project", project.appending(path: "Runner.xcodeproj").path, "-scheme", "Runner",
        "-destination", "platform=iOS Simulator,id=\(udid)", "-derivedDataPath", folder.appending(path: "DerivedData").path,
      ], output: output)
    _ = try program.wait(.infinity, isStopped)
    if (try? plan()) == nil {
      let said = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
      let errors = said.split(separator: "\n").filter { $0.contains("error:") }.prefix(5).joined(separator: "\n")
      throw Refusal("the runner does not build with Xcode \(xcode.build). \(log.path) has the whole log.\n\(errors)")
    }
  }

  /// Beside this runner the one that was used last stays, for a second Xcode, and any that is being built.
  private func prune(_ cache: URL) {
    let others = ((try? FileManager.default.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil)) ?? [])
      .filter { $0.lastPathComponent.wholeMatch(of: /runner-\w+-[0-9a-f]{12}/) != nil && $0.lastPathComponent != folder.lastPathComponent }
      .map { folder in
        let used = try? folder.appending(path: "built").resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        return (folder: folder, used: used ?? .distantPast)  // Without a mark: one that is being built, or whose build was ended.
      }
    for runner in others.sorted(by: { $0.used > $1.used }).dropFirst() {
      let lock = open(runner.folder.appending(path: "lock").path, O_RDWR | O_CLOEXEC)
      defer { close(lock) }
      if lock < 0 || flock(lock, LOCK_EX | LOCK_NB) == 0 { try? FileManager.default.removeItem(at: runner.folder) }
    }
  }

  /// The build's `.xctestrun` file: what `xcodebuild` starts, and how.
  private func plan() throws -> [String: Any] {
    let files = (try? FileManager.default.contentsOfDirectory(at: products, includingPropertiesForKeys: nil)) ?? []
    guard let file = files.first(where: { $0.lastPathComponent.hasPrefix("Runner_") && $0.pathExtension == "xctestrun" }),
      let plan = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as? [String: Any]
    else { throw Refusal("the runner's build has no .xctestrun file") }
    return plan
  }

  /// Starts the runner on the simulator for one app. A store session belongs to the app that the file names. What `xcodebuild` writes
  /// goes into `scratch`, which the run deletes: without a folder of its own it leaves one in Xcode's DerivedData each time.
  func start(on udid: String, for app: App, line: Line, log: Int32, scratch: URL) throws -> Program {
    var plan = try plan()
    guard let name = plan.keys.first(where: { !$0.hasPrefix("__") }), var target = plan[name] as? [String: Any] else {
      throw Refusal("the runner's .xctestrun file names no tests")
    }
    target["UITargetAppPath"] = app.url.path
    target["UITargetAppBundleIdentifier"] = app.bundle
    target["UseUITargetAppProvidedByTests"] = nil
    target["DependentProductPaths"] = [app.url.path] + (target["DependentProductPaths"] as? [String] ?? [])
    target["EnvironmentVariables"] = (target["EnvironmentVariables"] as? [String: Any] ?? [:]).merging(
      ["E2E_PORT": String(line.port), "E2E_TOKEN": line.token, "E2E_APP": app.bundle]) { $1 }
    // XCTest films a test method, and a run is one method: 80 to 145 MB a minute in the simulator's folder.
    target["PreferredScreenCaptureFormat"] = "screenshots"
    target["SystemAttachmentLifetime"] = "keepNever"
    plan[name] = target
    let file = products.appending(path: "run-\(udid).xctestrun")
    try PropertyListSerialization.data(fromPropertyList: plan, format: .xml, options: 0).write(to: file)
    return try Program(
      xcode.xcodebuild,
      [
        "test-without-building", "-xctestrun", file.path, "-destination", "platform=iOS Simulator,id=\(udid)",
        "-resultBundlePath", scratch.appending(path: "\(UUID().uuidString).xcresult").path, "-derivedDataPath", scratch.appending(path: "DerivedData").path,
      ], output: log)
  }
}
