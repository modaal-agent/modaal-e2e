// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import E2ERun
import Foundation

/// The words after the command's name.
struct Arguments {
  /// A command that cannot start says why, how it is called, and exits with 2.
  struct Misuse: Error { let text: String }

  private(set) var words: [String] = []
  private var options: [String: [String]] = [:]

  /// `flags` stand alone, `values` take the next word.
  init(_ arguments: [String], flags: [String], values: [String]) throws {
    var rest = arguments[...]
    while let word = rest.popFirst() {
      if !word.hasPrefix("-") {
        words.append(word)
      } else if flags.contains(word) {
        options[word, default: []].append("")
      } else if values.contains(word) {
        guard let value = rest.popFirst() else { throw Misuse(text: "\(word) needs a value") }
        options[word, default: []].append(value)
      } else {
        throw Misuse(text: "\(word) is not an option here")
      }
    }
  }

  func has(_ option: String) -> Bool { options[option] != nil }
  func all(_ option: String) -> [String] { options[option] ?? [] }
  func value(_ option: String) -> String? { options[option]?.last }
  func path(_ option: String) -> URL? { value(option).map { URL(filePath: $0).standardizedFileURL } }

  // MARK: What `check` and `run` share

  static let ofTests = ["--tests", "--app", "--storekit", "--packages", "--package", "--pose"]

  /// `--pose`, for a device that folds.
  func pose(folds: Bool) throws -> Pose? {
    guard let word = value("--pose") else { return nil }
    guard let pose = Pose(rawValue: word) else { throw Misuse(text: "--pose is closed, halfOpen or open") }
    if !folds { throw Misuse(text: "--pose is for an iPhone Duo") }
    return pose
  }

  /// The folder of tests, and those of its tests that are named, by their names or their files. None named: all.
  func tests(for device: Device, _ pose: Pose?) throws -> (folder: TestFolder, tests: [Test]) {
    func file(_ word: String) -> URL? { word.hasSuffix(".json") ? URL(filePath: word).standardizedFileURL : nil }
    let url = path("--tests") ?? words.lazy.compactMap(file).first?.deletingLastPathComponent() ?? URL(filePath: "e2e").standardizedFileURL
    var isFolder: ObjCBool = false
    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), isFolder.boolValue else {
      throw Misuse(text: "there is no folder \(url.path): name the folder of the tests with --tests")
    }

    var packages = Packages(checkouts: all("--packages").map { URL(filePath: $0) } + (path("--app").map { [Packages.ofBuild(of: $0)] } ?? []))
    for package in all("--package") {
      let parts = package.split(separator: "=", maxSplits: 1).map(String.init)
      guard parts.count == 2 else { throw Misuse(text: "--package needs a name and a folder: --package Common=../common") }
      packages.named[parts[0]] = URL(filePath: parts[1]).standardizedFileURL
    }
    let folder = TestFolder(url, device: device, pose: pose ?? .closed, packages: packages, storekit: path("--storekit"))
    if words.isEmpty { return (folder, folder.tests) }
    return (
      folder,
      try words.map { word in
        let named = file(word)
        guard let test = folder.tests.first(where: { named == nil ? $0.id == word : $0.file.standardizedFileURL == named }) else {
          throw Misuse(text: "there is no test \(word) in \(url.path). The tests: \(folder.tests.map(\.id).joined(separator: ", "))")
        }
        return test
      }
    )
  }
}
