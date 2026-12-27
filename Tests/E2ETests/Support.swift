// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation
import Testing

/// The repository's folder.
let repository = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

/// Files that hold what the package makes. `UPDATE_GOLDEN=1 swift test` writes them anew: read the difference before you commit it.
enum Golden {
  static let isUpdated = ProcessInfo.processInfo.environment["UPDATE_GOLDEN"] == "1"

  /// `path` is seen from the repository's folder.
  static func compare(_ text: String, with path: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
    let file = repository.appending(path: path)
    if isUpdated { return try text.write(to: file, atomically: true, encoding: .utf8) }
    let held = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    let line = zip(text.split(separator: "\n", omittingEmptySubsequences: false), held.split(separator: "\n", omittingEmptySubsequences: false))
      .enumerated().first { $1.0 != $1.1 }
    #expect(
      text == held, "\(path) differs at line \((line?.offset ?? 0) + 1): \(line.map { String($0.element.0) } ?? ""). Write it anew with UPDATE_GOLDEN=1",
      sourceLocation: sourceLocation)
  }
}

func tap(_ id: String, _ keys: [String: JSON] = [:]) -> JSON { .object(["do": "tap", "on": ["id": .string(id)]].merging(keys) { $1 }) }

/// A folder with files, for one test. `defer { scratch.remove() }`
struct Scratch {
  let url: URL

  init(_ files: [String: JSON] = [:]) throws {
    url = URL.temporaryDirectory.appending(path: "e2e-\(UUID().uuidString)").standardizedFileURL
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    for (path, value) in files { try write(value.text(), to: path) }
  }

  func write(_ text: String, to path: String) throws {
    let file = url.appending(path: path)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try text.write(to: file, atomically: true, encoding: .utf8)
  }

  func remove() { try? FileManager.default.removeItem(at: url) }
}
