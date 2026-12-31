// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only WITH GPL-3.0-linking-exception

import Foundation

/// JSON lines to and from the command on the Mac. A simulator's processes share the Mac's network, so its 127.0.0.1 is theirs.
final class Line {
  private let socket: Int32
  private var buffer = Data()

  init(port: UInt16) throws {
    socket = Darwin.socket(AF_INET, SOCK_STREAM, 0)
    var on: Int32 = 1
    setsockopt(socket, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    var address = sockaddr_in()
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = port.bigEndian
    address.sin_addr.s_addr = inet_addr("127.0.0.1")
    let status = withUnsafePointer(to: &address) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(socket, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
    }
    if status != 0 { throw StepError("no command on port \(port): \(String(cString: strerror(errno)))") }
  }

  /// The next line, or `nil` once the command has gone. The run loop goes on meanwhile: when another program turns the device while the
  /// runner's own screen is in front, the system waits until that screen has answered, and opens no app before (iOS 27.2).
  func read() -> [String: Any]? {
    while true {
      if let end = buffer.firstIndex(of: 10) {
        let line = Data(buffer[..<end])
        buffer = Data(buffer[(end + 1)...])
        return (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
      }
      while !isAsked(within: 10) { autoreleasepool { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.001)) } }
      var chunk = [UInt8](repeating: 0, count: 65536)
      let count = recv(socket, &chunk, chunk.count, 0)
      if count <= 0 { return nil }
      buffer.append(contentsOf: chunk[..<count])
    }
  }

  /// Whether the command has sent the next line, or has gone, now or `within` some milliseconds.
  func isAsked(within milliseconds: Int32 = 0) -> Bool {
    var poll = pollfd(fd: socket, events: Int16(POLLIN), revents: 0)
    return !buffer.isEmpty || Darwin.poll(&poll, 1, milliseconds) > 0
  }

  func write(_ object: [String: Any]) {
    guard var data = try? JSONSerialization.data(withJSONObject: object) else { return }
    data.append(10)
    data.withUnsafeBytes { bytes in
      var sent = 0
      while sent < bytes.count {
        let count = send(socket, bytes.baseAddress! + sent, bytes.count - sent, 0)
        if count <= 0 { return }
        sent += count
      }
    }
  }
}
