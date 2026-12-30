// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation
import Testing

@testable import E2ERun

@Suite struct PartsTests {
  // MARK: The line

  @Test func onlyTheRunnerWithTheTokenIsHeard() throws {
    let line = try Line()
    let null = open("/dev/null", O_WRONLY)
    defer { close(null) }
    func client(_ words: String) throws -> Program {
      try Program("/bin/bash", ["-c", "exec 3<> /dev/tcp/127.0.0.1/\(line.port); printf '\(words)' >&3; read -r answer <&3; [ -n \"$answer\" ]"], output: null)
    }
    let stranger = try client(#"{"token":"x"}\n"#)
    var runner: Program?
    let hello = try line.accept {
      // The line and what follows it can come in one piece, or in several.
      if stranger.hasEnded, runner == nil { runner = try client(#"{"token":"\#(line.token)","os":"27.2"}\n{"ok":true}\n{"ok":"#) }
    }
    #expect(hello["os"] == "27.2")
    #expect(try line.receive {} == ["ok": true])
    line.send(["do": "home"])
    #expect(try line.receive {} == nil)
    #expect(runner?.wait(5) == true)
  }

  // MARK: Programs

  @Test func aProgramCanBeEndedByItsCaller() throws {
    let answer = try Program.call("/bin/bash", ["-c", "echo out; echo err >&2; exit 3"])
    #expect((answer.isDone, answer.text, answer.error) == (false, "out\n", "err"))
    #expect(throws: Refusal.self) { try Program.call("/none", []) }
    #expect(#expect(throws: Refusal.self) { try Program.call("/bin/sleep", ["60"], limit: 0.2) }?.text == "sleep 60 was not done after 0.2 s")
    #expect(#expect(throws: Refusal.self) { try Program.call("/bin/sleep", ["60"]) { true } }?.text == "stopped")

    let null = open("/dev/null", O_WRONLY)
    defer { close(null) }
    for command in ["sleep 60", "trap '' TERM; while true; do sleep 1; done"] {
      let program = try Program("/bin/bash", ["-c", command], output: null)
      #expect(!program.wait(0.2) && Program.isAlive(program.pid))
      program.end(0.5)
      #expect(program.hasEnded && !Program.isAlive(program.pid))
    }
  }

  /// The text of `sample`: the main thread first, then the others.
  @Test func aMainThreadThatComesBackToItsRunLoopIsNotStuck() {
    let waiting = """
          + 792 __CFRunLoopRun  (in CoreFoundation) + 1100  [0x1]
          +   792 __CFRunLoopServiceMachPort  (in CoreFoundation) + 156  [0x2]
      """
    let busy = """
          + 792 __CFRunLoopRun  (in CoreFoundation) + 2116  [0x1]
          +   792 __CFRunLoopDoSource1  (in CoreFoundation) + 476  [0x2]
      """
    func text(_ main: String, _ other: String) -> String {
      "Analysis of sampling App\n\nCall graph:\n    792 Thread_1   DispatchQueue_1: com.apple.main-thread  (serial)\n\(main)\n    792 Thread_2\n\(other)\n\nTotal number in stack\n"
    }
    #expect(Session.waitsForEvents(text(waiting, busy)))
    #expect(!Session.waitsForEvents(text(busy, waiting)))
    #expect(!Session.waitsForEvents(""))
  }

  // MARK: The store's purchases

  @Test func whatACustomerOwnsLeavesOutWhatIsRefundedEndedOrWaits() {
    func row(_ product: String, _ more: [String: JSON] = [:]) -> JSON {
      .object(["product": .string(product), "isPurchased": true, "isRefunded": false, "isPending": false, "renews": false, "purchased": 0].merging(more) { $1 })
    }
    let week = 7 * 86400.0, now = Date(timeIntervalSince1970: 1000)
    let rows = [
      row("lifetime"), row("refunded", ["isRefunded": true]), row("ended", ["expires": 999, "renews": true]),
      row("monthly", ["expires": .number(week), "renews": true]), row("waits", ["isPurchased": false, "isPending": true]),
    ]
    let store = Purchases(rows, at: now)
    #expect(store.owned == ["lifetime", "monthly"])
    #expect(store.pending == ["waits"])
    #expect(store.renews && store.lasts == 7)

    #expect(store.difference(from: ["owned": ["monthly", "lifetime"], "pending": ["waits"], "renews": true, "lasts": 7]) == nil)
    #expect(store.difference(from: ["owned": []]) == "the store has owned: lifetime, monthly")
    #expect(store.difference(from: ["pending": [], "renews": false, "lasts": 30]) == "the store has waiting: waits, renews, lasts 7 days")
    #expect(Purchases([], at: now).difference(from: ["owned": ["lifetime"], "renews": true]) == "the store has owned: none, does not renew")
  }

  // MARK: The app

  @Test(arguments: [
    ("en", "US", "en_US"), ("de", "AT", "de_AT"), ("pt-BR", "PT", "pt_PT"), ("es-419", "MX", "es_MX"), ("zh-Hans", "CN", "zh-Hans_CN"),
    ("zh-Hant-HK", "US", "zh-Hant_US"), ("zh-TW", "US", "zh-Hant_US"), ("sr-Latn", "RS", "sr-Latn_RS"),
  ]) func aLanguageIsReadInTheRegionOfTheTest(_ language: String, _ region: String, _ locale: String) {
    #expect(Session.locale(language, in: region) == locale)
  }

  /// By the end of the key for all devices, for an iPhone and for an iPad, the ways that it allows, and how each of the two is held.
  @Test(arguments: [
    ([:], "portrait", "portrait"), (["": "L"], "landscape", "landscape"), (["": "LP"], "portrait and turns", "portrait and turns"),
    (["": "P", "~ipad": "L"], "portrait", "landscape"), (["~iphone": "L", "~ipad": "PL"], "landscape", "portrait and turns"),
  ]) func anAppIsHeldAsItAllows(_ ways: [String: String], _ iPhone: String, _ iPad: String) throws {
    let names: [Character: String] = ["P": "UIInterfaceOrientationPortrait", "L": "UIInterfaceOrientationLandscapeLeft"]
    let info = ways.map { ("UISupportedInterfaceOrientations\($0)", $1.compactMap { names[$0] }) }
    let stage = try Stage(info: Dictionary(uniqueKeysWithValues: info))
    defer { stage.remove() }
    let app = try App(stage.app)
    func held(_ device: Device) -> String { app.orientation(on: device) + (app.turns(on: device) ? " and turns" : "") }
    #expect((app.bundle, app.version) == ("dev.example.app", "1.2 (34)"))
    #expect((held(.iphone), held(.ipad)) == (iPhone, iPad))
    #expect(throws: Refusal.self) { try App(stage.out) }
  }
}
