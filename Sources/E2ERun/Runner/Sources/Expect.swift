// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only WITH GPL-3.0-linking-exception

import XCTest

extension Runner {
  func expect(_ step: Step) throws {
    let timeout = step.timeout
    if let bundle = step.text("front") {
      let other = XCUIApplication(bundleIdentifier: bundle)
      if try wait(timeout, { other.state == .runningForeground ? true : nil }) == nil { throw StepError("not in front after \(timeout.plain) s") }
      return
    }
    guard let place = step.place("on") else { return }
    let element = find(place), isGone = step.flag("gone"), stays = step.number("stays") ?? 0
    var isThere = false, wrong: String?
    func isMet() -> Bool {
      guard place.app != nil || isInFront else {
        wrong = Runner.isAway
        return false
      }
      let seen = look(at: element)
      (isThere, wrong) = (seen != nil, isGone ? nil : seen.flatMap { difference($0, step) })
      return isThere != isGone && wrong == nil
    }
    if try wait(timeout, { isMet() ? true : nil }) == nil { throw StepError(wrong ?? "\(isThere ? "still" : "not") there after \(timeout.plain) s") }
    let since = Date()
    while Date().timeIntervalSince(since) < stays {
      try rest(0.05)
      if isMet() { continue }
      let held = String(format: "%.1f", Date().timeIntervalSince(since))
      throw StepError("stayed so for \(held) s, then \(wrong ?? (isThere ? "was there" : "was gone"))")
    }
  }

  /// What the element shows in place of what the step gives. It shows its value, or its label when it has none.
  private func difference(_ element: XCUIElementSnapshot, _ step: Step) -> String? {
    let value = element.value as? String ?? "", label = element.label, shown = value.isEmpty ? label : value
    if let wanted = step.text("text"), shown != wanted { return "shows “\(shown)”, not “\(wanted)”" }
    if let wanted = step.text("label"), label != wanted { return "is called “\(label)”, not “\(wanted)”" }
    if let wanted = step.text("value"), value != wanted { return "has the value “\(value)”, not “\(wanted)”" }
    if let form = step.text("matches"), shown.range(of: form, options: .regularExpression) == nil { return "shows “\(shown)”, without “\(form)”" }
    return nil
  }
}
