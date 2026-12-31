// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

/// The reference of the format in Markdown, made from the forms and the verbs.
public enum Reference {
  static let place = [
    ("id", "The accessibility identifier. It does not follow the language."),
    ("label", "The accessibility label, for an element without an identifier."),
    ("in", "`system`: one of the system's messages and sheets. A bundle id: another app."),
    (
      "at",
      "Fractions from the top left, `[0.5, 0.8]`: of the app's window, for a drawing without an element, or of the element beside it. A place of the window fits the devices it was measured on."
    ),
  ]

  public static var markdown: String {
    var text = """
      # Reference of \(Form.versionName)

      `e2e reference` prints this page. [The guide](format.md) shows how the parts work together.

      A file names the format's version as its `schema`. These words came with `e2e/1.1`: \(words(since: 1)).

      """
    for (title, form) in [
      ("A test", Form.test), ("`launch`", .launch), ("`store`", .store), ("Shared steps", .shared), ("The folder's settings", .settings),
      ("`defaults`", .defaults), ("A package in `include`", Check.package),
    ] {
      text += "\n## \(title)\n\n\(form.about)\n\n" + list(form.fields, form.oneOf)
    }
    text += "\n## A step\n\n`do` names what the step does. Every step but `use` may have these keys too:\n\n" + list(Form.everyStep.fields, [])
    text += "\nA step waits \(Verb.usualTimeout.plain) s for what it needs, or what is named below. For the system or another app it waits \(Verb.longTimeout.plain) s.\n"
    text += "\n## An element, or a place\n\nThe value of `on`, `to` and `from`. An element has an `id` or a `label`. A place can have `at` too, or alone.\n\n"
    text += place.map { "- `\($0)`: \($1)\n" }.joined()
    for driver in Verb.Driver.allCases {
      text += "\n## \(title(driver))\n"
      if let about = about(driver) { text += "\n\(about)\n" }
      for verb in Verb.all where verb.driver == driver {
        text += "\n### `\(verb.name)`\n\n\(verb.about)" + (verb.timeout == Verb.usualTimeout ? "" : " Waits \(verb.timeout.plain) s.") + "\n"
        if !verb.fields.isEmpty { text += "\n" + list(verb.fields, verb.oneOf) }
      }
    }
    return text
  }

  private static func words(since minor: Int) -> String {
    Form.since.filter { $0.value == minor }.keys.sorted().map { "`\($0)`" }.joined(separator: ", ")
  }

  private static func title(_ driver: Verb.Driver) -> String {
    switch driver {
    case .file: "Shared steps in a test"
    case .ui: "Touches and checks"
    case .voiceOver: "VoiceOver"
    case .device: "The app"
    case .store: "The App Store"
    }
  }

  private static func about(_ driver: Verb.Driver) -> String? {
    switch driver {
    case .voiceOver: "Needs Xcode 27 and a simulator with iOS 27 or later. The words follow the app's language."
    case .store: "For a test with a `store`. Needs a simulator with iOS 27 or later: on iOS 26.5 the products do not load."
    default: nil
    }
  }

  private static func list(_ fields: [Field], _ oneOf: [[String]]) -> String {
    let one = Set(oneOf.flatMap { $0 })
    return fields.map { field in
      let need = field.isRequired ? ", needed" : one.contains(field.name) ? ", one of \(oneOf[0].map { "`\($0)`" }.joined(separator: " and ")) is needed" : ""
      return "- `\(field.name)` (\(words(field.kind))\(need)): \(field.about)\n"
    }.joined()
  }

  private static func words(_ kind: Field.Kind) -> String {
    switch kind {
    case .text, .version, .product: "text"
    case .texts, .products: "list of texts"
    case .values: "object of texts"
    case .flag: "`true` or `false`"
    case .url: "address"
    case .seconds: "seconds"
    case .days: "days"
    case .degrees: "degrees, 0 to 180"
    case .choice(let choices): choices.map { "`\($0)`" }.joined(separator: ", ")
    case .number(let choices): choices.map(String.init).joined(separator: ", ")
    case .pattern: "regular expression"
    case .place: "place"
    case .element: "element"
    case .permissions: "object: " + Permission.services.map { "`\($0)`" }.joined(separator: ", ") + ", each " + Permission.answers.map { "`\($0)`" }.joined(separator: ", ")
    case .includes: "list of folders and packages"
    case .steps: "list of steps"
    case .form: "object"
    }
  }
}
