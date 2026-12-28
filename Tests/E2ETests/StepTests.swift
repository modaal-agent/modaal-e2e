// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import Testing

@testable import E2EFormat

/// Each line of Golden/steps.json is a step with the sentence it reads as, or with what the check finds wrong.
@Suite struct StepTests {
  static let path = "Tests/E2ETests/Golden/steps.json"

  struct Case {
    let step: JSON
    let isRefused: Bool
  }

  static let cases: [Case] = {
    let file = (try? Data(contentsOf: repository.appending(path: path))).flatMap { try? JSON($0) }
    return (file?.array ?? []).map { Case(step: $0["step"] ?? .null, isRefused: $0["findings"] != nil) }
  }()

  @Test func everyStepReadsAsItsLineSays() throws {
    let lines = Self.cases.map { item -> JSON in
      var check = Check(URL(filePath: "/test.json"))
      guard let verb = check.step(item.step, "") else {
        #expect(item.isRefused, "\(item.step.text()) is refused: \(check.findings.map(\.text))")
        return ["step": item.step, "findings": .array(check.findings.map { .string($0.pointer.isEmpty ? $0.text : "\($0.pointer): \($0.text)") })]
      }
      #expect(!item.isRefused, "\(item.step.text()) is not refused")
      #expect(check.findings.isEmpty)
      return ["step": item.step, "says": .string(Step(verb: verb, fields: item.step.object ?? [:]).says)]
    }
    try Golden.compare("[\n" + lines.map { "  " + $0.text() }.joined(separator: ",\n") + "\n]\n", with: Self.path)
  }

  @Test(arguments: Verb.all.map(\.name)) func everyVerbHasAStepAndARefusedOne(_ verb: String) {
    let kinds = Set(Self.cases.filter { $0.step["do"]?.string == verb }.map(\.isRefused))
    #expect(kinds == [true, false])
  }

  @Test(arguments: Verb.all) func everyKeyHasAStep(_ verb: Verb) {
    let keys = Set(Self.cases.filter { $0.step["do"]?.string == verb.name && !$0.isRefused }.flatMap { $0.step.object?.keys.map { $0 } ?? [] })
    #expect(Set(verb.fields.map(\.name)).isSubset(of: keys))
  }

  @Test(arguments: [
    (["do": "tap", "on": ["id": "a"]], 30), (["do": "tap", "on": ["id": "a"], "timeout": 2], 2), (["do": "tap", "on": ["id": "a", "in": "system"]], 90),
    (["do": "tap", "on": ["id": "a", "in": "system"], "timeout": 2], 2), (["do": "expect", "front": "com.apple.mobilesafari"], 90),
    (["do": "scrollTo", "on": ["id": "a"]], 90), (["do": "store.confirm"], 90), (["do": "audit"], 90),
  ] as [(JSON, Double)]) func aStepWaitsAsLongAsItsVerbSays(_ step: JSON, _ seconds: Double) throws {
    let verb = try #require(Verb.named(step["do"]?.string ?? ""))
    #expect(Step(verb: verb, fields: step.object ?? [:]).timeout == seconds)
  }
}
