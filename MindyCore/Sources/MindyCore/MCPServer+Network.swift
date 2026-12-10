import Foundation
import Network

extension MCPServer {
    /// Opens the server on a free port of 127.0.0.1, so that only this Mac reaches it,
    /// and returns the port.
    public func start() async throws -> UInt16 {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated {
                guard let self else {
                    connection.cancel()
                    return
                }
                MCPConnection(connection: connection, server: self).start()
            }
        }
        self.listener = listener
        return try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    listener.stateUpdateHandler = nil
                    continuation.resume(returning: listener.port!.rawValue)
                case .failed(let error):
                    listener.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                default:
                    break
                }
            }
            listener.start(queue: .main)
        }
    }

    public func stop() {
        listener?.cancel()
        listener = nil
    }
}

/// One TCP connection. Its requests are answered one at a time, in order, as HTTP/1.1
/// asks.
@MainActor
private final class MCPConnection {
    private let connection: NWConnection
    private weak var server: MCPServer?
    private var reader = HTTPRequestReader()
    private var answering = false
    private var closed = false

    init(connection: NWConnection, server: MCPServer) {
        self.connection = connection
        self.server = server
    }

    func start() {
        connection.start(queue: .main)
        receive()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { [self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                if let data {
                    reader.append(data)
                    process()
                }
                if isComplete || error != nil {
                    closed = true
                    if !answering {
                        connection.cancel()
                    }
                } else if !closed {
                    receive()
                }
            }
        }
    }

    private func process() {
        while !answering, !closed {
            switch reader.next() {
            case .needMore:
                return
            case .malformed:
                close(with: HTTPResponse(status: 400))
            case .head(let request):
                guard let server else {
                    connection.cancel()
                    closed = true
                    return
                }
                if let refusal = server.refusal(of: request) {
                    close(with: refusal)
                }
            case .request(let request):
                guard let server else {
                    connection.cancel()
                    closed = true
                    return
                }
                answering = true
                Task {
                    let response = await server.respond(to: request)
                    connection.send(content: response.serialized(closing: false), completion: .contentProcessed { _ in })
                    answering = false
                    if closed {
                        connection.cancel()
                    } else {
                        process()
                    }
                }
            }
        }
    }

    private func close(with response: HTTPResponse) {
        closed = true
        connection.send(content: response.serialized(closing: true), completion: .contentProcessed { [connection] _ in
            connection.cancel()
        })
    }
}
