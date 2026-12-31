// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import Testing

@testable import E2ERun

/// The scripts in `Sample/control`, which hand the calls of `--control` on to other tools.
@Suite struct ControlTests {
  /// A folder with the stand-ins of `Stubs` for the tools.
  private struct Tools {
    let scratch: Scratch

    init(_ state: [String: String] = [:]) throws {
      scratch = try Scratch()
      for name in ["axe", "hinge"] {
        try FileManager.default.copyItem(at: repository.appending(path: "Tests/E2ETests/Stubs/\(name)"), to: scratch.url.appending(path: name))
      }
      for (name, text) in state { try scratch.write(text, to: name) }
    }

    func call(_ script: String, _ words: String...) throws -> Program.Answer {
      let path = repository.appending(path: "Sample/control/\(script)").path
      return try Program.call("/usr/bin/env", ["PATH=\(scratch.url.path):/usr/bin:/bin", path, "U"] + words)
    }

    func text(_ name: String) -> String {
      ((try? String(contentsOf: scratch.url.appending(path: name), encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
  }

  @Test(arguments: [
    ("fold", "45.5", "set 45.5"), ("rotate", "portrait", "orient portrait"), ("rotate", "landscapeLeft", "orient landscape-left"),
    ("rotate", "landscapeRight", "orient landscape-right"), ("rotate", "portraitUpsideDown", "orient portrait-upside-down"),
  ]) func hingeIsCalledOnce(_ verb: String, _ value: String, _ says: String) throws {
    let tools = try Tools()
    defer { tools.scratch.remove() }
    #expect(try tools.call("hinge.sh", verb, value).isDone)
    #expect(tools.text("calls") == "hinge --device U \(says)")
  }

  @Test func axeFolds() throws {
    let tools = try Tools()
    defer { tools.scratch.remove() }
    #expect(try tools.call("axe.sh", "fold", "90").isDone)
    #expect(tools.text("calls") == "axe hinge set 90 --udid U")
  }

  /// From each way the screen can show to each that it can take.
  @Test(arguments: [
    ("outer", ["portrait": 0, "landscapeRight": 90, "landscapeLeft": 270]),
    ("inner", ["landscapeLeft": 0, "portrait": 90, "landscapeRight": 180, "portraitUpsideDown": 270]),
  ]) func axeTurnsUntilTheScreenIsAsAskedFor(_ role: String, _ ways: [String: Int]) throws {
    for (from, start) in ways {
      for (to, end) in ways {
        let tools = try Tools(["role": role, "rotation": String(start)])
        defer { tools.scratch.remove() }
        #expect(try tools.call("axe.sh", "rotate", to).isDone, "\(from) to \(to)")
        #expect(tools.text("rotation") == String(end), "\(from) to \(to)")
        #expect(tools.text("calls").split(separator: "\n").count { $0.contains("rotate") } <= 2, "\(from) to \(to)")
      }
    }
  }

  /// The closed device's Home Screen stays upright. AXe has turned the device all the same.
  @Test func axeGoesOnWhenTheScreenDoesNotTurn() throws {
    let tools = try Tools(["role": "outer", "rotation": "0", "home": ""])
    defer { tools.scratch.remove() }
    #expect(try tools.call("axe.sh", "rotate", "landscapeLeft").isDone)
    #expect(tools.text("calls").hasSuffix("axe rotate left --udid U --timeout 3"))
  }

  /// The last line that a script prints is the error of the step.
  @Test func aScriptHandsOnWhatWentWrong() throws {
    let tools = try Tools(["role": "outer", "rotation": "0", "off": ""])
    defer { tools.scratch.remove() }
    let off = try tools.call("axe.sh", "rotate", "portrait")
    #expect(!off.isDone && off.error.contains("Duo is not booted."))
    #expect(tools.text("calls") == "axe --output json displays --udid U")

    for name in ["axe", "hinge"] {
      try FileManager.default.removeItem(at: tools.scratch.url.appending(path: name))
      for call in [["fold", "90"], ["rotate", "portrait"]] {
        let gone = try tools.call("\(name).sh", call[0], call[1])
        #expect(!gone.isDone && gone.error.split(separator: "\n").last?.contains("\(name): ") == true, "\(name) \(call): \(gone.error)")
      }
    }
  }

  @Test(arguments: [
    ("hinge.sh", "faceUp", "hinge cannot do this: rotate faceUp"), ("axe.sh", "faceDown", "AXe cannot do this: rotate faceDown"),
    ("axe.sh", "portraitUpsideDown", "AXe cannot do this: rotate portraitUpsideDown"),
  ]) func aScriptSaysWhatItCannotDo(_ script: String, _ way: String, _ says: String) throws {
    let tools = try Tools(["role": "outer", "rotation": "0"])
    defer { tools.scratch.remove() }
    let answer = try tools.call(script, "rotate", way)
    #expect((answer.status, answer.text) == (1, "\(says)\n"))
  }
}
