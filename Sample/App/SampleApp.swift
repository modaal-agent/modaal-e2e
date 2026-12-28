// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: MIT

import SwiftUI

/// The app that the sample's tests run on: a name to sign in with, a list, and a game that a purchase opens. Every element a test
/// names has an accessibility identifier. Nothing else in the app is made for the tests, but the launch argument `-Fault`.
@main struct SampleApp: App {
  @StateObject private var premium = Premium()
  @Environment(\.scenePhase) private var phase

  var body: some Scene {
    WindowGroup { SignIn().environmentObject(premium) }
      .onChange(of: phase) { _, now in if now == .active { Task { await premium.refresh() } } }
  }
}

struct SignIn: View {
  enum Screen { case home, game }

  @State private var name = ""
  /// The screens over this one. With `navigationDestination(isPresented:)` here and in `Home`, SwiftUI set `Home` again without an end
  /// when it first came, on a simulator that had just started (iOS 27.2).
  @State private var screens: [Screen] = []

  var body: some View {
    NavigationStack(path: $screens) {
      Form {
        TextField("Name", text: $name).accessibilityIdentifier("signin.name")
        Button("Continue") {
          print("signed in as \(name)")
          screens = [.home]
        }
        .disabled(name.isEmpty).accessibilityIdentifier("signin.continue")
        Fact("Starts", Starts.count, id: "signin.starts")
      }
      .navigationTitle("Welcome")
      .navigationDestination(for: Screen.self) { screen in
        switch screen {
        case .home: Home(name: name) { screens.append(.game) }
        case .game: Game()
        }
      }
    }
  }
}

/// How often the app has started since it was installed, counted in its settings, in a file and in the keychain: "2, 2 and 2".
enum Starts {
  static let count: String = {
    let settings = UserDefaults.standard.integer(forKey: "starts") + 1
    UserDefaults.standard.set(settings, forKey: "starts")
    let file = URL.documentsDirectory.appending(path: "starts.txt")
    let text = ((try? String(contentsOf: file, encoding: .utf8)) ?? "") + "x"
    try? text.write(to: file, atomically: true, encoding: .utf8)
    return "\(settings), \(text.count) and \(inKeychain())"
  }()

  /// iOS keeps what an app has in the keychain when the app is removed.
  private static func inKeychain() -> Int {
    let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "sample", kSecAttrAccount: "starts"]
    var found: CFTypeRef?
    SecItemCopyMatching(item.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found)
    let count = (found as? Data).map(\.count) ?? 0
    SecItemDelete(item as CFDictionary)
    let status = SecItemAdd(item.merging([kSecValueData: Data(count: count + 1)]) { $1 } as CFDictionary, nil)
    return status == errSecSuccess ? count + 1 : Int(status)
  }
}

/// A row with a name and a value, which is one element.
struct Fact: View {
  let name, value, id: String

  init(_ name: String, _ value: String, id: String) { (self.name, self.value, self.id) = (name, value, id) }

  var body: some View {
    LabeledContent(name, value: value)
      .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue(value).accessibilityIdentifier(id)
  }
}
