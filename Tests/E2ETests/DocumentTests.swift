// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import Testing

@testable import E2EFormat
@testable import E2ERun

/// The repository's own files.
@Suite struct DocumentTests {
  private static func files(_ folder: String, _ kind: String) -> [String] {
    let found = FileManager.default.enumerator(at: repository.appending(path: folder), includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
    return found.map { String($0.standardizedFileURL.path.dropFirst(repository.standardizedFileURL.path.count + 1)) }.filter { $0.hasSuffix(kind) }.sorted()
  }

  private static func text(_ path: String) throws -> String { try String(contentsOf: repository.appending(path: path), encoding: .utf8) }

  private static let documents = ["README.md", "CHANGELOG.md", "CLA.md", "CONTRIBUTING.md"] + files("docs", ".md")

  /// A block marked `json` is a test, a settings file, or steps.
  @Test(arguments: documents) func examplesHaveNothingWrong(_ document: String) throws {
    let scratch = try Scratch([
      "app/Shop.storekit": ["subscriptionGroups": [["subscriptions": [["productID": "com.example.shop.monthly"]]]]],
      "app/e2e/settings.json": ["schema": "e2e/1.0", "values": ["name": "Ann"]],
      "app/e2e/shared/sign-in.json": ["schema": "e2e/1.0", "title": "Sign in as ${name}", "steps": [["do": "home"]]],
      "common/e2e/settings.json": ["schema": "e2e/1.0"], "Paywall/E2E/settings.json": ["schema": "e2e/1.0"],
    ])
    defer { scratch.remove() }
    var folders = ["app/e2e"]
    for (index, match) in try Self.text(document).matches(of: /(?m)^ *```json\n((?:.*\n)*?) *```$/).enumerated() {
      let text = String(match.1), file = try? JSON(Data(text.utf8))
      if let file, file["schema"] != nil, file["steps"] == nil {
        folders.append("app/e2e-\(index)")
        try scratch.write(text, to: "app/e2e-\(index)/settings.json")
      } else if file?["schema"] != nil {
        try scratch.write(text, to: "app/e2e/example-\(index).json")
      } else {
        try scratch.write(
          #"{"schema": "\#(Form.versionName)", "title": "Steps", "store": {"config": "../Shop.storekit"}, "steps": [\#(text)]}"#,
          to: "app/e2e/example-\(index).json")
      }
    }
    for folder in folders {
      let folder = TestFolder(scratch.url.appending(path: folder), packages: Packages(named: ["Paywall": scratch.url.appending(path: "Paywall")]))
      let wrong = (folder.findings + folder.tests.flatMap(\.findings)).filter { $0.severity > .note }
      #expect(wrong.isEmpty, "\(wrong.map { "\($0.file.lastPathComponent) \($0.pointer) \($0.text)" })")
    }
  }

  /// To files of the repository, and to headings in them.
  @Test(arguments: documents) func linksLeadSomewhere(_ document: String) throws {
    for match in try Self.text(document).matches(of: /\]\(([^)\s]+)\)/) where !match.1.contains("://") {
      let parts = match.1.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
      let folder = repository.appending(path: document).deletingLastPathComponent()
      let file = parts[0].isEmpty ? repository.appending(path: document) : folder.appending(path: parts[0]).standardizedFileURL
      guard let text = try? String(contentsOf: file, encoding: .utf8) else { Issue.record("\(match.1): there is no such file"); continue }
      let anchors = text.matches(of: /(?m)^#+ (.*)$/).map { $0.1.lowercased().replacing(/[^\w\- ]/, with: "").replacing(" ", with: "-") }
      #expect(parts.count == 1 || anchors.contains(parts[1]), "\(match.1): there is no such heading")
    }
  }

  @Test func everySwiftFileNamesItsLicense() throws {
    let files = ["Package.swift"] + ["Sources", "Tests", "Sample"].flatMap { Self.files($0, ".swift") }
    #expect(files.count > 40)
    for file in files {
      let license = file.hasPrefix("Sample/") ? "MIT" : file.hasPrefix("Sources/E2ERun/Runner/") ? "GPL-3.0-only WITH GPL-3.0-linking-exception" : "GPL-3.0-only"
      let lines = try Self.text(file).split(separator: "\n").prefix(3)
      #expect(lines.contains { $0.wholeMatch(of: /\/\/ Copyright \(c\) 20\d\d Modaal\.dev/) != nil } && lines.contains("// SPDX-License-Identifier: \(license)"), "\(file)")
    }
  }

  /// The command writes the runner's project from the files it holds. One that is missing among them is not built.
  @Test func theCommandHoldsEveryFileOfTheRunner() {
    let runner = "Sources/E2ERun/Runner/"
    let files = [".swift", ".pbxproj", ".xcscheme"].flatMap { Self.files(runner, $0) }.map { String($0.dropFirst(runner.count)) }
    #expect(RunnerBuild.files.map(\.path).sorted() == files.sorted())
  }
}
