// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only WITH GPL-3.0-linking-exception

import XCTest

/// How the device is held, and how far an iPhone Duo is open.
extension Runner {
  // MARK: Held

  private static let ways: [String: UIDeviceOrientation] = [
    "portrait": .portrait, "landscape": .landscapeLeft, "landscapeLeft": .landscapeLeft, "landscapeRight": .landscapeRight,
    "portraitUpsideDown": .portraitUpsideDown, "faceUp": .faceUp, "faceDown": .faceDown,
  ]

  /// Turns the device, and waits until the app has turned with it. On a slow Mac that took 1.6 s at most; an app that does not turn costs
  /// 5 s. With `isMoved` another program has turned the device, and the app followed 0.6 to 1.4 s later (iOS 27.2).
  func rotate(_ step: Step) throws -> [String: Any] {
    let way = Runner.ways[step.text("to") ?? ""] ?? .portrait, isMoved = step.flag("isMoved"), began = Date()
    if !isMoved { XCUIDevice.shared.orientation = way }
    if !way.isFlat { held = way }
    guard isInFront else { return [:] }
    var answer: [String: Any] = [:]
    if way == .portraitUpsideDown {
      // An iPhone without a Home button keeps its app as it was. The call above comes back once an app that turns has turned.
      if isMoved { _ = try wait(2) { stands == turned(way) ? true : nil } }
    } else if !way.isFlat {
      answer["isTurned"] = try wait(min(step.timeout, 5)) { () -> Bool? in
        let now = stands
        if now == turned(way) { return true }
        // The cover screen of an iPhone Duo that stands as a tent takes the other one of the two sideways ways (iOS 27.1 to 27.3).
        guard step.flag("isTent"), !isInside else { return nil }
        return way.isLandscape && [.left, .right].contains(now) && Date().timeIntervalSince(began) > 2 ? true : nil
      } != nil
    }
    try screenSettled()
    return answer
  }

  /// The way the app stands on the screen, by its window's corners: `screenPoint` does not turn with the app. A picture's orientation says
  /// the same, but for an app that stands on its head: XCTest calls its picture `up` (iOS 26.5 to 27.3).
  var stands: UIImage.Orientation {
    // In the background the Home Screen is in the app's place.
    let front = isInFront ? window : springboard
    func corner(_ place: Double) -> CGPoint { front.coordinate(withNormalizedOffset: CGVector(dx: place, dy: place)).screenPoint }
    let (first, last) = (corner(0), corner(1))
    return first.x < last.x ? (first.y < last.y ? .up : .right) : (first.y < last.y ? .left : .down)
  }

  /// The way an app stands that has turned with the device. The inner screen of an iPhone Duo is a quarter further: it is wider than high
  /// when the device is held upright.
  private func turned(_ way: UIDeviceOrientation) -> UIImage.Orientation {
    let isInside = isInside
    return switch way {
    case .landscapeLeft: isInside ? .up : .left
    case .landscapeRight: isInside ? .down : .right
    case .portraitUpsideDown: isInside ? .left : .down
    default: isInside ? .right : .up
    }
  }

  // MARK: Folded

  /// Gives the hinge the step's `angle`, and waits until the `screen` of the step is lit and stands still. It answers whether that came.
  /// With `isMoved` another program has moved the hinge, or nobody could.
  func fold(_ step: Step) throws -> [String: Any] {
    if !step.flag("isMoved"), let hinge, let wanted = step.number("angle") {
      hinge.setValue(wanted * .pi / 180, forKey: "angle")
      // It reads back after 0.3 to 0.4 s (iOS 27.3).
      let isThere = try wait(5) { () -> Bool? in abs((angle ?? -1) - wanted) < 1 ? true : nil }
      if isThere == nil { throw StepError("the hinge is at \(Int(angle ?? 0))° after 5 s, not at \(Int(wanted))°") }
    }
    guard let isInner = step.text("screen").map({ $0 == "inner" }) else {
      try screenSettled()
      return [:]
    }
    let end = Date(timeIntervalSinceNow: step.timeout)
    while try wait(end.timeIntervalSinceNow, { isInside == isInner ? true : nil }) != nil {
      try screenSettled()
      if isInside == isInner { return ["isLit": true] }
    }
    return ["isLit": false]
  }

  /// Whether the inner screen of an iPhone Duo is lit. It has 951 × 669 points, and no other iPhone's shorter side has more than 466.
  var isInside: Bool {
    guard UIDevice.current.userInterfaceIdiom == .phone else { return false }
    let size = isInFront ? window.frame.size : picture.size
    return min(size.width, size.height) > 600
  }

  /// The hinge's angle in degrees, or `nil` on a device without one and with an Xcode before 27.3.
  private var angle: Double? { (hinge?.value(forKey: "angle") as? Double).map { $0 * 180 / .pi } }

  /// `XCUIDevice.hinge` by its name, because the runner is also built with an Xcode that does not have it.
  private var hinge: NSObject? {
    let device = XCUIDevice.shared
    return device.responds(to: NSSelectorFromString("hinge")) ? device.value(forKey: "hinge") as? NSObject : nil
  }

  /// What the command does not see from the Mac: which screen of an iPhone Duo is lit, and the hinge's angle when XCTest can move it. It
  /// cannot with iOS 27.1 and 27.2, and notes a failure when the angle is read there.
  var position: [String: Any] {
    guard UIDevice.current.userInterfaceIdiom == .phone, XCUIScreen.screens.count > 1 else { return [:] }
    var all: [String: Any] = ["screen": isInside ? "inner" : "cover"]
    if let angle = quietly({ angle }) ?? nil { all["angle"] = angle }
    return all
  }
}
