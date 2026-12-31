// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import Testing

@testable import E2EFormat

@Suite struct GeneratedTests {
  @Test func theSchemaIsTheOneOfTheVerbs() throws { try Golden.compare(Schema.json.text(indented: true) + "\n", with: "Schema/e2e-1.1.schema.json") }

  @Test func theReferenceIsTheOneOfTheVerbs() throws { try Golden.compare(Reference.markdown, with: "docs/reference.md") }

  @Test func verbsHaveNamesOfTheirOwn() { #expect(Set(Verb.all.map(\.name)).count == Verb.all.count) }

  @Test(arguments: ["e2e", "failing"], [(Device.iphone, Pose.closed), (.iphone, .open), (.ipad, .closed)]) func theSampleHasNothingWrong(
    _ folder: String, _ kind: (device: Device, pose: Pose)
  ) {
    let folder = TestFolder(repository.appending(path: "Sample/\(folder)"), device: kind.device, pose: kind.pose)
    #expect(folder.findings.isEmpty)
    #expect(!folder.tests.isEmpty)
    for test in folder.tests { #expect(test.findings.filter { $0.severity > .note }.isEmpty, "\(test.id)") }
  }

  /// A run of the sample is a run of every step. A `use` stands for the steps of its file.
  @Test func theSampleHasEveryStep() {
    let steps = TestFolder(repository.appending(path: "Sample/e2e")).tests.flatMap(\.steps)
    #expect(Set(Verb.all.map(\.name)).subtracting(steps.map(\.verb.name)) == ["use"])
  }
}
