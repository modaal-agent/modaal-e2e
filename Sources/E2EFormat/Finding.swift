// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// Something the check has to say about a file.
public struct Finding: Hashable, Sendable {
  public enum Severity: String, Sendable, Comparable {
    /// Worth knowing: a step that depends on the device or on its speed.
    case note
    /// The test runs, and can pass where it should fail.
    case warning
    /// The test does not run.
    case error

    public static func < (a: Severity, b: Severity) -> Bool { a.rank < b.rank }
    private var rank: Int { switch self { case .note: 0; case .warning: 1; case .error: 2 } }
  }

  public let severity: Severity
  public let file: URL
  /// Where in the file: a JSON pointer, `/steps/3/on`. Empty for the file as a whole.
  public let pointer: String
  public let text: String

  public init(_ severity: Severity, _ file: URL, _ pointer: String, _ text: String) {
    (self.severity, self.file, self.pointer, self.text) = (severity, file, pointer, text)
  }
}
