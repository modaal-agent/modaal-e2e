// swift-tools-version: 6.0
// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import PackageDescription

let package = Package(
  name: "modaal-e2e",
  platforms: [.macOS(.v14)],
  products: [.executable(name: "e2e", targets: ["e2e"])],
  targets: [
    // The test files: the table of verbs, reading, checking, and the schema and the reference made from the table.
    .target(name: "E2EFormat"),
    // A run: the simulator, the runner's build, the line to it, the results. The runner's project is part of the program,
    // because each Mac builds it with its own Xcode.
    .target(
      name: "E2ERun", dependencies: ["E2EFormat"],
      resources: [
        .embedInCode("Runner/Runner.xcodeproj/project.pbxproj"),
        .embedInCode("Runner/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme"),
        .embedInCode("Runner/Sources/Elements.swift"),
        .embedInCode("Runner/Sources/Expect.swift"),
        .embedInCode("Runner/Sources/Line.swift"),
        .embedInCode("Runner/Sources/Position.swift"),
        .embedInCode("Runner/Sources/Runner.swift"),
        .embedInCode("Runner/Sources/Stillness.swift"),
        .embedInCode("Runner/Sources/Store.swift"),
        .embedInCode("Runner/Sources/Touches.swift"),
        .embedInCode("Runner/Sources/VoiceOver.swift"),
      ]),
    .executableTarget(name: "e2e", dependencies: ["E2EFormat", "E2ERun"]),
    .testTarget(name: "E2ETests", dependencies: ["E2EFormat", "E2ERun", "e2e"], exclude: ["Golden", "Stubs"]),
  ])
