// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

/// What a step can do: its `do`. This table is the only declaration of the verbs. Beside its row a verb has a case where it is
/// performed: in the command (`Session.perform`) or, for most, in the runner (`Runner.perform`).
public struct Verb: Sendable {
  public enum Driver: String, Sendable, CaseIterable {
    /// Replaced by the steps of a shared file.
    case file
    case ui, voiceOver, device, store
  }

  public let name: String
  public let driver: Driver
  public let about: String
  public let fields: [Field]
  /// Of each group exactly one key is given.
  public let oneOf: [[String]]
  /// Seconds the step waits when it names no `timeout`.
  public let timeout: Double
  /// The step in words, for a list of steps and for the results.
  let says: @Sendable (Step) -> String

  init(
    _ name: String, _ driver: Driver, _ about: String, _ fields: [Field] = [], oneOf: [[String]] = [], timeout: Double = Verb.usualTimeout,
    says: @escaping @Sendable (Step) -> String
  ) {
    (self.name, self.driver, self.about, self.fields, self.oneOf) = (name, driver, about, fields, oneOf)
    (self.timeout, self.says) = (timeout, says)
  }

  /// Long enough for a slow Mac in a simulator's first minutes: there an app heard of a purchase after 12 s (iOS 27.2).
  public static let usualTimeout = 30.0
  /// For what goes through many elements, and for what comes from outside the app. The App Store's first sheet on a new simulator starts
  /// processes of its own: 9 to 21 s on one Mac, 17 to over 30 s on GitHub's. VoiceOver can say nothing for its first minute.
  public static let longTimeout = 90.0

  public static func named(_ name: String) -> Verb? { all.first { $0.name == name } }

