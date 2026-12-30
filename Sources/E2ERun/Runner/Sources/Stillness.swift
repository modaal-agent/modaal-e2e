// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only WITH GPL-3.0-linking-exception

import XCTest

extension Runner {
  /// The element, once it is there and stands still, and for a touch once its middle is on the screen and the screen takes touches.
  /// A bar can wait above the screen before it comes down, and a card slides in: a touch sent to where its button was misses it. So the
  /// element's frame has to be the same twice, 0.1 s apart, or 3 s have to pass.
  ///
  /// The window is measured at each look too. On an iPhone Duo it grows out of the app's icon for up to 0.5 s after the app came to the
  /// front, while the app's elements have their final places already. On a busy Mac its first frame had no element in it (iOS 27.2).
  func element(_ place: Place, _ timeout: Double, isTouched: Bool = true) throws -> XCUIElement {
    let found = find(place), window = place.app == nil ? window : root(place.app)
    var last: CGRect?, since: Date?, problem = ""
    let frame = try wait(timeout, every: 0.1) { () -> CGRect? in
      guard place.app != nil || isInFront else { problem = Runner.isAway; return nil }
      let now = look(at: found)?.frame
      defer { last = now }
      guard let now else { problem = "not there"; return nil }
      guard !isTouched || window.frame.contains(now.middle) else { problem = "off the screen"; return nil }
      since = since ?? Date()
      problem = "still moving"
      return now == last || Date().timeIntervalSince(since!) > 3 ? now : nil
    }
    guard let frame else { throw StepError("\(problem) after \(timeout.plain) s") }
    if place.app == nil { try screenSettled(around: frame.intersection(window.frame)) }
    return found
  }

  /// Waits until the screen takes touches. A screen that comes in lists its elements at their final places and takes no touches yet:
  /// a SpriteKit transition for up to 1 s, an app's own for up to 3 s. Only the picture tells. So the window and the touched place
  /// have to look the same for 0.3 s, or, on a screen that is always animated, less than a fifth of the window has to change for 1 s.
  /// After 5 s the touch is sent anyway.
  func screenSettled(around place: CGRect) throws {
    let window = window.frame, place = place.isEmpty ? window : place
    guard window.width > 0, window.height > 0 else { return }
    /// The part of the screen in 40 × 40 cells.
    func cells(_ screen: UIImage, _ part: CGRect) -> [UInt8] {
      let format = UIGraphicsImageRendererFormat(), x = 40 / part.width, y = 40 / part.height
      format.scale = 1
      let small = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40), format: format).image {
        $0.cgContext.interpolationQuality = .medium
        screen.draw(in: CGRect(x: -part.minX * x, y: -part.minY * y, width: screen.size.width * x, height: screen.size.height * y))
      }
      return (small.cgImage?.dataProvider?.data as Data?).map([UInt8].init) ?? []
    }
    func look() -> (window: [UInt8], place: [UInt8], at: Date) {
      autoreleasepool {
        let screen = picture
        return (cells(screen, window), cells(screen, place), Date())
      }
    }
    func change(_ a: [UInt8], _ b: [UInt8]) -> Double {
      Double(zip(a, b).filter { abs(Int($0) - Int($1)) > 6 }.count) / Double(max(a.count, 1))
    }
    var still = look(), calm = still
    let end = still.at.addingTimeInterval(5)
    while true {
      try rest(0)
      let now = look()
      if max(change(still.window, now.window), change(still.place, now.place)) > 0.01 { still = now }
      if change(calm.window, now.window) > 0.2 { calm = now }
      if now.at.timeIntervalSince(still.at) >= 0.3 || now.at.timeIntervalSince(calm.at) >= 1 || now.at > end { return }
    }
  }
}

extension CGRect {
  var middle: CGPoint { CGPoint(x: midX, y: midY) }
}

extension Double {
  /// "10" and "0.5".
  var plain: String { self == rounded() ? String(Int(self)) : String(self) }
}
