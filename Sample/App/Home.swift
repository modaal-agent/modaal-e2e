// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: MIT

import AVFAudio
import SwiftUI

struct Home: View {
  let name: String
  let openGame: () -> Void
  @EnvironmentObject private var premium: Premium
  @Environment(\.colorScheme) private var scheme
  @Environment(\.scenePhase) private var phase
  @State private var isLarge = false
  @State private var isPaywallOpen = false
  @State private var link = "none"
  @State private var timesInBackground = 0
  @State private var isWide = false
  @State private var held = UIDeviceOrientation.unknown

  var body: some View {
    List {
      Text("Hello, \(name)").accessibilityIdentifier("home.greeting")
      Button("Play", action: play).accessibilityIdentifier("home.play")
      Fact("Access", premium.access.rawValue, id: "home.access")
      Text(isLarge ? "Large" : "Small").onTapGesture(count: 2) { isLarge.toggle() }.accessibilityIdentifier("home.size")
      Section("The app's surroundings") {
        Fact("Appearance", scheme == .dark ? "dark" : "light", id: "home.appearance")
        Fact("Held", held.name, id: "home.held")
        Fact("Window", isWide ? "wide" : "high", id: "home.window")
        Fact("Language", Locale.preferredLanguages.first ?? "", id: "home.language")
        Fact("Region", Locale.current.region?.identifier ?? "", id: "home.region")
        Fact("Microphone", microphone, id: "home.microphone")
        Fact("Link", link, id: "home.link")
        Fact("Times in the background", "\(timesInBackground)", id: "home.background")
      }
      Section("A long list") {
        ForEach(1..<60) { Text("Row \($0)").accessibilityIdentifier("home.row.\($0)") }
      }
    }
    .background {
      // The whole window, whose size the keyboard and the list do not change.
      Color.clear.ignoresSafeArea().onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { isWide = $0 }
    }
    .onAppear {
      UIDevice.current.beginGeneratingDeviceOrientationNotifications()
      held = UIDevice.current.orientation
    }
    .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in held = UIDevice.current.orientation }
    .onOpenURL { link = $0.absoluteString }
    .onChange(of: phase) { _, now in if now == .background { timesInBackground += 1 } }
    .sheet(isPresented: $isPaywallOpen) { Paywall(isOpen: $isPaywallOpen) }
  }

  private func play() {
    // `-Fault crash` and `-Fault hang` show what a run says about an app that ends or stops answering.
    switch UserDefaults.standard.string(forKey: "Fault") {
    case "crash": fatalError("the fault that the test asked for")
    case "hang": Thread.sleep(forTimeInterval: 600)
    default: break
    }
    if premium.access == .none { isPaywallOpen = true } else { openGame() }
  }

  private var microphone: String {
    switch AVAudioApplication.shared.recordPermission {
    case .granted: "granted"
    case .denied: "denied"
    default: "not asked"
    }
  }
}

extension UIDeviceOrientation {
  /// As the tests call it.
  fileprivate var name: String {
    switch self {
    case .portrait: "portrait"
    case .portraitUpsideDown: "portraitUpsideDown"
    case .landscapeLeft: "landscapeLeft"
    case .landscapeRight: "landscapeRight"
    case .faceUp: "faceUp"
    case .faceDown: "faceDown"
    default: "unknown"
    }
  }
}
