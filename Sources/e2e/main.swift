// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import E2ERun
import Foundation

let version = "0.1.2"

let usage = """
  e2e \(version): end-to-end tests of an iOS app, written as JSON files

    e2e check [<test> …]      the tests' titles, and what is wrong with them. With names: their steps too
    e2e run [<test> …] --app <App.app> --udid <simulator>
                              installs the app on a booted simulator, anew for each test, and runs the tests
    e2e run [<test> …] --attach <bundle id> --udid <simulator>
                              runs the tests on the app as it runs now
    e2e schema                the JSON schema of the files
    e2e reference             every key and every step of the files, in Markdown

  A <test> is the name of a test, or its file. None: all tests of the folder.

    --tests <folder>          the folder of the tests. Left out: e2e
    --storekit <file>         the app's .storekit file, for the tests with a `store`
    --packages <folder>       a folder of package checkouts, for tests that come with a package.
                              Left out: those of the build that made --app
    --package <name>=<folder> one package
    --pose closed|halfOpen|open
                              how far an iPhone Duo is open when a test starts that does not say it.
                              Left out: closed, and with --attach as it is
    --json                    for a program: `check` as one object, `run` as one event per line

  check:
    --device iphone|ipad      whose shared steps are read. Left out: iphone

  run:
    --out <folder>            result.json, the pictures and the app's logs. Left out: .build/e2e/<time>
    --pictures png|jpeg       how the pictures are written. Left out: png
    --control <program>       folds and turns an iPhone Duo where Xcode does not: docs/duo.md
    --cache <folder>          where the runner is built. Left out: ~/Library/Caches/modaal-e2e

  The exit status is 0 when all is well, 1 when a test failed or has an error, 2 when nothing could start, and 128 and the
  signal's number when the run was stopped.
  """

/// `.build/e2e/<time>`, or `<time>-2` when another run began in the same second.
func newFolder() throws -> URL {
  let time = Date.now.formatted(.verbatim(
    "\(year: .defaultDigits)\(month: .twoDigits)\(day: .twoDigits)T\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)Z",
    timeZone: .gmt, calendar: Calendar(identifier: .gregorian)))
  let all = URL(filePath: ".build/e2e").standardizedFileURL
  try FileManager.default.createDirectory(at: all, withIntermediateDirectories: true)
  for number in 1... {
    let folder = all.appending(path: number == 1 ? time : "\(time)-\(number)")
    if mkdir(folder.path, 0o755) == 0 { return folder }
    if errno != EEXIST { throw Refusal("cannot create \(folder.path): \(String(cString: strerror(errno)))") }
  }
  fatalError()
}

/// The signal that stops the run. The second one ends the command at once.
nonisolated(unsafe) var stopSignal: Int32 = 0

func check(_ words: [String]) throws -> Int32 {
  let arguments = try Arguments(words, flags: ["--json"], values: Arguments.ofTests + ["--device"])
  guard let device = Device(rawValue: arguments.value("--device") ?? "iphone") else { throw Arguments.Misuse(text: "--device is iphone or ipad") }
  let (folder, tests) = try arguments.tests(for: device, arguments.pose(folds: device == .iphone))
  if arguments.has("--json") { print(Listing.json(folder, tests).text()) } else { Printer.print(tests, of: folder, withSteps: !arguments.words.isEmpty) }
  return (folder.findings + tests.flatMap(\.findings)).contains { $0.severity == .error } ? 1 : 0
}

func run(_ words: [String]) throws -> Int32 {
  let own = ["--attach", "--udid", "--out", "--pictures", "--control", "--cache"]
  let arguments = try Arguments(words, flags: ["--json"], values: Arguments.ofTests + own)
  guard let udid = arguments.value("--udid") else { throw Arguments.Misuse(text: "name a booted simulator with --udid: xcrun simctl list devices booted") }
  let subject: Run.Subject
  switch (arguments.path("--app"), arguments.value("--attach")) {
  case (let app?, nil): subject = .app(app)
  case (nil, let bundle?): subject = .running(bundle)
  default: throw Arguments.Misuse(text: "name the app with --app, or the one that runs with --attach")
  }
  guard let pictures = Run.Pictures(rawValue: arguments.value("--pictures") ?? "png") else { throw Arguments.Misuse(text: "--pictures is png or jpeg") }
  let xcode = try Xcode(), simulator = try Simulator(udid, simctl: xcode.simctl), control = try arguments.path("--control").map(Control.init)
  let pose = try arguments.pose(folds: simulator.folds), (folder, tests) = try arguments.tests(for: simulator.device, pose)
  if let finding = folder.findings.first(where: { $0.severity == .error }) { throw Refusal("\(finding.file.path) \(finding.pointer): \(finding.text)") }
  if tests.isEmpty { throw Refusal("there are no tests in \(folder.url.path)") }

  let out = try arguments.path("--out") ?? newFolder(), cache = arguments.path("--cache") ?? URL.cachesDirectory.appending(path: "modaal-e2e")
  let isJSON = arguments.has("--json")
  var printer = Printer()
  for stop in [SIGINT, SIGTERM, SIGHUP, SIGPIPE] {
    signal(stop) { signal in
      if stopSignal != 0 { _exit(128 + signal) }
      stopSignal = signal
    }
  }
  defer { rmdir(out.path) }  // When it is empty: nothing could start.
  let results = try Run(
    subject, on: simulator, xcode: xcode, out: out, cache: cache, pictures: pictures, pose: pose, control: control, isStopped: { stopSignal != 0 }
  ) { event in
    if isJSON { print(event.line) } else { printer.print(event, out: out) }
  }.perform(tests, of: folder.url, command: version)
  return stopSignal != 0 ? 128 + stopSignal : results.hasPassed ? 0 : 1
}

setlinebuf(stdout)
let words = Array(CommandLine.arguments.dropFirst())
do {
  switch words.first {
  case "check": exit(try check(Array(words.dropFirst())))
  case "run": exit(try run(Array(words.dropFirst())))
  case "schema": print(Schema.json.text(indented: true))
  case "reference": print(Reference.markdown, terminator: "")
  case "--version", "version": print(version)
  case "--help", "-h", "help": print(usage)
  case nil: throw Arguments.Misuse(text: "say what to do")
  case let word?: throw Arguments.Misuse(text: "\(word) is not a command")
  }
} catch {
  if stopSignal != 0 { exit(128 + stopSignal) }
  let text = (error as? Arguments.Misuse)?.text ?? (error as? Refusal)?.text ?? error.localizedDescription
  if words.contains("--json") { print((["event": "refused", "error": .string(text)] as JSON).text()) }
  FileHandle.standardError.write(Data("e2e: \(text)\n\(error is Arguments.Misuse ? "e2e --help says how it is called.\n" : "")".utf8))
  exit(2)
}
