// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// Compares a file with the forms and the verbs.
struct Check {
  let file: URL
  private(set) var findings: [Finding] = []
  /// The minor version of the format that the file names.
  private var minor = Form.version.minor

  init(_ file: URL) { self.file = file }

  mutating func add(_ pointer: String, _ text: String) { findings.append(Finding(.error, file, pointer, text)) }

  // MARK: Objects

  mutating func form(_ value: JSON, _ form: Form, _ pointer: String = "") {
    guard let object = value.object else { return add(pointer, "is not an object: `{…}`") }
    keys(object, form.fields, form.oneOf, pointer)
  }

  mutating func keys(_ object: [String: JSON], _ fields: [Field], _ oneOf: [[String]], _ pointer: String, beside: [String] = []) {
    let known = fields.map(\.name) + beside
    for key in object.keys.sorted() where !known.contains(key) {
      add("\(pointer)/\(key)", "is not a key here. The keys: \(known.joined(separator: ", "))")
    }
    for field in fields {
      if let value = object[field.name] {
        since(field.name, "\(pointer)/\(field.name)")
        kind(value, field.kind, "\(pointer)/\(field.name)")
      } else if field.isRequired {
        add(pointer, "has no `\(field.name)`")
      }
    }
    for group in oneOf where group.filter({ object[$0] != nil }).count != 1 {
      add(pointer, "needs one of these keys: \(group.joined(separator: ", "))")
    }
  }

  /// Finds a verb, a key or a value that is newer than the version that the file names.
  private mutating func since(_ word: String, _ pointer: String) {
    guard let since = Form.since[word], since > minor else { return }
    add(pointer, "`\(word)` came with e2e/\(Form.version.major).\(since). Name this version as the file's `schema`")
  }

  // MARK: Values

  private mutating func kind(_ value: JSON, _ kind: Field.Kind, _ pointer: String) {
    switch kind {
    case .text, .product:
      if value.string == nil { add(pointer, "is not a text") }
    case .texts, .products:
      if value.strings == nil { add(pointer, "is not a list of texts") }
    case .values:
      guard let object = value.object else { return add(pointer, "is not an object of texts: `{\"name\": \"Ann\"}`") }
      for (key, item) in object.sorted(by: { $0.key < $1.key }) where item.string == nil { add("\(pointer)/\(key)", "is not a text") }
    case .flag:
      if value.bool == nil { add(pointer, "is not `true` or `false`") }
    case .url:
      if value.string.flatMap(URL.init(string:))?.scheme == nil { add(pointer, "is not an address with its scheme: `https://example.com`") }
    case .seconds:
      if (value.number ?? 0) <= 0 { add(pointer, "is not a number above 0") }
    case .days:
      if (value.number ?? -1) < 0 { add(pointer, "is not a number, 0 or more") }
    case .degrees:
      if !(0...180).contains(value.number ?? -1) { add(pointer, "is not a number from 0 to 180") }
    case .choice(let choices):
      guard let choice = value.string, choices.contains(choice) else { return add(pointer, "is not one of: \(choices.joined(separator: ", "))") }
      since(choice, pointer)
    case .number(let choices):
      if !choices.contains(where: { Double($0) == value.number }) {
        add(pointer, "is not one of: \(choices.map(String.init).joined(separator: ", "))")
      }
    case .pattern:
      guard let text = value.string else { return add(pointer, "is not a text") }
      if (try? NSRegularExpression(pattern: text)) == nil { add(pointer, "is not a regular expression") }
    case .place: place(value, pointer, orPoint: true)
    case .element: place(value, pointer, orPoint: false)
    case .permissions:
      guard let object = value.object else { return add(pointer, "is not an object: `{\"photos\": \"grant\"}`") }
      for (service, answer) in object.sorted(by: { $0.key < $1.key }) {
        if !Permission.services.contains(service) {
          add("\(pointer)/\(service)", "is not one of: \(Permission.services.joined(separator: ", "))")
        } else if !Permission.answers.contains(answer.string ?? "") {
          add("\(pointer)/\(service)", "is not one of: \(Permission.answers.joined(separator: ", "))")
        }
      }
    case .includes:
      guard let list = value.array else { return add(pointer, "is not a list") }
      for (index, item) in list.enumerated() where item.string == nil {
        guard let package = item.object else { add("\(pointer)/\(index)", "is not a folder"); continue }
        keys(package, Check.package.fields, [], "\(pointer)/\(index)")
      }
    case .version: version(value, pointer)
    case .steps:
      if value.array?.isEmpty ?? true { add(pointer, "is not a list of steps") }
    case .form(let form): self.form(value, form, pointer)
    }
  }

