// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// A test, with its values filled in and its shared steps in place.
public struct Test: Sendable {
  /// The file's name without `.json`.
  public let id: String
  public let file: URL
  public let title: String
  public let about: String?
  public let target: String?
  public let device: Device?
  /// How far an iPhone Duo is open when the app starts, where the test says it.
  public let pose: Pose?
  public let isFresh: Bool
  public let launch: [String: JSON]
  /// `nil`: the test has no App Store of its own.
  public let store: [String: JSON]?
  /// The app's products: the test's `config`, or the file named by the caller.
  public let storekit: URL?
  public let steps: [Step]
  public let findings: [Finding]

  public var canRun: Bool { !findings.contains { $0.severity == .error } }

  /// Whether it is for a device that folds: it names a pose, or has a `fold` that has to pass.
  public var folds: Bool { pose != nil || steps.contains { $0.angle != nil && !$0.isOptional } }

  /// Whether it is for an iPhone Duo's cover screen, and not for the inner one, because it has VoiceOver.
  public let isForCover: Bool

  /// On the inner screen of an iPhone Duo with iOS 27.3 VoiceOver stood outside the app after 3 of 4 launches, no touch of the runner
  /// reached the app while it was on, and it said nothing more once the device was opened.
  public static let coverOnly = "VoiceOver works on the cover screen only (iOS 27.3)"
}

/// Where a package of the app is, for tests that come with it.
public struct Packages: Sendable {
  /// Folders with a folder per package, as `SourcePackages/checkouts` of a build.
  public var checkouts: [URL]
  /// The folders of single packages.
  public var named: [String: URL]

  public init(checkouts: [URL] = [], named: [String: URL] = [:]) { (self.checkouts, self.named) = (checkouts, named) }

  /// The checkouts of the build that made this app: `<derived data>/Build/Products/<configuration>/<app>`.
  public static func ofBuild(of app: URL) -> URL {
    app.standardizedFileURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appending(path: "SourcePackages/checkouts")
  }

  func folder(of name: String) -> URL? {
    if let folder = named.first(where: { $0.key.lowercased() == name.lowercased() }) { return folder.value }
    for folder in checkouts {
      let found = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
      if let package = found.first(where: { $0.lastPathComponent.lowercased() == name.lowercased() }) { return package }
    }
    return nil
  }
}

/// A folder of tests, with the folders its settings include. What a folder has itself wins over what it includes.
public struct TestFolder: Sendable {
  public let url: URL
  /// In the order of their names.
  public private(set) var tests: [Test] = []
  /// What is wrong with the settings, here and in the included folders.
  public private(set) var findings: [Finding] = []

  /// The included folders first, so that a later one wins.
  private var layers: [URL] = []
  private var values: [String: String] = [:]
  private var defaults: [String: [String: JSON]] = [:]
  private let device: Device
  private let pose: Pose
  private let packages: Packages

