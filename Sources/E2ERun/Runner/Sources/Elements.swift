// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only WITH GPL-3.0-linking-exception

import XCTest

extension Runner {
  /// The element of a place. It need not be there yet.
  func find(_ place: Place) -> XCUIElement {
    let all = root(place.app).descendants(matching: .any)
    return if let id = place.id { all.with(id: id) } else { all.matching(NSPredicate(format: "label == %@", place.label ?? "")).firstMatch }
  }

  /// The app, the system's messages and sheets, or another app.
  func root(_ name: String?) -> XCUIApplication {
    switch name {
    case nil: app
    case "system": springboard
    case let name?: XCUIApplication(bundleIdentifier: name)
    }
  }

  /// The app's window. On a device with two screens, such as an open iPhone Duo, the main screen is the dark cover display, and
  /// the frame of the app itself lies on its side.
  var window: XCUIElement { XCUIScreen.screens.count == 1 ? app : app.windows.firstMatch }

  /// The screen the app is on.
  var picture: UIImage {
    (XCUIScreen.screens.count == 1 || app.state != .runningForeground ? XCUIScreen.main.screenshot() : window.screenshot()).image
  }

  /// The element as it is now, or `nil` when it is not there. XCTest notes a failure for a value of an element that has just gone, and
  /// none for a snapshot. Without `exists` in front, a snapshot of an element that is not there takes 2 s (iOS 27.2). While the screen
  /// changes, the snapshot of an element that stays can fail too, so `exists` alone says that one has gone.
  func look(at element: XCUIElement) -> XCUIElementSnapshot? {
    for _ in 0..<20 {
      guard element.exists else { return nil }
      if let seen = try? element.snapshot() { return seen }
    }
    return nil
  }

  func takePicture(_ step: Step) throws {
    // The element can lie off the screen: the App Store's sheet is taller than an iPhone held sideways, and its title is above it.
    if let place = step.place("on") { _ = try element(place, step.timeout, isTouched: false) }
    // A picture of an app held sideways lies on its side as a PNG. The image knows its orientation, so it is drawn upright.
    let image = picture, format = UIGraphicsImageRendererFormat(), path = step.text("path") ?? ""
    format.scale = image.scale
    let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
    // At this quality 45 pictures of a game on an iPad took 53 MB in place of 294 MB, and its texts stay clear (iOS 27.2).
    let file = path.hasSuffix(".jpg")
      ? renderer.jpegData(withCompressionQuality: 0.85) { _ in image.draw(at: .zero) } : renderer.pngData { _ in image.draw(at: .zero) }
    try file.write(to: URL(fileURLWithPath: path))
  }

  /// Every element with an identifier, a label or a value, and its frame in fractions of the window: left, top, right, bottom.
  func elements(of app: XCUIApplication) -> [[String: Any]] {
    let window = app.frame
    var rows: [[String: Any]] = []
    func add(_ part: XCUIElementSnapshot) {
      let value = part.value as? String ?? ""
      if part.elementType != .application, !(part.identifier.isEmpty && part.label.isEmpty && value.isEmpty) {
        let frame = [
          part.frame.minX / window.width, part.frame.minY / window.height, part.frame.maxX / window.width, part.frame.maxY / window.height,
        ]
        var row: [String: Any] = ["kind": Self.names[part.elementType] ?? "other"]
        // An element without a place has an infinite frame, and JSON has no such number.
        if frame.allSatisfy(\.isFinite) { row["frame"] = frame.map { ($0 * 1000).rounded() / 1000 } }
        for (key, text) in [("id", part.identifier), ("label", part.label), ("value", value)] where !text.isEmpty { row[key] = text }
        rows.append(row)
      }
      part.children.forEach(add)
    }
    if window.width > 0, let all = look(at: app) { add(all) }
    return rows
  }

  private static let names: [XCUIElement.ElementType: String] = [
    .alert: "alert", .button: "button", .cell: "cell", .image: "image", .key: "key", .keyboard: "keyboard", .link: "link",
    .navigationBar: "navigation bar", .picker: "picker", .scrollView: "scroll view", .searchField: "search field",
    .secureTextField: "secure text field", .segmentedControl: "segmented control", .sheet: "sheet", .slider: "slider", .staticText: "text",
    .switch: "switch", .tabBar: "tab bar", .table: "table", .textField: "text field", .textView: "text view", .toggle: "toggle",
    .toolbar: "toolbar", .webView: "web view", .window: "window",
  ]

  /// Apple's own findings for the screen: an element without a description, a small touch area, low contrast. The audit changes the
  /// app's text size. One that XCTest gave up can leave it changed, and the next one sets it back (iOS 27.2).
  func audit(_ timeout: Double) throws -> [[String: Any]] {
    var found: [[String: Any]] = []
    try again(timeout) {
      found = []
      try app.performAccessibilityAudit { issue in
        let name = issue.element.map { $0.identifier.isEmpty ? $0.label : $0.identifier } ?? ""
        found.append(["says": issue.compactDescription, "more": issue.detailedDescription, "on": name])
        return true  // It fails nothing.
      }
    }
    return found
  }
}

extension XCUIElementQuery {
  /// The first element with this identifier. XCTest's `matching(identifier:)` also takes one whose label, value or placeholder it is.
  func with(id: String) -> XCUIElement { matching(NSPredicate(format: "identifier == %@", id)).firstMatch }
}
