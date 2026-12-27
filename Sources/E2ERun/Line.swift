// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

import E2EFormat
import Foundation

/// The command's end of the line to the runner: JSON lines on 127.0.0.1, at a port the system chooses. docs/line.md describes them.
final class Line {
  let port: UInt16
  /// The runner says it first. Another program on this Mac that finds the port does not know it.
  let token = UUID().uuidString
  private let listener: Int32
  private var connection: Int32 = -1
  private var buffer = Data()

  init() throws {
    listener = socket(AF_INET, SOCK_STREAM, 0)
    var address = sockaddr_in()
    address.sin_family = sa_family_t(AF_INET)
    address.sin_addr.s_addr = inet_addr("127.0.0.1")
    var size = socklen_t(MemoryLayout<sockaddr_in>.size)
    let (listener, length) = (listener, size)
    let isOpen = withUnsafeMutablePointer(to: &address) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(listener, $0, length) == 0 && listen(listener, 4) == 0 && getsockname(listener, $0, &size) == 0 }
    }
    guard isOpen else { throw Refusal("no port on 127.0.0.1: \(String(cString: strerror(errno)))") }
    port = UInt16(bigEndian: address.sin_port)
  }

  deinit { [listener, connection].forEach { close($0) } }

  /// Waits for the runner. `check` is called 10 times a second and ends the waiting when it throws.
  func accept(check: () throws -> Void) throws -> JSON {
    while true {
      while !isReady(listener) { try check() }
      let candidate = Darwin.accept(listener, nil, nil)
      guard candidate >= 0 else { continue }
      var on: Int32 = 1
      setsockopt(candidate, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
      (connection, buffer) = (candidate, Data())
      if let hello = try receive(check: check), hello["token"]?.string == token { return hello }
      close(candidate)
      connection = -1
    }
  }

  func send(_ message: JSON) {
    let line = Array("\(message.text())\n".utf8)
    var sent = 0
    while sent < line.count {
      let count = line[sent...].withUnsafeBytes { Darwin.send(connection, $0.baseAddress, $0.count, 0) }
      if count <= 0 { return }  // The next `receive` finds the runner gone.
      sent += count
    }
  }

  /// The next line, or `nil` when the runner has gone.
  func receive(check: () throws -> Void) throws -> JSON? {
    while true {
      if let end = buffer.firstIndex(of: 10) {
        let line = Data(buffer[..<end])
        buffer = Data(buffer[(end + 1)...])
        return (try? JSON(line)) ?? .null
      }
      while !isReady(connection) { try check() }
      var bytes = [UInt8](repeating: 0, count: 65536)
      let count = recv(connection, &bytes, bytes.count, 0)
      if count <= 0 { return nil }
      buffer.append(contentsOf: bytes[..<count])
    }
  }

  private func isReady(_ socket: Int32) -> Bool {
    var waiting = pollfd(fd: socket, events: Int16(POLLIN), revents: 0)
    return poll(&waiting, 1, 100) > 0
  }
}
