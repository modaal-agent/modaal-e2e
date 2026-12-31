// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only WITH GPL-3.0-linking-exception

import XCTest

extension Runner {
  func touch(_ step: Step) throws {
    let place = step.place("on"), timeout = step.timeout
    if step.isInApp { try comesToFront(timeout) }
    switch step.verb {
    case "swipe":
      swipe(try place.map { try element($0, timeout, isTouched: false) } ?? window, step.text("direction") ?? "up")
    case "scrollTo":
      try scroll(to: place!, up: step.text("direction") != "down", from: step.place("from"), timeout)
    case "drag":
      let from = try point(place!, timeout), to = coordinate(of: step.place("to")!)
      from.press(forDuration: 0.05, thenDragTo: to, withVelocity: 600, thenHoldForDuration: step.number("hold") ?? 0)
    case "type":
      let field = try element(place!, timeout)
      type(step.text("text") ?? "", into: field) { tap(field) }
    case "clear":
      let field = try element(place!, timeout), text = field.value as? String ?? ""
      type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: text.count), into: field) {
        // Behind the text, where the cursor goes to its end.
        if isVoiceOverOn { tap(field) } else { field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap() }
      }
      let left = field.value as? String ?? ""
      if !left.isEmpty, left != field.placeholderValue { throw StepError("still shows “\(left)”") }
    default:
      let seconds = step.number("seconds") ?? 1
      if place!.at == nil {
        let found = try element(place!, timeout)
        switch step.verb {
        case "tap": tap(found)
        case "doubleTap": found.doubleTap()
        default: found.press(forDuration: seconds)
        }
      } else {
        let point = try point(place!, timeout)
        switch step.verb {
        case "tap": tap(point)
        case "doubleTap": point.doubleTap()
        default: point.press(forDuration: seconds)
        }
      }
    }
  }

  /// While VoiceOver is on, a touch only moves VoiceOver to its place. For a double tap after it VoiceOver touches the place itself: the
  /// app gets one touch of 0.05 s. What an app does for VoiceOver alone is not called, and XCTest has no call for it.
  func tap(_ element: XCUIElement) { tap(element.tap, element.doubleTap) }
  private func tap(_ point: XCUICoordinate) { tap(point.tap, point.doubleTap) }

  private func tap(_ once: () -> Void, _ twice: () -> Void) {
    for attempt in 1...3 {
      let began = Date()
      once()
      guard isVoiceOverOn else { return }
      // At times the app gets each touch too, for minutes. With iOS 27.3 it holds that touch and does nothing for VoiceOver's own, until
      // VoiceOver is started anew. XCTest tells by its time: it waits 5 s for an app to take a touch.
      guard #available(iOS 27.3, *), attempt < 3, Date().timeIntervalSince(began) < 5 else { break }
      try? restartVoiceOver()
    }
    // Not three taps: the app gets them as one touch of 1.1 s, which opens a text field's menu (iOS 27.3).
    twice()
  }

  /// Types into a text field that `touch` touches. A touch that got lost is done once more: XCTest typed nothing then, and said why.
  private func type(_ text: String, into field: XCUIElement, _ touch: () -> Void) {
    touch()
    field.typeText(text)
    guard issue?.contains("keyboard focus") == true else { return }
    issue = nil
    touch()
    field.typeText(text)
  }

  /// Touches a button of the system until it has gone, and its sheet or message with it. One that is still coming in can miss a touch.
  /// `false`: it is still there at the end of its time.
  func close(_ button: XCUIElement, _ timeout: Double) throws -> Bool {
    var last: CGRect?
    return try wait(timeout, every: 0.1) { () -> Bool? in
      let now = look(at: button)?.frame
      defer { last = now }
      guard let now else { return true }
      guard now == last else { return nil }
      tap(button)
      return try wait(2) { button.exists ? nil : true }
    } != nil
  }

  /// The place once it can be touched.
  private func point(_ place: Place, _ timeout: Double) throws -> XCUICoordinate {
    if place.isElement {
      _ = try element(place, timeout)
    } else {
      try screenSettled(around: CGRect(origin: position(of: place), size: .zero).insetBy(dx: -20, dy: -20))
    }
    return coordinate(of: place)
  }

  private func coordinate(of place: Place) -> XCUICoordinate {
    (place.isElement ? find(place) : window).coordinate(withNormalizedOffset: place.middle)
  }

  /// Where a place is, in the app's own coordinates. A coordinate's `screenPoint` does not turn with an app that is held sideways.
  private func position(of place: Place) -> CGPoint {
    let frame = (place.isElement ? find(place) : window).frame
    return CGPoint(x: frame.minX + frame.width * place.middle.dx, y: frame.minY + frame.height * place.middle.dy)
  }

  /// A drag across the middle. XCTest's `swipeUp()` moved nothing in an app held sideways.
  private func swipe(_ element: XCUIElement, _ way: String) {
    let ends: (CGVector, CGVector) = switch way {
    case "down": (CGVector(dx: 0.5, dy: 0.2), CGVector(dx: 0.5, dy: 0.8))
    case "left": (CGVector(dx: 0.8, dy: 0.5), CGVector(dx: 0.2, dy: 0.5))
    case "right": (CGVector(dx: 0.2, dy: 0.5), CGVector(dx: 0.8, dy: 0.5))
    default: (CGVector(dx: 0.5, dy: 0.8), CGVector(dx: 0.5, dy: 0.2))
    }
    element.coordinate(withNormalizedOffset: ends.0)
      .press(forDuration: 0.05, thenDragTo: element.coordinate(withNormalizedOffset: ends.1), withVelocity: .fast, thenHoldForDuration: 0)
  }

  /// Drags until the element is in the middle of the window, or as near as the list goes: a row can lie inside the window and behind
  /// the list's edge. At 350 points a second a list moves as far as the finger. At XCTest's default, 500, it runs on, past a row that
  /// it has not shown yet.
  private func scroll(to place: Place, up: Bool, from: Place?, _ timeout: Double) throws {
    let element = find(place), end = Date(timeIntervalSinceNow: timeout)
    // The system's sheets lie over the app.
    let window = window(of: place.app == "system" && isInFront ? app : root(place.app))
    var frame = window.frame
    let start = from.map(position).map { CGVector(dx: ($0.x - frame.minX) / frame.width, dy: ($0.y - frame.minY) / frame.height) }
    var last: CGRect?, stuck = 0
    while Date() < end {
      // How far the list has to go, in fractions of the window. A row it does not hold yet is below, or above.
      let most = start == nil ? 0.6 : 0.4
      var way = up ? most : -most
      if let now = self.frame(of: element, in: place.app) {
        frame = window.frame
        let height = (now.midY - frame.minY) / frame.height
        stuck = now == last ? stuck + 1 : 0
        if (0.2...0.8).contains(height) || stuck == 3 { break }
        (last, way) = (now, max(-most, min(most, height - 0.5)))
      }
      // A drag that moved nothing is repeated from higher up, twice: a row with a slider or a button can keep a drag for itself.
      let low = (start?.dy ?? 0.5 + abs(way) / 2) - 0.13 * Double(stuck), high = low - abs(way), across = start?.dx ?? 0.5
      func point(_ height: Double) -> XCUICoordinate { window.coordinate(withNormalizedOffset: CGVector(dx: across, dy: max(height, 0.05))) }
      point(way > 0 ? low : high).press(forDuration: 0.05, thenDragTo: point(way > 0 ? high : low), withVelocity: 350, thenHoldForDuration: 0)
      try rest(0.1)
    }
    guard let last = self.frame(of: element, in: place.app) else { throw StepError("not found after scrolling for \(timeout.plain) s") }
    if !window.frame.contains(last.middle) { throw StepError("still off the screen after scrolling") }
  }
}
