// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

/// The keys of an object in a test file. The check, the JSON schema and the reference are made from the forms and the
/// table of verbs, so none of them can say something else.
public struct Form: Sendable {
  public let name: String
  public let about: String
  public let fields: [Field]
  /// Of each group exactly one key is given: `["on", "front"]`.
  public let oneOf: [[String]]

  init(_ name: String, _ about: String, _ fields: [Field], oneOf: [[String]] = []) {
    (self.name, self.about, self.fields, self.oneOf) = (name, about, fields, oneOf)
  }
}

public struct Field: Sendable {
  public indirect enum Kind: Sendable {
    case text, texts, values, flag, url
    /// A number above 0.
    case seconds
    /// A number, 0 or more.
    case days
    /// A number from 0 to 180.
    case degrees
    case choice([String])
    /// One of these numbers.
    case number([Int])
    /// A regular expression.
    case pattern
    /// An element, a point of the app's window, or a point of an element.
    case place
    /// An element.
    case element
    case product, products
    case permissions, includes, version, steps
    case form(Form)
  }

  public let name: String
  public let kind: Kind
  public let isRequired: Bool
  public let about: String

  static func needs(_ name: String, _ kind: Kind, _ about: String) -> Field { Field(name: name, kind: kind, isRequired: true, about: about) }
  static func may(_ name: String, _ kind: Kind, _ about: String) -> Field { Field(name: name, kind: kind, isRequired: false, about: about) }
}

public enum Device: String, Sendable, CaseIterable, Codable {
  case iphone, ipad

  public var title: String { self == .iphone ? "iPhone" : "iPad" }
}

/// How far a device that folds is open: an iPhone Duo.
public enum Pose: String, Sendable, CaseIterable, Codable {
  case closed, halfOpen, open

  /// The angle of its hinge, in degrees.
  public var angle: Double {
    switch self {
    case .closed: 0
    case .halfOpen: 90
    case .open: 180
    }
  }

  /// The screen that is lit then.
  public var screen: String { self == .closed ? "cover" : "inner" }
}

extension Form {
  /// The format's version that this program reads. A test of a newer minor version can hold a verb it does not know.
  public static let version = (major: 1, minor: 1)
  static let versionName = "e2e/\(version.major).\(version.minor)"

  /// How a device is held, in the names of Apple's `UIDeviceOrientation`; `landscape` is `landscapeLeft`. No app starts in the last two: it
  /// stands then as the device was held before it lay flat.
  static let orientations = ["portrait", "landscape", "landscapeLeft", "landscapeRight", "portraitUpsideDown", "faceUp", "faceDown"]

  /// The verbs, the keys and the values that came with a later minor version. A file that has one of them names that version, so that an
  /// older command says that it has to be updated.
  static let since = Dictionary(uniqueKeysWithValues: (["fold", "pose"] + orientations.dropFirst(2)).map { ($0, 1) })

  public static let launch = Form(
    "launch", "How the app starts.",
    [
      .may("arguments", .texts, "Launch arguments of the app."),
      .may("language", .text, "The app's language, such as `de`. Left out: `en`."),
      .may("region", .text, "The region for prices, dates and numbers, such as `DE`. Left out: `US`, also for a language such as `pt-BR`."),
      .may("appearance", .choice(["light", "dark"]), "Left out: `light`."),
      .may(
        "orientation", .choice(orientations.dropLast(2)),
        "How the device is held. `landscape` is `landscapeLeft`. Left out: `portrait`, or `landscape` for an app that allows nothing else on the device; an iPhone Duo that is not closed is held `portrait` for this app too."
      ),
      .may(
        "pose", .choice(Pose.allCases.map(\.rawValue)),
        "How far an iPhone Duo is open. A test with a `pose` is skipped on a device that does not fold. Left out: the run's `--pose`."),
      .may("permissions", .permissions, "Answers to the system's questions, given before the launch: `{\"photos\": \"grant\"}`."),
      .may("voiceOver", .flag, "`true`: VoiceOver is on before the launch. iOS 27 and later."),
    ])

  public static let store = Form(
    "store", "A test with this key, `{}` at least, has an App Store of its own, without the purchases of another test.",
    [
      .may("config", .text, "The app's `.storekit` file, seen from the folder of this file. Left out: the one named by `--storekit`."),
      .may(
        "dialogs", .choice(["off", "on"]),
        "`off`: a purchase goes through without the App Store's sheet. `on`: the sheet comes, for `store.confirm` or `store.cancel`. Left out: `off`."),
      .may("storefront", .text, "The App Store's country, in three letters: `DEU`. Left out: the file's."),
    ])

  public static let test = Form(
    "test", "A test: a file `<name>.json` in the folder of the tests.",
    [
      schema,
      .needs("title", .text, "What the test shows, in one line."),
      .may("about", .text, "What it protects, for a reader."),
      .may("target", .text, "The app's target, for a program that builds the app before the run."),
      .may("device", .choice(Device.allCases.map(\.rawValue)), "The only kind of device the test is for. Left out: it runs on both."),
      .may(
        "start", .choice(["fresh", "running"]),
        "`fresh`: the app is installed anew and launched. `running`: the test goes on with the app as it is. Left out: `fresh`."),
      .may("launch", .form(.launch), "How the app starts."),
      .may("store", .form(.store), "The test's own App Store."),
      .needs("steps", .steps, "The steps, in order. The first one that fails ends the test."),
    ])

  public static let shared = Form(
    "shared steps", "Steps that several tests use: a file `shared/<name>.json` in the folder of the tests.",
    [
      schema,
      .needs("title", .text, "Shown above the steps."),
      .may("about", .text, "What the steps are for, and the values they take, for a reader."),
      .needs("steps", .steps, "The steps, in order."),
    ])

  public static let defaults = Form(
    "defaults", "What the folder's tests have when they do not say it themselves.",
    [
      .may("launch", .form(.launch), "For every test. Without a `pose`: `--pose` is for a whole run."),
      .may("store", .form(.store), "For every test that has a `store`."),
    ])

  public static let settings = Form(
    "settings", "The folder's settings: a file `settings.json` in the folder of the tests.",
    [
      schema,
      .may("include", .includes, "Folders whose tests, shared steps and settings this folder has too."),
      .may("values", .values, "Texts that the folder's tests name as `${name}`."),
      .may("defaults", .form(.defaults), "What the folder's tests have when they do not say it themselves."),
    ])

  private static let schema = Field.needs("schema", .version, "The first version of the format that has all of the file: `e2e/1.0` or `e2e/1.1`.")

  /// The keys that every step may have beside those of its verb.
  public static let everyStep = Form(
    "every step", "Keys that every step may have.",
    [
      .may("note", .text, "Shown in place of the step's own sentence."),
      .may("timeout", .seconds, "How long the step waits for what it needs."),
      .may("optional", .flag, "`true`: the test goes on when the step fails."),
    ])
}

/// What `simctl privacy` can answer for an app, and the answers.
enum Permission {
  static let services = [
    "all", "calendar", "contacts", "contacts-limited", "location", "location-always", "media-library", "microphone", "motion", "photos",
    "photos-add", "reminders", "siri",
  ]
  static let answers = ["grant", "revoke", "reset"]
}
