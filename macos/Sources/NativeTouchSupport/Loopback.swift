import Foundation
import Network
import os
import RemoteDesktopCore

/// The only place this program can connect to: Screen Sharing on this very Mac.
struct Loopback: TransportProvider {
    let peer = Endpoint(host: "127.0.0.1", port: 5900)
    let isTunnelled = false
    let supportsDatagrams = false
    func openStream(port: UInt16) async throws -> any ByteStream {
        guard port == 5900 else { throw TransportError.closed }
        return try await LoopbackStream.open()
    }
    func openDatagramChannel(_ options: DatagramOptions) async throws -> any DatagramChannel {
        throw TransportError.unsupported(detail: "TCP only")
    }
}

final class LoopbackStream: ByteStream, @unchecked Sendable {
    private let connection: NWConnection
    private init(_ c: NWConnection) { connection = c }

    static func open() async throws -> LoopbackStream {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.connectionTimeout = 5
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.requiredInterfaceType = .loopback
        parameters.preferNoProxies = true
        let c = NWConnection(host: .ipv4(.loopback), port: 5900, using: parameters)
        let queue = DispatchQueue(label: "loopback")
        try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, any Error>) in
            let waiting = OSAllocatedUnfairLock(initialState: Optional(k))
            @Sendable func finish(_ error: TransportError?) {
                let continuation = waiting.withLock { value in
                    defer { value = nil }
                    return value
                }
                guard let continuation else { return }
                if let error {
                    c.cancel()
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
            c.stateUpdateHandler = { state in
                switch state {
                case .ready: finish(nil)
                case .waiting(let e), .failed(let e): finish(.unreachable(detail: "\(e)"))
                case .cancelled: finish(.closed)
                default: break
                }
            }
            c.start(queue: queue)
        }
        return LoopbackStream(c)
    }

    func read(upTo maxLength: Int) async throws -> Data? {
        try await withCheckedThrowingContinuation { k in
            connection.receive(minimumIncompleteLength: 1, maximumLength: max(1, maxLength)) { data, _, done, error in
                if let data, !data.isEmpty { k.resume(returning: data) }
                else if let error { k.resume(throwing: TransportError.other(detail: "\(error)")) }
                else { k.resume(returning: done ? nil : Data()) }
            }
        }
    }
    func write(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, any Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error { k.resume(throwing: TransportError.other(detail: "\(error)")) } else { k.resume() }
            })
        }
    }
    func close() async { connection.cancel() }
}
