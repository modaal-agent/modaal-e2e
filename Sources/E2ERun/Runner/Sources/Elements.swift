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

  /// The app's window. On an open iPhone Duo the frame of the app itself lies on its side.
  var window: XCUIElement { window(of: app) }

  func window(of app: XCUIApplication) -> XCUIElement { XCUIScreen.screens.count == 1 ? app : app.windows.firstMatch }

  /// The part of the screen that a place's app has. For the system that is the whole screen, by its picture: SpringBoard's own frame turns
  /// with an app only while a sheet is over it, and on an iPhone Duo it is always the cover screen's (iOS 27.3).
  func room(of name: String?) -> CGRect {
    name == "system" ? CGRect(origin: .zero, size: picture.size) : window(of: root(name)).frame
  }

  /// The screen that is lit. An app stands on its head on a device that is held upside down, and on the inner screen of an iPhone Duo held
  /// `landscapeRight`. XCTest calls such a picture `up` (iOS 26.5 to 27.3; the inner screen's with iOS 27.2).
  var picture: UIImage {
    let image = lit.image
    guard held == .portraitUpsideDown || held == .landscapeRight, image.imageOrientation == .up, let pixels = image.cgImage, stands == .down
    else { return image }
    return UIImage(cgImage: pixels, scale: image.scale, orientation: .down)
  }

  /// Of an iPhone Duo's two screens, XCTest's main one is the lit one from iOS 27.3 on, and always the cover before. There the app's window
  /// is on the lit one, and in the background it is the one whose picture has more bytes for its size: a dark screen's is black.
  private var lit: XCUIScreenshot {
    guard XCUIScreen.screens.count > 1 else { return XCUIScreen.main.screenshot() }
    if #available(iOS 27.3, *) {
      // While the device folds, the main one can be off already, and a screen that is off has no picture.
      for _ in 0..<40 {
        if let picture = quietly({ XCUIScreen.main.screenshot() }) { return picture }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
      }
      return XCUIScreen.main.screenshot()
    }
    if isInFront { return window.screenshot() }
    func bytes(_ picture: XCUIScreenshot) -> Double { Double(picture.pngRepresentation.count) / (picture.image.size.width * picture.image.size.height) }
    return XCUIScreen.screens.map { $0.screenshot() }.max { bytes($0) < bytes($1) } ?? XCUIScreen.main.screenshot()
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

  /// Where the element is, or `nil` when it is not there. While the screen is turned, a snapshot has the system's elements at wrong places:
  /// the App Store's sheet 236 points beside its own on an iPhone 17 held sideways, 141 on an open iPhone Duo held upright (iOS 27.3). The
  /// element's own frame is right everywhere, and takes 0.1 s more.
  func frame(of element: XCUIElement, in app: String?) -> CGRect? {
    guard let seen = look(at: element)?.frame else { return nil }
    if app == nil { return seen }
    return quietly { element.frame }  // It can go between the two.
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

  /// Every element with an identifier, a label or a value, and its frame in fractions of the window: left, top, right, bottom. The
  /// system's have no frame while the screen is turned, because a snapshot has them at wrong places then.
  func elements(of name: String?) -> [[String: Any]] {
    let window = room(of: name), hasPlaces = name == nil || picture.imageOrientation == .up
    var rows: [[String: Any]] = []
    func add(_ part: XCUIElementSnapshot) {
      let value = part.value as? String ?? ""
      if part.elementType != .application, !(part.identifier.isEmpty && part.label.isEmpty && value.isEmpty) {
        let place = part.frame.offsetBy(dx: -window.minX, dy: -window.minY)
        let frame = [place.minX / window.width, place.minY / window.height, place.maxX / window.width, place.maxY / window.height]
        var row: [String: Any] = ["kind": Self.names[part.elementType] ?? "other"]
        // An element without a place has an infinite frame, and JSON has no such number.
        if hasPlaces, frame.allSatisfy(\.isFinite) { row["frame"] = frame.map { ($0 * 1000).rounded() / 1000 } }
        for (key, text) in [("id", part.identifier), ("label", part.label), ("value", value)] where !text.isEmpty { row[key] = text }
        rows.append(row)
      }
      part.children.forEach(add)
    }
    if window.width > 0, let all = look(at: root(name)) { add(all) }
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