  static let package = Form(
    "package", "A folder of a Swift package that the app is built with.",
    [
      .needs("package", .text, "The name of the package's repository."),
      .may("folder", .text, "The folder in it. Left out: `e2e`."),
    ])

  private mutating func place(_ value: JSON, _ pointer: String, orPoint: Bool) {
    guard let object = value.object else { return add(pointer, "is not an object: `{\"id\": \"home.play\"}`") }
    let known = ["id", "label", "in"] + (orPoint ? ["at"] : [])
    for key in object.keys.sorted() where !known.contains(key) {
      add("\(pointer)/\(key)", "is not a key here. The keys: \(known.joined(separator: ", "))")
    }
    for key in ["id", "label", "in"] { if let text = object[key], text.string == nil { add("\(pointer)/\(key)", "is not a text") } }
    let isElement = object["id"] != nil || object["label"] != nil
    if object["id"] != nil, object["label"] != nil { add(pointer, "has an `id` and a `label`: one of them finds the element") }
    if !isElement, !(orPoint && object["at"] != nil) { add(pointer, orPoint ? "needs an `id`, a `label` or `at`" : "needs an `id` or a `label`") }
    if !isElement, object["in"] != nil { add("\(pointer)/in", "needs an `id` or a `label` beside it") }
    if orPoint, let at = object["at"] {
      let numbers = at.array?.compactMap(\.number) ?? []
      if numbers.count != 2 || at.array?.count != 2 {
        add("\(pointer)/at", "is not two numbers, across and down: `[0.5, 0.8]`")
      } else if !isElement, !numbers.allSatisfy({ (0...1).contains($0) }) {
        add("\(pointer)/at", "is outside the window: both numbers are fractions of it, from 0 to 1")
      }
    }
  }

  private mutating func version(_ value: JSON, _ pointer: String) {
    let parts = value.string?.split(separator: "/") ?? []
    let numbers = parts.last?.split(separator: ".").compactMap { Int($0) } ?? []
    guard parts.count == 2, parts[0] == "e2e", numbers.count == 2 else { return add(pointer, "is not `\(Form.versionName)`") }
    if numbers[0] != Form.version.major || numbers[1] > Form.version.minor {
      return add(pointer, "is \(value.string ?? ""), and this command reads \(Form.versionName). Update the command")
    }
    minor = numbers[1]
  }

  // MARK: Steps

  /// The verb of a step, once its keys are right.
  mutating func step(_ value: JSON, _ pointer: String) -> Verb? {
    guard let object = value.object else { add(pointer, "is not a step: `{\"do\": \"tap\", …}`"); return nil }
    guard let name = object["do"]?.string else { add(pointer, "has no `do`"); return nil }
    guard let verb = Verb.named(name) else {
      add("\(pointer)/do", "is not a verb. The verbs: \(Verb.all.map(\.name).joined(separator: ", "))")
      return nil
    }
    let before = findings.count
    since(name, "\(pointer)/do")
    let common = verb.driver == .file ? [] : Form.everyStep.fields
    keys(object, verb.fields + common, verb.oneOf, pointer, beside: ["do"])
    if verb.name == "expect" {
      let shows = ["text", "label", "value", "matches"]
      let (key, useless) = object["front"] != nil ? ("front", ["gone"] + shows + ["stays"]) : object["gone"]?.bool == true ? ("gone", shows) : ("", [])
      for other in useless where object[other] != nil { add("\(pointer)/\(other)", "is of no use beside `\(key)`") }
    }
    if verb.name == "store.expect", !verb.fields.contains(where: { object[$0.name] != nil }) {
      add(pointer, "needs one of these keys: \(verb.fields.map(\.name).joined(separator: ", "))")
    }
    return findings.count == before ? verb : nil
  }
}