  public static let all: [Verb] = [
    Verb(
      "use", .file, "The steps of `shared/<steps>.json`, with the values it asks for.",
      [
        .needs("steps", .text, "The name of the shared file."),
        .may("with", .values, "Texts for the `${name}` of the shared steps."),
      ]
    ) { "Use \($0.text("steps"))" },

    // MARK: Touches

    Verb("tap", .ui, "Touches an element or a place.", [on]) { "Tap \($0.on)" },
    Verb("doubleTap", .ui, "Touches it twice.", [on]) { "Tap \($0.on) twice" },
    Verb(
      "press", .ui, "Holds a finger on it.",
      [on, .may("seconds", .seconds, "How long. Left out: 1.")]
    ) { "Hold \($0.on) for \($0.number("seconds") ?? "1") s" },
    Verb("type", .ui, "Taps a field and types into it.", [field, .needs("text", .text, "The text.")]) { "Type “\($0.text("text"))” into \($0.on)" },
    Verb("clear", .ui, "Taps a field and deletes its text.", [field]) { "Empty \($0.on)" },
    Verb(
      "swipe", .ui, "Moves a finger across an element, or across the app's window.",
      [
        .needs("direction", .choice(["up", "down", "left", "right"]), "The way the finger goes."),
        .may("on", .element, "Left out: the window."),
      ]
    ) { "Swipe \($0.text("direction")) on \($0.has("on") ? $0.on : "the screen")" },
    Verb(
      "scrollTo", .ui, "Drags until the element is in the middle of the screen, or as near to it as the list goes.",
      [
        .needs("on", .element, "The element looked for."),
        .may(
          "direction", .choice(["up", "down"]),
          "The way the finger goes while the element is not in the list yet: `up` looks below, `down` above. Left out: `up`."),
        .may(
          "from", .place,
          "The lower end of the finger's way, up or down, for a list whose rows keep a drag for themselves. Left out: the way lies around the middle of the window."
        ),
      ], timeout: longTimeout
    ) { "Scroll to \($0.on)" },
    Verb(
      "drag", .ui, "Drags from one place to another.",
      [
        .needs("on", .place, "Where the finger goes down. An element without `at`: its middle."),
        .needs("to", .place, "Where it goes up."),
        .may("hold", .seconds, "How long the finger rests at the end before it goes up."),
      ]
    ) { step in "Drag \(step.on) to \(step.place("to"))" + (step.number("hold").map { ", and hold it there for \($0) s" } ?? "") },
    Verb(
      "rotate", .ui, "Turns the device. A warning in the results says when the app did not turn with it.",
      [
        .needs(
          "to", .choice(Form.orientations),
          "How it is held from here on. `landscapeLeft`, or `landscape`, has the top of the device on the left. `faceUp` lays it on its back, and `faceDown` on its screen."
        )
      ]
    ) { held[$0.text("to")] ?? "" },
    Verb(
      "fold", .ui, "Opens or closes an iPhone Duo. A test with this step is skipped on a device that does not fold, unless the step is `optional`.",
      [
        .may(
          "to", .choice(Pose.allCases.map(\.rawValue)),
          "`closed` is 0°, `halfOpen` 90° and `open` 180°. The step waits until the app is on the cover screen, or for the other two on the inner screen."),
        .may("angle", .degrees, "The hinge's angle, in place of `to`. Which screen is lit then depends on the angle before, and the step does not compare it."),
      ], oneOf: [["to", "angle"]]
    ) { step in
      switch Pose(rawValue: step.text("to")) {
      case .closed: "Close the device"
      case .halfOpen: "Open the device half way"
      case .open: "Open the device"
      case nil: "Fold the device to \(step.number("angle") ?? "")°"
      }
    },

    // MARK: Checks

    Verb(
      "expect", .ui, "Waits until an element is there and shows what is given, or until an app is in front.",
      [
        .may("on", .element, "The element. It can lie off the screen, below in a list."),
        .may("front", .text, "The bundle id of the app that comes to the front, such as `com.apple.mobilesafari`."),
        .may("gone", .flag, "`true`: waits until the element is gone."),
        .may("text", .text, "What it shows: its value, or its label when it has no value."),
        .may("label", .text, "Its accessibility label."),
        .may("value", .text, "Its accessibility value."),
        .may("matches", .pattern, "A regular expression that is found in what it shows."),
        .may("stays", .seconds, "It must then stay so for this long. Needed where it was already so before the step in front."),
      ], oneOf: [["on", "front"]]
    ) { step in
      if step.has("front") { return "\(step.text("front")) is in front" }
      let shows = [("text", "shows"), ("label", "is called"), ("value", "has the value")].compactMap { key, words in
        step.has(key) ? "\(words) “\(step.text(key))”" : nil
      } + (step.has("matches") ? ["shows a text with “\(step.text("matches"))”"] : [])
      let state = step.flag("gone") ? "is gone" : shows.isEmpty ? "is there" : shows.joined(separator: " and ")
      return "\(step.on) \(state)" + (step.number("stays").map { ", and stays so for \($0) s" } ?? "")
    },
    Verb(
      "screenshot", .ui, "Takes a picture of the screen.",
      [
        .needs("name", .text, "The picture's name in the results."),
        .may("on", .element, "The picture is taken once this element stands still."),
        .may("screen", .text, "Your own name of the screen, passed on in the results."),
      ]
    ) { "Picture: \($0.text("name"))" + ($0.has("on") ? ", once \($0.on) stands still" : "") },
    Verb(
      "audit", .ui, "Runs Apple's accessibility audit on the screen. Its findings go into the results and fail nothing.", timeout: longTimeout
    ) { _ in "Apple's accessibility audit" },

    // MARK: VoiceOver

    Verb(
      "voiceOver", .voiceOver, "Goes through the screen as swipes to the right do, and compares what VoiceOver says for each element.",
      [.needs("reads", .texts, "What it says, in its order: an element's label and its kind, `Close Button`.")], timeout: longTimeout
    ) { step in
      let count = step.texts("reads")?.count ?? 0
      return "VoiceOver reads \(count == 1 ? "1 element" : "\(count) elements, in this order")"
    },
    Verb("voiceOver.on", .voiceOver, "Turns VoiceOver on. `tap` works while it is on, as an ordinary touch.") { _ in "Turn VoiceOver on" },
    Verb("voiceOver.off", .voiceOver, "Turns VoiceOver off.") { _ in "Turn VoiceOver off" },
    Verb(
      "voiceOver.expect", .voiceOver, "Waits until VoiceOver has said it: where it went after a screen came or changed.",
      [
        .may("says", .text, "What it said last, in full. The app's name can stand before it."),
        .may("matches", .pattern, "A regular expression that is found in it."),
      ], oneOf: [["says", "matches"]], timeout: longTimeout
    ) { "VoiceOver says “\($0.has("says") ? $0.text("says") : $0.text("matches"))”" },

    // MARK: The app

    Verb(
      "launch", .device, "Ends the app and launches it again, with its data.",
      [
        .may("arguments", .texts, "Left out: the test's."),
        .may("language", .text, "Left out: the test's."),
        .may("region", .text, "Left out: the test's."),
      ]
    ) { step in
      let arguments = step.texts("arguments").map { $0.isEmpty ? " without arguments" : " with \($0.joined(separator: " "))" } ?? ""
      return "Launch the app again\(arguments)" + (step.has("language") ? ", in \(step.text("language"))" : "")
    },
    Verb("end", .device, "Ends the app.") { _ in "End the app" },
    Verb("home", .device, "Goes to the Home Screen. The app stays in the background.") { _ in "Go to the Home Screen" },
    Verb("return", .device, "Comes back to the app.") { _ in "Come back to the app" },
    Verb("open", .device, "Opens a link, as another app would.", [.needs("url", .url, "The address.")]) { "Open \($0.text("url"))" },
    Verb(
      "pause", .device, "Waits. For a screen that starts to move by itself, where nothing on it tells when.",
      [.needs("seconds", .seconds, "How long.")]
    ) { "Wait \($0.number("seconds") ?? "") s" },

    // MARK: The App Store

    Verb("store.confirm", .store, "Buys in the App Store's sheet, and closes the message after it.", timeout: longTimeout) { _ in
      "Buy in the App Store's sheet"
    },
    Verb("store.cancel", .store, "Closes the App Store's sheet without a purchase.", timeout: longTimeout) { _ in "Close the App Store's sheet" },
    Verb(
      "store.dialogs", .store, "Shows the App Store's sheets from here on, or hides them.",
      [onOrOff("`off`: a purchase goes through without a sheet.")]
    ) { "\($0.text("to") == "off" ? "Hide" : "Show") the App Store's sheets" },
    Verb("store.buy", .store, "Buys a product outside the app, as on another device.", [product]) { "Buy \($0.product) outside the app" },
    Verb("store.refund", .store, "Refunds the last purchase of a product.", [product]) { "Refund \($0.product)" },
    Verb(
      "store.askToBuy", .store, "Turns Ask to Buy on or off: a purchase then waits for a parent's answer.",
      [onOrOff("`off`: purchases go through again.")]
    ) { "Turn Ask to Buy \($0.text("to") == "off" ? "off" : "on")" },
    Verb("store.approve", .store, "The parent approves the purchase that waits.", [product]) { "The parent approves \($0.product)" },
    Verb(
      "store.decline", .store,
      "The parent declines the purchase that waits. On the simulators of iOS 27.0 to 27.3 the app gets the product nevertheless.", [product]
    ) { "The parent declines \($0.product)" },
    Verb("store.stopRenewal", .store, "The customer stops the renewal of a subscription.", [product]) { "Stop the renewal of \($0.product)" },
    Verb(
      "store.expire", .store,
      "Ends a subscription now. The step takes 16 s: StoreKit answers an app from a copy of the purchases that can be 15 s old.", [product]
    ) { "End \($0.product)" },
    Verb(
      "store.renewEvery", .store, "How long a subscription's period lasts from here on.",
      [.needs("seconds", .number([2, 10, 30, 60, 300, 900]), "How long.")]
    ) { "A subscription renews every \($0.number("seconds") ?? "") s" },
    Verb(
      "store.fail", .store, "The App Store answers with an error from here on, as without a connection.",
      [
        .needs("what", .choice(["loadProducts", "purchase"]), "What fails."),
        onOrOff("`off`: it works again."),
      ]
    ) { step in
      let what = step.text("what") == "purchase" ? "A purchase" : "Loading the products"
      return step.text("to") == "off" ? "\(what) works again" : "\(what) fails"
    },
    Verb(
      "store.expect", .store, "Waits until the store's purchases are as given. Keys that are left out are not compared.",
      [
        .may("owned", .products, "The products the customer has now, without the refunded and the ended ones. `[]`: none."),
        .may("pending", .products, "The products that wait for a parent's answer."),
        .may("renews", .flag, "Whether a subscription renews."),
        .may("lasts", .days, "The days from a subscription's purchase to its end."),
      ]
    ) { step in
      func names(_ key: String) -> String? { step.texts(key).map { $0.isEmpty ? "nothing" : $0.map(Step.short).joined(separator: ", ") } }
      let says = [
        names("owned").map { "the customer owns \($0)" }, names("pending").map { "\($0) waits for a parent" },
        step.has("renews") ? step.flag("renews") ? "the subscription renews" : "no subscription renews" : nil,
        step.number("lasts").map { "the subscription lasts \($0) days" },
      ]
      let sentence = says.compactMap { $0 }.joined(separator: ", ")
      return sentence.prefix(1).uppercased() + sentence.dropFirst()
    },
  ]

  private static let held = [
    "portrait": "Hold the device upright", "landscape": "Hold the device sideways", "landscapeLeft": "Hold the device sideways, its top to the left",
    "landscapeRight": "Hold the device sideways, its top to the right", "portraitUpsideDown": "Hold the device upside down",
    "faceUp": "Lay the device on its back", "faceDown": "Lay the device on its screen",
  ]
  private static let on = Field.needs("on", .place, "The element, a point of the window, or a point of an element.")
  private static let field = Field.needs("on", .element, "The field.")
  private static let product = Field.needs("product", .product, "The product's id.")
  private static func onOrOff(_ about: String) -> Field { .may("to", .choice(["on", "off"]), "\(about) Left out: `on`.") }
}
