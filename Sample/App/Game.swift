// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: MIT

import SpriteKit
import SwiftUI

/// The game that a purchase opens, made with SpriteKit: a ball that goes to the other side when it is touched, and a square that
/// gives it another color. The square has no element, so a test touches it at its place.
struct Game: View {
  @State private var board: Board = {
    let board = Board()
    board.scaleMode = .resizeFill
    return board
  }()

  var body: some View { SpriteView(scene: board).ignoresSafeArea() }
}

/// SpriteKit lists a node for VoiceOver, and so for a test, once the node says that it is an element. `SKNode` has no identifier: a
/// class gets one by adopting `UIAccessibilityIdentification`.
final class Ball: SKShapeNode, UIAccessibilityIdentification {
  var accessibilityIdentifier: String? = "game.ball"
  var isRed = true { didSet { show() } }
  var isLeft = true { didSet { show() } }

  func show() {
    fillColor = isRed ? .systemRed : .systemBlue
    (isAccessibilityElement, accessibilityLabel) = (true, "Ball")
    accessibilityValue = "\(isRed ? "red" : "blue"), on the \(isLeft ? "left" : "right")"
  }
}

final class Board: SKScene {
  private let ball = Ball(circleOfRadius: 40)
  private let square = SKShapeNode(rectOf: CGSize(width: 80, height: 80))

  override func didMove(to view: SKView) {
    backgroundColor = .systemBackground
    guard ball.parent == nil else { return }
    ball.show()
    square.fillColor = .systemOrange
    square.run(.repeatForever(.rotate(byAngle: .pi, duration: 4)))
    addChild(ball)
    addChild(square)
  }

  override func didChangeSize(_ oldSize: CGSize) {
    ball.position = CGPoint(x: across, y: size.height * 0.5)
    square.position = CGPoint(x: size.width * 0.5, y: size.height * 0.2)
  }

  private var across: CGFloat { size.width * (ball.isLeft ? 0.25 : 0.75) }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    guard let place = touches.first?.location(in: self) else { return }
    if ball.contains(place) {
      ball.isLeft.toggle()
      ball.run(.moveTo(x: across, duration: 0.5))
    } else if square.contains(place) {
      ball.isRed.toggle()
    }
  }
}
