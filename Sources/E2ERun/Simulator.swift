// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation

/// The simulator of a run, driven with `simctl`.
public final class Simulator {
  public let udid: String
  public let name: String
  /// "iPhone 17"
  public let model: String
  /// "iOS 27.2"
  public let system: String
  public let device: Device
  private let simctl: String
  private let data: URL
  /// Whether the user stops the run. Nothing waits any longer then, but for what leaves the simulator in order.
  var isStopped: () -> Bool = { false }
  /// Each `simctl launch` stays as long as its app.
  private var launches: [Program] = []
  /// The threads that copy what the apps print.
  private let copies = DispatchGroup()

  /// The simulator has to be booted. There is no default: a `fresh` test removes the app with its data.
  public init(_ udid: String, simctl: String) throws {
    let listed = try Program.call(simctl, ["list", "-j"])
    let list = (try? JSON(Data(listed.text.utf8))) ?? .null
    guard listed.isDone, let runtimes = list["devices"]?.object else { throw Refusal("simctl lists no simulators: \(listed.error)") }
    for (runtime, devices) in runtimes {
      for found in devices.array ?? [] where found["udid"]?.string?.lowercased() == udid.lowercased() {
        name = found["name"]?.string ?? udid
        guard found["state"]?.string == "Booted" else { throw Refusal("the simulator \(name) is not booted: xcrun simctl bootstatus \(udid) -b") }
        let type = list["devicetypes"]?.array?.first { $0["identifier"] == found["deviceTypeIdentifier"] }
        guard let family = type?["productFamily"]?.string.flatMap({ Device(rawValue: $0.lowercased()) }) else {
          throw Refusal("\(name) is no iPhone and no iPad")
        }
        // "com.apple.CoreSimulator.SimRuntime.iOS-27-2", and "….iOS-27-2-iPhone19-4" for one that a single model runs.
        let words = runtime.split(separator: ".").last?.split(separator: "-") ?? []
        (self.udid, self.simctl, device, model) = (found["udid"]?.string ?? udid, simctl, family, type?["name"]?.string ?? name)
        system = "\(words.first ?? "iOS") \(words.dropFirst().prefix { Int($0) != nil }.joined(separator: "."))"
        data = URL(filePath: found["dataPath"]?.string ?? "")
        return
      }
    }
    throw Refusal("there is no simulator \(udid): xcrun simctl list devices")
  }

  /// Whether the device can be folded: an iPhone Duo.
  public var folds: Bool { model.hasPrefix("iPhone Duo") }

  /// Whether it turns when XCTest turns the device. An iPhone Duo's simulator with iOS 27.2 keeps its screen as it is.
  var turns: Bool { !folds || system.compare("iOS 27.3", options: .numeric) != .orderedAscending }

  private func ask(_ arguments: String...) throws -> Program.Answer { try Program.call(simctl, arguments, isStopped: isStopped) }

  private func need(_ what: String, _ answer: Program.Answer) throws {
    if !answer.isDone { throw Refusal(answer.error.isEmpty ? "simctl could not \(what)" : answer.error) }
  }

  // MARK: The app

  /// The installed app's folder on the Mac.
  func container(_ bundle: String) -> URL? {
    guard let answer = try? ask("get_app_container", udid, bundle), answer.isDone else { return nil }
    return URL(filePath: answer.text.trimmingCharacters(in: .whitespacesAndNewlines))
  }

  /// Ends the app, and waits until all that it printed is in its log.
  func end(_ bundle: String) {
    _ = try? Program.call(simctl, ["terminate", udid, bundle], limit: 30)
    _ = copies.wait(timeout: .now() + 2)
    launches.forEach { $0.end(2) }
    launches = []
  }

  /// Installs the app anew, without the data of the one before. The simulator's App Store takes note of a removal after `uninstall`
  /// has returned, 0.1 s later on a quiet Mac and up to 3 minutes later on a busy one, and then deletes the app's folder there. A
  /// store session started meanwhile loses its products with it. That the folder has gone is the only sign that this is over.
  func install(_ app: App) throws {
    end(app.bundle)
    _ = try ask("uninstall", udid, app.bundle)
    let began = ContinuousClock.now
    while storeFolder(app.bundle) != nil {
      if isStopped() { throw Refusal.stopped }
      if began.passed > 300 { throw Refusal("the simulator did not finish removing the app in 300 s") }
      usleep(50_000)
    }
    // iOS keeps what an app has in the keychain when it removes the app, and simctl empties only the whole keychain.
    try need("empty the keychain", ask("keychain", udid, "reset"))
    try need("install the app", ask("install", udid, app.url.path))
  }

