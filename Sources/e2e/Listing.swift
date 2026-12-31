// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation

/// `e2e check --json`: what a program needs to list a folder's tests.
enum Listing {
  static func json(_ folder: TestFolder, _ tests: [Test]) -> JSON {
    [
      "schema": "e2e-check/1.0", "folder": .string(folder.url.path), "findings": .array(folder.findings.map(json)),
      "tests": .array(tests.map(json)),
    ]
  }

  private static func json(_ test: Test) -> JSON {
    .object(
      ([
        "id": .string(test.id), "file": .string(test.file.path), "title": .string(test.title), "about": test.about.map(JSON.string),
        "target": test.target.map(JSON.string), "device": test.device.map { .string($0.rawValue) }, "pose": test.pose.map { .string($0.rawValue) },
        "folds": .bool(test.folds), "isForCover": .bool(test.isForCover), "isFresh": .bool(test.isFresh), "hasStore": .bool(test.store != nil),
        "canRun": .bool(test.canRun), "steps": .array(test.steps.map(json)), "findings": .array(test.findings.map(json)),
      ] as [String: JSON?]).compactMapValues { $0 })
  }

  private static func json(_ step: Step) -> JSON {
    .object(
      ([
        "do": .string(step.verb.name), "says": .string(step.says), "group": step.group.map(JSON.string), "screen": step.fields["screen"],
        "file": .string(step.file.path), "pointer": .string(step.pointer),
      ] as [String: JSON?]).compactMapValues { $0 })
  }

  private static func json(_ finding: Finding) -> JSON {
    [
      "severity": .string(finding.severity.rawValue), "file": .string(finding.file.path), "pointer": .string(finding.pointer),
      "text": .string(finding.text),
    ]
  }
}
