// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// A step of a test, with the values filled in and the shared steps in place of a `use`.
public struct Step: Sendable {
  public let verb: Verb
  /// Its keys, `do` included.
  public let fields: [String: JSON]
  /// The title of the shared steps it belongs to.
  public let group: String?
  /// The file that holds it, and where in the file.
  public let file: URL
  public let pointer: String

  public init(verb: Verb, fields: [String: JSON], group: String? = nil, file: URL = URL(filePath: "/"), pointer: String = "") {
    (self.verb, self.fields, self.group, self.file, self.pointer) = (verb, fields, group, file, pointer)
  }

  /// The step in words.
  public var says: String { fields["note"]?.string ?? verb.says(self) }

  public var isOptional: Bool { fields["optional"]?.bool ?? false }

  /// Whether it touches the app or looks at it, not at the system or another app.
  public var isInApp: Bool { [.ui, .voiceOver].contains(verb.driver) && !isOutside }
  private var isOutside: Bool { fields["front"] != nil || fields["on"]?["in"] != nil }

  /// Seconds the step waits.
  public var timeout: Double { fields["timeout"]?.number ?? (isOutside ? Verb.longTimeout : verb.timeout) }

  /// The angle that a `fold` gives the hinge, in degrees.
  public var angle: Double? { verb.name == "fold" ? fields["angle"]?.number ?? Pose(rawValue: text("to"))?.angle : nil }

  // MARK: Words for the sentences

  func has(_ key: String) -> Bool { fields[key] != nil }
  func text(_ key: String) -> String { fields[key]?.string ?? "" }
  func texts(_ key: String) -> [String]? { fields[key]?.strings }
  func flag(_ key: String) -> Bool { fields[key]?.bool ?? false }
  func number(_ key: String) -> String? { fields[key]?.number?.plain }

  var on: String { place("on") }
  var product: String { Step.short(text("product")) }

  /// "home.play", "“Play”", "the point 56 % across, 29 % down", or the point of an element.
  func place(_ key: String) -> String {
    guard let place = fields[key]?.object else { return "" }
    var words = place["id"]?.string ?? place["label"]?.string.map { "“\($0)”" }
    if let app = place["in"]?.string { words = words.map { "\($0) in \(app == "system" ? "the system" : app)" } }
    guard let at = place["at"]?.array?.compactMap(\.number), at.count == 2 else { return words ?? "" }
    let point = "the point \((at[0] * 100).rounded().plain) % across, \((at[1] * 100).rounded().plain) % down"
    return words.map { "\(point) of \($0)" } ?? point
  }

  /// "lifetime" for "com.example.app.lifetime".
  static func short(_ product: String) -> String { product.split(separator: ".").last.map(String.init) ?? product }
}