extension Test {
  /// What only shows in the test as a whole.
  static func findings(
    in steps: [Step], of file: URL, isFresh: Bool, launch: [String: JSON], pose: Pose?, isForCover: Bool, store: [String: JSON]?, config: URL?,
    products: StoreKitFile?
  ) -> [Finding] {
    var findings: [Finding] = []
    if store != nil, !isFresh {
      findings.append(Finding(.error, file, "/store", "needs a `fresh` start: a store session begins before the app's launch"))
    } else if store != nil, config == nil {
      findings.append(Finding(.error, file, "/store", "has no .storekit file: name it with `--storekit`, or as its `config`"))
    }
    if !isFresh, !launch.isEmpty { findings.append(Finding(.warning, file, "/launch", "is not used: the test goes on with the app as it is")) }
    if isForCover, let pose, pose != .closed { findings.append(Finding(.error, file, "/launch/pose", "is `\(pose.rawValue)`, and \(coverOnly)")) }

    var known: [JSON: [String: JSON]] = [:], hasActed = false
    for step in steps {
      func add(_ severity: Finding.Severity, _ key: String, _ text: String) { findings.append(Finding(severity, step.file, step.pointer + key, text)) }

      if step.verb.driver == .store, store == nil { add(.error, "", "needs a `store` in the test: `\"store\": {}`") }
      if isForCover, let angle = step.angle, angle > 0 { add(.error, "", "opens the device, and \(coverOnly)") }
      if let products {
        for field in step.verb.fields {
          guard let value = step.fields[field.name] else { continue }
          let named: [String] = switch field.kind { case .product: [value.string ?? ""]; case .products: value.strings ?? []; default: [] }
          for product in named where !products.ids.contains(product) {
            add(.error, "/\(field.name)", "`\(product)` is not in \(products.url.lastPathComponent). It has: \(products.ids.sorted().joined(separator: ", "))")
          }
        }
      }
      for field in step.verb.fields {
        guard case .place = field.kind, let place = step.fields[field.name], place["at"] != nil, place["id"] == nil, place["label"] == nil else { continue }
        add(.note, "/\(field.name)", "is a place of the window: it fits the devices it was measured on")
      }

      // A check of something that was so before the step in front of it passes before the app has reacted.
      switch step.verb.name {
      case "pause": add(.note, "", "waits \(step.number("seconds") ?? "") s, however fast the app is")
      case "expect":
        let element = step.fields["on"] ?? .null
        let state = step.fields.filter { !["on", "do", "note", "timeout", "optional", "stays"].contains($0.key) && $0.value != false }
        let before = known[element].flatMap { ($0["gone"] == nil) == (state["gone"] == nil) ? $0 : nil }
        if hasActed, step.fields["stays"] == nil, let before, state.allSatisfy({ before[$0.key] == $0.value }) {
          add(.warning, "", "was already so before the step in front of it. Add `\"stays\": 3`, or first expect something that the step brings")
        }
        if hasActed { known = [:] }
        known[element] = (hasActed ? [:] : before ?? [:]).merging(state) { $1 }
        hasActed = false
      case "launch": (known, hasActed) = ([:], false)
      case "screenshot", "audit", "store.expect", "voiceOver", "voiceOver.expect", "voiceOver.on", "voiceOver.off": break
      default: hasActed = true
      }
    }
    return findings
  }
}

/// The products of a `.storekit` file.
public struct StoreKitFile: Sendable {
  public let url: URL
  public let ids: Set<String>

  public init(_ url: URL) throws {
    let file = try JSON(Data(contentsOf: url))
    let products = (file["products"]?.array ?? []) + (file["nonRenewingSubscriptions"]?.array ?? [])
      + (file["subscriptionGroups"]?.array ?? []).flatMap { $0["subscriptions"]?.array ?? [] }
    (self.url, ids) = (url, Set(products.compactMap { $0["productID"]?.string }))
  }
}
