// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only WITH GPL-3.0-linking-exception

import XCTest

// VoiceOver's interface for UI tests came with Xcode 27 and works on iOS 27 and later.
#if compiler(>=6.4)
extension Runner {
  var isVoiceOverOn: Bool {
    if #available(iOS 27.0, *) { XCUIDevice.shared.voiceOverService.isEnabled } else { false }
  }

  func turnVoiceOverOff() {
    if #available(iOS 27.0, *), isVoiceOverOn { try? XCUIDevice.shared.voiceOverService.disable() }
  }

  func perform(voiceOver step: Step) throws -> [String: Any] {
    guard #available(iOS 27.0, *) else { throw StepError("VoiceOver needs a simulator with iOS 27 or later") }
    let service = XCUIDevice.shared.voiceOverService
    switch step.verb {
    case "voiceOver.on": try turnOn(service, step.timeout)
    case "voiceOver.off": try again(step.timeout) { try service.disable() }
    case "voiceOver.expect":
      var said = ""
      let isSaid = try wait(step.timeout, every: 0.1) { () -> Bool? in
        said = (try? service.currentSpeech().utterance) ?? said
        if let words = step.text("says") { return said == words || isAfterAppName(words, said) ? true : nil }
        return said.range(of: step.text("matches") ?? "", options: .regularExpression) == nil ? nil : true
      }
      if isSaid == nil { throw StepError("VoiceOver last said “\(said)”") }
    default: return ["reads": try read(service, step.timeout)]
    }
    return [:]
  }

  /// Turns VoiceOver on, and waits until it says something. On a new simulator and on a busy Mac that is up to a minute after `enable()` came
  /// back, and until then the app gets each touch as if VoiceOver were off (iOS 27.0 to 27.3).
  @available(iOS 27.0, *)
  private func turnOn(_ service: XCUIVoiceOverService, _ timeout: Double) throws {
    try again(timeout) { try service.enable() }
    _ = try wait(timeout, every: 0.1) { (try? service.currentSpeech().utterance)?.isEmpty == false ? true : nil }
  }

  /// It takes 7 s.
  func restartVoiceOver() throws {
    guard #available(iOS 27.0, *) else { return }
    let service = XCUIDevice.shared.voiceOverService
    try again(30) { try service.disable() }
    try turnOn(service, 30)
  }

  /// VoiceOver names the app when it comes into it, at times in one utterance with the element it goes to.
  private func isAfterAppName(_ words: String, _ said: String) -> Bool {
    said.hasSuffix(" \(words)") && isInFront && said == "\(app.label) \(words)"
  }

  /// What VoiceOver says from the app's first element on the screen to its last.
  @available(iOS 27.0, *)
  private func read(_ service: XCUIVoiceOverService, _ timeout: Double) throws -> [String] {
    let wasOn = service.isEnabled
    if !wasOn { try turnOn(service, timeout) }
    defer { if !wasOn { try? service.disable() } }
    // On an iPad VoiceOver starts on the controls of the app's window, and a swipe does not lead away from there; a touch brings it
    // into the app.
    if controls.exists { touchElement() }
    // The first words after it came on can be the screen's orientation. On a Mac with much to do it said nothing for the first minute.
    _ = try wait(30) { try? service.moveForward() }
    let back = try walk(service.moveBackward, back: service.moveForward)
    /// One step away and back, and the first element says its own words. On a busy Mac they can come too late.
    func first() -> String? {
      _ = try? service.moveForward()
      return try? service.moveBackward().utterance
    }
    let words = first() ?? back.last ?? first() ?? first() ?? ""
    return withoutWindow([words] + (try walk(service.moveForward, back: service.moveBackward)))
  }

  /// While VoiceOver is on, a touch only moves it to the element.
  private func touchElement() {
    let window = window.frame
    func first(_ part: XCUIElementSnapshot) -> CGPoint? {
      if part.children.isEmpty, !part.label.isEmpty, window.contains(part.frame.middle) { return part.frame.middle }
      return part.children.lazy.compactMap(first).first
    }
    guard let place = look(at: app).flatMap(first) else { return }
    app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: place.x - app.frame.minX, dy: place.y - app.frame.minY)).tap()
  }

  /// Without the elements of the window on an iPad: its controls and the handle that moves it, before the app's, and the one for its
  /// size after them. SpringBoard lists the first and the last with their names; the one between names the app. The last one can be
  /// there alone.
  private func withoutWindow(_ all: [String]) -> [String] {
    var all = all[...]
    if controls.exists, all.first?.hasPrefix(controls.label) == true {
      all = all.dropFirst()
      if all.first?.contains(app.label) == true { all = all.dropFirst() }
    }
    let handle = springboard.descendants(matching: .any).with(id: "resize-grabber")
    if handle.exists, all.last?.hasPrefix(handle.label) == true { all = all.dropLast() }
    return Array(all)
  }

  /// What VoiceOver says from one element to the next, up to the end in that direction. Nothing names the end. There VoiceOver says
  /// nothing, or the same words again, after 2.3 s or at once, or the last words once more and then goes on with the first elements.
  @available(iOS 27.0, *)
  private func walk(_ on: () throws -> XCUIVoiceOverService.Output, back: () throws -> XCUIVoiceOverService.Output) throws -> [String] {
    func go(_ step: () throws -> XCUIVoiceOverService.Output, _ times: Int) -> String? {
      (0..<times).map { _ in try? step().utterance }.last ?? nil
    }
    var all: [String] = []
    while all.count < 100 {
      try rest(0)
      let began = Date()
      guard var said = try? on().utterance else { break }
      if said == all.last {
        if Date().timeIntervalSince(began) > 1.5 { break }
        // Another element with the same words, one whose own words came late, or no move at all: as many steps back tell.
        let same = all.reversed().prefix { $0 == said }.count, before = go(back, same), again = go(on, same)
        if before != said { break }
        said = again ?? said
      }
      all.append(said)
      // Round: the last element once more, then the second to the fourth.
      if all.count > 7, all.suffix(3) == all[1...3] { return all.dropLast(4) }
    }
    return all
  }
}
#else
extension Runner {
  var isVoiceOverOn: Bool { false }
  func turnVoiceOverOff() {}
  func restartVoiceOver() throws {}
  func perform(voiceOver step: Step) throws -> [String: Any] { throw StepError("VoiceOver needs Xcode 27 or later") }
}
#endif
