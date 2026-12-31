// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// The program that `--control` names. It folds and turns an iPhone Duo where Xcode does not. docs/duo.md says how it is called.
public struct Control {
  private let program: URL

  public init(_ program: URL) throws {
    var isFolder: ObjCBool = false
    let isThere = FileManager.default.fileExists(atPath: program.path, isDirectory: &isFolder)
    guard isThere, !isFolder.boolValue, FileManager.default.isExecutableFile(atPath: program.path) else {
      throw Refusal("\(program.path) is not a program: --control needs one that can be started")
    }
    self.program = program
  }

  /// `fold 180` or `rotate landscapeLeft`. The slowest call that was seen took 6 s, one of AXe 2.4.1.
  func callAsFunction(_ verb: String, _ value: String, on udid: String, _ isStopped: () -> Bool) throws {
    let call = "\(program.lastPathComponent) \(verb) \(value)"
    let answer = try Program.call(program.path, [udid, verb, value], limit: 30, called: call, isStopped: isStopped)
    if answer.isDone { return }
    let said = "\(answer.text)\n\(answer.error)".split(whereSeparator: \.isNewline).last { !$0.allSatisfy(\.isWhitespace) }
    throw Session.Failure(text: "\(call): \(said.map(String.init) ?? "ended with status \(answer.status)")")
  }
}