  /// Launches the app and copies what it prints to `log`. Returns its process id: a simulator's process is one of the Mac's.
  func launch(_ bundle: String, _ arguments: [String], log: Int32) throws -> pid_t {
    var said = ""
    // A busy simulator can refuse to open an app.
    for attempt in 1...3 {
      if attempt > 1 { sleep(2) }
      end(bundle)
      if isStopped() { break }
      // The app writes its lines at once to a terminal, and keeps them back for a file until 4 KB are full.
      var terminal: Int32 = 0, side: Int32 = 0
      guard openpty(&terminal, &side, nil, nil, nil) == 0 else { throw Refusal("no terminal for the app's log") }
      let program = Result { try Program(simctl, ["launch", "--console-pty", udid, bundle] + arguments, output: side) }
      close(side)  // The terminal ends with the program then.
      launches.append(try program.get())
      said = firstLine(terminal)
      if let match = said.firstMatch(of: /^(.+): (\d+)\s*$/), match.1 == bundle, let pid = pid_t(match.2) {
        let (from, to) = (terminal, dup(log))
        copies.enter()
        Thread.detachNewThread { [copies] in
          Simulator.copy(from, to)
          close(from)
          close(to)
          copies.leave()
        }
        return pid
      }
      close(terminal)
    }
    if isStopped() { throw Refusal.stopped }
    throw Refusal(said.isEmpty ? "simctl did not launch the app in 30 s" : said)
  }

  /// The line with the app's process id, or all that `simctl` said in place of it.
  private func firstLine(_ terminal: Int32) -> String {
    let began = ContinuousClock.now
    var said = Data()
    while began.passed < 30, !isStopped() {
      var waiting = pollfd(fd: terminal, events: Int16(POLLIN), revents: 0)
      guard poll(&waiting, 1, 100) > 0 else { continue }
      var byte: UInt8 = 0
      guard read(terminal, &byte, 1) == 1 else { break }
      said.append(byte)
      if byte == 10, String(decoding: said, as: UTF8.self).contains(/: \d+\s*$/) { break }
    }
    return String(decoding: said, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func copy(_ from: Int32, _ to: Int32) {
    var bytes = [UInt8](repeating: 0, count: 65536)
    while case let count = read(from, &bytes, bytes.count), count > 0 { _ = write(to, bytes, count) }
  }

  /// The process id of an app that runs already.
  func process(of bundle: String) -> pid_t? {
    guard let list = try? ask("spawn", udid, "launchctl", "list") else { return nil }
    let line = list.text.split(separator: "\n").first { $0.contains("UIKitApplication:\(bundle)[") }
    return line?.split(separator: "\t").first.flatMap { pid_t($0) }
  }

  func open(_ url: String) throws { try need("open the address", ask("openurl", udid, url)) }

  func answer(_ service: String, _ answer: String, for bundle: String) throws { try need("set the permission", ask("privacy", udid, answer, service, bundle)) }

  func look(_ appearance: String) throws { try need("set the appearance", ask("ui", udid, "appearance", appearance)) }

  /// The language of VoiceOver alone, from its next start on: iOS keeps a language of its own for each app. `nil` is the simulator's again.
  func speak(_ language: String?) throws {
    let voiceOver = "com.apple.VoiceOverTouch", key = "AppleLanguages"
    if let language { return try need("set VoiceOver's language", ask("spawn", udid, "defaults", "write", voiceOver, key, "-array", language)) }
    _ = try Program.call(simctl, ["spawn", udid, "defaults", "delete", voiceOver, key], limit: 30)
  }

  // MARK: Its folder

  /// The file that a run holds while it uses the simulator. It is the same one for every run, whatever its cache is.
  var lock: URL { data.appending(path: "tmp/e2e.lock") }

  /// Where the simulator keeps the app's products and purchases while a store session is on.
  func storeFolder(_ bundle: String) -> URL? {
    let groups = data.appending(path: "Containers/Shared/AppGroup")
    let found = (try? FileManager.default.contentsOfDirectory(at: groups, includingPropertiesForKeys: nil)) ?? []
    return found.map { $0.appending(path: "Documents/Persistence/Octane/\(bundle)") }.first { FileManager.default.fileExists(atPath: $0.path) }
  }
}

/// A built app for the simulator.
public struct App {
  public let url: URL
  public let bundle: String
  private let info: [String: Any]

  public init(_ url: URL) throws {
    let file = url.appending(path: "Info.plist")
    guard let data = try? Data(contentsOf: file), let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
      let bundle = info["CFBundleIdentifier"] as? String
    else { throw Refusal("\(url.path) is not a built app: it has no Info.plist with a bundle id") }
    (self.url, self.bundle, self.info) = (url, bundle, info)
  }

  init(_ app: App, at url: URL) { (self.url, bundle, info) = (url, app.bundle, app.info) }

  var version: String { "\(info["CFBundleShortVersionString"] ?? "?") (\(info["CFBundleVersion"] ?? "?"))" }

  /// The ways the app allows the device to be held. Xcode writes the key with the kind of device behind it, or without.
  private func allows(on device: Device) -> (upright: Bool, sideways: Bool) {
    let key = "UISupportedInterfaceOrientations", ways = (info["\(key)~\(device.rawValue)"] ?? info[key]) as? [String] ?? []
    return (ways.contains { $0.contains("Portrait") }, ways.contains { $0.contains("Landscape") })
  }

  /// How the device is held when a test does not say: upright, unless the app allows only sideways.
  func orientation(on device: Device) -> String { allows(on: device) == (false, true) ? "landscape" : "portrait" }

  /// Whether the app turns with the device.
  func turns(on device: Device) -> Bool { allows(on: device) == (true, true) }
}
