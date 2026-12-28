// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only WITH GPL-3.0-linking-exception

import StoreKitTest
import XCTest

extension Runner {
  func perform(store step: Step) throws -> [String: Any] {
    let product = step.text("product") ?? "", isOn = step.text("to") != "off"
    switch step.verb {
    case "store.start":
      let session = try SKTestSession(contentsOf: URL(fileURLWithPath: step.text("config") ?? ""))
      session.resetToDefaultState()
      session.clearTransactions()
      session.disableDialogs = step.text("dialogs") != "on"
      if let country = step.text("storefront") { session.storefront = country }
      store = session

    // The sheets belong to the system, and their identifiers do not follow the language.
    case "store.cancel":
      if try !close(element(Place(["id": "dismiss", "in": "system"]), step.timeout), step.timeout) { throw StepError("the sheet is still open") }
    case "store.confirm":
      try element(Place(["id": "pay-now", "in": "system"]), step.timeout).tap()
      // "You're all set" is an alert with one button. Until it is closed the app does not get the purchase.
      let button = springboard.alerts.buttons.firstMatch
      if try wait(step.timeout, { button.exists ? true : nil }) == nil { throw StepError("no message after the purchase") }
      if try !close(button, step.timeout) { throw StepError("the message after the purchase is still open") }

    case "store.dialogs": try session().disableDialogs = !isOn
    case "store.askToBuy": try session().askToBuyEnabled = isOn
    case "store.renewEvery": try session().timeRate = try rate(step.number("seconds") ?? 0)
    case "store.buy":
      let store = try session()
      try run(step.timeout) { _ = try await store.buyProduct(identifier: product) }
    case "store.fail":
      let store = try session(), error = StoreKitError.networkError(URLError(.notConnectedToInternet)), isPurchase = step.text("what") == "purchase"
      try run(step.timeout) {
        if isPurchase {
          try await store.setSimulatedError(isOn ? .generic(error) : nil, forAPI: .purchase)
        } else {
          try await store.setSimulatedError(isOn ? .generic(error) : nil, forAPI: .loadProducts)
        }
      }

    case "store.refund":
      try session().refundTransaction(identifier: try transaction(of: product, step.timeout) { $0.state == .purchased && $0.cancelDate == nil })
    case "store.approve": try session().approveAskToBuyTransaction(identifier: try transaction(of: product, step.timeout) { $0.pendingAskToBuyConfirmation })
    case "store.decline": try session().declineAskToBuyTransaction(identifier: try transaction(of: product, step.timeout) { $0.pendingAskToBuyConfirmation })
    case "store.stopRenewal": try session().disableAutoRenewForTransaction(identifier: try transaction(of: product, step.timeout) { $0.autoRenewingEnabled })
    case "store.expire":
      try session().expireSubscription(productIdentifier: product)
      // StoreKit answers an app from a copy of its purchases, also after a new launch. The copy is renewed when it is 15 s old, and
      // this end, unlike one that comes by its date, does not renew it (iOS 27.2).
      try rest(15.5)

    case "store.transactions":
      return ["transactions": try session().allTransactions().map { transaction -> [String: Any] in
        var row: [String: Any] = [
          "product": transaction.productIdentifier, "isPurchased": transaction.state == .purchased, "isRefunded": transaction.cancelDate != nil,
          "isPending": transaction.pendingAskToBuyConfirmation, "renews": transaction.autoRenewingEnabled,
          "purchased": transaction.purchaseDate.timeIntervalSince1970,
        ]
        if let end = transaction.expirationDate { row["expires"] = end.timeIntervalSince1970 }
        return row
      }]
    default: throw StepError("the runner does not know \(step.verb)")
    }
    return [:]
  }

  private func session() throws -> SKTestSession {
    guard let store else { throw StepError("the test has no store session") }
    return store
  }

  /// The newest purchase of the product that the step is about. It can take a moment after the touch that made it.
  private func transaction(of product: String, _ timeout: Double, where fits: (SKTestTransaction) -> Bool) throws -> UInt {
    let store = try session()
    let found = try wait(timeout) { store.allTransactions().filter { $0.productIdentifier == product && fits($0) }.map(\.identifier).max() }
    guard let found else { throw StepError("the store has no such purchase of \(product) after \(timeout.plain) s") }
    return found
  }

  private func rate(_ seconds: Double) throws -> SKTestSession.TimeRate {
    switch seconds {
    case 2: .oneRenewalEveryTwoSeconds
    case 10: .oneRenewalEveryTenSeconds
    case 30: .oneRenewalEveryThirtySeconds
    case 60: .oneRenewalEveryMinute
    case 300: .oneRenewalEveryFiveMinutes
    case 900: .oneRenewalEveryFifteenMinutes
    default: throw StepError("no rate of \(seconds.plain) s")
    }
  }

  private func run(_ timeout: Double, _ work: @escaping () async throws -> Void) throws {
    let done = expectation(description: "the store")
    var failure: Error?
    Task {
      do { try await work() } catch { failure = error }
      done.fulfill()
    }
    wait(for: [done], timeout: timeout)
    if let failure { throw failure }
  }
}
