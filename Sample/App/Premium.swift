// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: MIT

import StoreKit
import SwiftUI

@MainActor final class Premium: ObservableObject {
  enum Access: String { case none, subscribed, lifetime }

  static let monthly = "dev.modaal.e2e.sample.monthly"
  static let lifetime = "dev.modaal.e2e.sample.lifetime"

  @Published private(set) var access = Access.none
  @Published private(set) var products: [Product] = []
  @Published private(set) var isWaiting = false
  @Published private(set) var problem: String?
  private var updates: Task<Void, Never>?

  init() {
    updates = Task { [weak self] in
      for await update in Transaction.updates {
        if case .verified(let transaction) = update { await transaction.finish() }
        self?.isWaiting = false
        await self?.refresh()
      }
    }
    Task { await load() }
  }

  func load() async {
    problem = nil
    do {
      products = try await Product.products(for: [Self.monthly, Self.lifetime]).sorted { $0.price < $1.price }
    } catch {
      problem = "The App Store does not answer."
    }
    await refresh()
  }

  func refresh() async {
    var found = Access.none
    for await entitlement in Transaction.currentEntitlements {
      guard case .verified(let transaction) = entitlement else { continue }
      found = transaction.productID == Self.lifetime ? .lifetime : found == .lifetime ? .lifetime : .subscribed
    }
    access = found
  }

  func buy(_ product: Product) async {
    print("buying \(product.id)")
    problem = nil
    do {
      switch try await product.purchase() {
      case .success(.verified(let transaction)):
        await transaction.finish()
        await refresh()
      case .pending: isWaiting = true
      default: break
      }
    } catch {
      problem = "The purchase did not go through."
    }
  }
}

struct Paywall: View {
  @Binding var isOpen: Bool
  @EnvironmentObject private var premium: Premium

  var body: some View {
    VStack(spacing: 20) {
      Text("Premium").font(.largeTitle).accessibilityAddTraits(.isHeader).accessibilityIdentifier("paywall.title")
      ForEach(premium.products) { product in
        Button("\(product.displayName), \(product.displayPrice)") { Task { await premium.buy(product) } }
          .accessibilityIdentifier("paywall.\(product.id == Premium.lifetime ? "lifetime" : "monthly")")
      }
      if premium.isWaiting { Text("Waiting for a parent").accessibilityIdentifier("paywall.waiting") }
      if let problem = premium.problem { Text(problem).accessibilityIdentifier("paywall.problem") }
      Button("Not now") { isOpen = false }.accessibilityIdentifier("paywall.close")
    }
    .task { if premium.products.isEmpty { await premium.load() } }
    .onChange(of: premium.access) { _, now in if now != .none { isOpen = false } }
  }
}