  /// `device` and `pose` choose between `shared/touch.json`, `shared/touch.ipad.json` and `shared/touch.open.json`, for a test that names
  /// none itself. `storekit` is the products of tests that name no file of their own.
  public init(_ url: URL, device: Device = .iphone, pose: Pose = .closed, packages: Packages = Packages(), storekit: URL? = nil) {
    (self.url, self.device, self.pose, self.packages) = (url.standardizedFileURL, device, pose, packages)
    add(self.url, inside: [])
    var files: [String: URL] = [:]
    for layer in layers {
      // By its path, because a list of URLs does not follow a folder that is a link.
      for name in (try? FileManager.default.contentsOfDirectory(atPath: layer.path)) ?? []
      where name.hasSuffix(".json") && !name.hasPrefix(".") && name != "settings.json" { files[String(name.dropLast(5))] = layer.appending(path: name) }
    }
    tests = files.sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }.map { read($0.value, id: $0.key, storekit: storekit) }
  }

  // MARK: Settings

  private mutating func add(_ folder: URL, inside chain: [URL]) {
    let file = folder.appending(path: "settings.json")
    var check = Check(file)
    defer { findings += check.findings }
    if FileManager.default.fileExists(atPath: file.path) {
      guard let settings = JSON(file, &check) else { return }
      check.form(settings, .settings)
      if settings["defaults"]?["launch"]?["pose"] != nil {
        check.add("/defaults/launch/pose", "is for one test: with it all tests of the folder are skipped on a device that does not fold. `--pose` is for a whole run")
      }
      for (index, item) in (settings["include"]?.array ?? []).enumerated() {
        guard let other = included(item, from: folder, &check, "/include/\(index)") else { continue }
        if (chain + [folder]).contains(other) { check.add("/include/\(index)", "includes a folder that includes this one"); continue }
        add(other, inside: chain + [folder])
      }
      for (name, value) in settings["values"]?.object ?? [:] { values[name] = value.string }
      for (part, value) in settings["defaults"]?.object ?? [:] {
        var value = value.object ?? [:]
        value.resolve("config", from: folder)
        defaults[part, default: [:]].merge(value) { $1 }
      }
    }
    layers.append(folder)
  }

  private func included(_ item: JSON, from folder: URL, _ check: inout Check, _ pointer: String) -> URL? {
    var found: URL?
    if let path = item.string {
      found = folder.resolve(path)
    } else if let name = item["package"]?.string {
      guard let package = packages.folder(of: name) else {
        check.add(
          pointer, "the package \(name) is not here. Name the app's build with `--app`, its packages with `--packages`, or this one with `--package \(name)=<folder>`")
        return nil
      }
      found = package.appending(path: item["folder"]?.string ?? "e2e").standardizedFileURL
    }
    var isFolder: ObjCBool = false
    guard let found, FileManager.default.fileExists(atPath: found.path, isDirectory: &isFolder), isFolder.boolValue else {
      if let found { check.add(pointer, "there is no folder \(found.path)") }
      return nil
    }
    return found
  }

  // MARK: Tests

  private func read(_ file: URL, id: String, storekit: URL?) -> Test {
    var check = Check(file), findings: [Finding] = []
    let raw = JSON(file, &check) ?? .null
    let whole = check.findings.isEmpty ? fill(raw, values, &check, "", but: "steps") : raw
    if check.findings.isEmpty { check.form(whole, .test) }

    var launch = defaults["launch"] ?? [:], store = whole["store"]?.object
    launch.merge(whole["launch"]?.object ?? [:]) { $1 }
    store?.resolve("config", from: file.deletingLastPathComponent())
    if store != nil { store = (defaults["store"] ?? [:]).merging(store ?? [:]) { $1 } }
    let isFresh = whole["start"]?.string != "running", own = whole["device"]?.string.flatMap(Device.init)
    let pose = isFresh ? launch["pose"]?.string.flatMap(Pose.init) : nil
    // An iPad does not fold.
    let kinds = (own == .ipad || (pose ?? self.pose) == .closed ? [] : ["open"]) + [(own ?? device).rawValue]

    var steps: [Step] = []
    for (index, step) in (whole["steps"]?.array ?? []).enumerated() {
      steps += expand(step, values, for: kinds, &check, "/steps/\(index)", group: nil, inside: [], &findings)
    }
    let isForCover = isFresh && launch["voiceOver"]?.bool == true || steps.contains { $0.verb.driver == .voiceOver && $0.verb.name != "voiceOver.off" }
    let config = store?["config"]?.string.map { URL(filePath: $0) } ?? (store == nil ? nil : storekit)
    var products: StoreKitFile?
    if let config {
      do { products = try StoreKitFile(config) } catch { check.add("/store", "cannot read \(config.path): \(error.localizedDescription)") }
    }
    findings = check.findings + findings
    findings += Test.findings(
      in: steps, of: file, isFresh: isFresh, launch: isFresh ? [:] : whole["launch"]?.object ?? [:], pose: pose, isForCover: isForCover, store: store,
      config: config, products: products)
    return Test(
      id: id, file: file, title: whole["title"]?.string ?? id, about: whole["about"]?.string, target: whole["target"]?.string, device: own, pose: pose,
      isFresh: isFresh, launch: launch, store: store, storekit: config, steps: steps, findings: findings.uniqued(), isForCover: isForCover)
  }

  /// The step itself, or the steps of the shared file it uses.
  private func expand(
    _ raw: JSON, _ values: [String: String], for kinds: [String], _ check: inout Check, _ pointer: String, group: String?, inside chain: [URL],
    _ findings: inout [Finding]
  ) -> [Step] {
    let filled = fill(raw, values, &check, pointer)
    guard let verb = check.step(filled, pointer) else { return [] }
    guard verb.driver == .file else { return [Step(verb: verb, fields: filled.object ?? [:], group: group, file: check.file, pointer: pointer)] }

    let name = filled["steps"]?.string ?? ""
    guard let file = shared(name, for: kinds) else {
      check.add("\(pointer)/steps", "there is no shared/\(name).json here or in an included folder")
      return []
    }
    guard !chain.contains(file) else {
      check.add("\(pointer)/steps", "uses itself")
      return []
    }
    var inner = Check(file)
    defer { findings += inner.findings }
    guard let whole = JSON(file, &inner) else { return [] }
    inner.form(whole, .shared)
    let given = values.merging((filled["with"]?.object ?? [:]).compactMapValues(\.string)) { $1 }
    let title = group ?? fill(whole["title"] ?? "", given, &inner, "/title").string
    return (whole["steps"]?.array ?? []).enumerated().flatMap { index, step in
      expand(step, given, for: kinds, &inner, "/steps/\(index)", group: title, inside: chain + [file], &findings)
    }
  }

  /// The file of the test's kind, `touch.open.json` or `touch.ipad.json`, before the one for all: `touch.json`.
  private func shared(_ name: String, for kinds: [String]) -> URL? {
    for layer in layers.reversed() {
      for file in (kinds.map { "\(name).\($0).json" } + ["\(name).json"]).map({ layer.appending(path: "shared/\($0)") })
      where FileManager.default.fileExists(atPath: file.path) { return file }
    }
    return nil
  }

  /// Every `${name}` replaced by its value.
  private func fill(_ value: JSON, _ values: [String: String], _ check: inout Check, _ pointer: String, but left: String? = nil) -> JSON {
    switch value {
    case .string(let text):
      var missing: [String] = []
      let filled = text.replacing(/\$\{([^}]+)\}/) { match -> String in
        let name = String(match.1)
        if values[name] == nil { missing.append(name) }
        return values[name] ?? "${\(name)}"
      }
      for name in missing { check.add(pointer, "has no value for `${\(name)}`: it comes from `with`, or from `values` in settings.json") }
      return .string(filled)
    case .array(let items): return .array(items.enumerated().map { fill($1, values, &check, "\(pointer)/\($0)") })
    case .object(let object):
      var filled = object
      for key in object.keys.sorted() where key != left { filled[key] = fill(object[key] ?? .null, values, &check, "\(pointer)/\(key)") }
      return .object(filled)
    default: return value
    }
  }
}

extension JSON {
  /// The file's value, or a finding.
  fileprivate init?(_ file: URL, _ check: inout Check) {
    do {
      self = try JSON(Data(contentsOf: file))
    } catch DecodingError.dataCorrupted(let context) {
      let why = (context.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String
      check.add("", "is not JSON: \(why ?? context.debugDescription)")
      return nil
    } catch {
      check.add("", "cannot be read: \(error.localizedDescription)")
      return nil
    }
  }
}

extension URL {
  /// A path in a file counts from the file's folder.
  fileprivate func resolve(_ path: String) -> URL {
    URL(filePath: path, relativeTo: URL(filePath: self.path, directoryHint: .isDirectory)).standardizedFileURL
  }
}

extension [String: JSON] {
  fileprivate mutating func resolve(_ key: String, from folder: URL) {
    if let path = self[key]?.string { self[key] = .string(folder.resolve(path).path) }
  }
}

extension [Finding] {
  /// Shared steps that a test uses twice have their findings once.
  fileprivate func uniqued() -> [Finding] {
    var seen: Set<Finding> = []
    return filter { seen.insert($0).inserted }
  }
}
