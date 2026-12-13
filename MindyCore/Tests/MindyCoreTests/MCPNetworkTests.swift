import Darwin
import Foundation
import Testing
@testable import MindyCore

/// A plain socket, so a test decides how the bytes of a request arrive.
final class SocketClient: @unchecked Sendable {
    struct Response {
        let status: Int
        let headers: [String: String]
        let body: Data
    }

    private let socket: Int32
    private var buffer = Data()

    init(port: UInt16, address: String = "127.0.0.1") throws {
        socket = Darwin.socket(address.contains(":") ? AF_INET6 : AF_INET, SOCK_STREAM, 0)
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(socket, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(socket, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        // A precaution, not seen to happen: writing to a connection the server has closed
        // would end the whole test run with SIGPIPE; with this the write fails instead.
        var noSignal: Int32 = 1
        setsockopt(socket, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size))
        // A VPN's address can swallow the connection attempt. A connection on this Mac
        // takes far less than the limit.
        let flags = fcntl(socket, F_GETFL)
        _ = fcntl(socket, F_SETFL, flags | O_NONBLOCK)
        var failure: Int32 = withSocketAddress(address, port: port) { connect(socket, $0, $1) } == 0 ? 0 : errno
        if failure == EINPROGRESS {
            var pending = pollfd(fd: socket, events: Int16(POLLOUT), revents: 0)
            if poll(&pending, 1, 300) == 1 {
                var length = socklen_t(MemoryLayout<Int32>.size)
                getsockopt(socket, SOL_SOCKET, SO_ERROR, &failure, &length)
            } else {
                failure = ETIMEDOUT
            }
        }
        _ = fcntl(socket, F_SETFL, flags)
        guard failure == 0 else {
            close(socket)
            throw POSIXError(POSIXErrorCode(rawValue: failure) ?? .ECONNREFUSED)
        }
    }

    deinit {
        close(socket)
    }

    func send(_ data: Data) {
        data.withUnsafeBytes { bytes in
            var sent = 0
            while sent < bytes.count {
                let count = Darwin.send(socket, bytes.baseAddress! + sent, bytes.count - sent, 0)
                guard count > 0 else { return }
                sent += count
            }
        }
    }

    /// Reads one response, taking exactly as many body bytes as Content-Length says.
    func response() throws -> Response {
        while buffer.firstRange(of: Data("\r\n\r\n".utf8)) == nil {
            try fill()
        }
        let end = buffer.firstRange(of: Data("\r\n\r\n".utf8))!
        let head = String(decoding: buffer[..<end.lowerBound], as: UTF8.self)
        buffer = Data(buffer[end.upperBound...])
        var lines = head.components(separatedBy: "\r\n")
        let status = Int(lines.removeFirst().split(separator: " ")[1])!
        var headers: [String: String] = [:]
        for line in lines {
            let colon = line.firstIndex(of: ":")!
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "0")!
        while buffer.count < length {
            try fill()
        }
        let body = Data(buffer.prefix(length))
        buffer = Data(buffer.dropFirst(length))
        return Response(status: status, headers: headers, body: body)
    }

    /// True when the server closed the connection.
    func isClosed() -> Bool {
        var byte: UInt8 = 0
        return recv(socket, &byte, 1, 0) == 0
    }

    private func fill() throws {
        var chunk = [UInt8](repeating: 0, count: 1 << 16)
        let count = recv(socket, &chunk, chunk.count, 0)
        guard count > 0 else { throw POSIXError(.ECONNRESET) }
        buffer.append(contentsOf: chunk[..<count])
    }
}

/// A request as it goes on the wire. Header names keep their case and order, as Claude
/// Code writes them.
struct WireRequest: Sendable {
    var method: String
    var path: String
    var headers: [(name: String, value: String)]
    var body: Data

    init(method: String, path: String, headers: [(name: String, value: String)], body: Data) {
        self.method = method
        self.path = path
        self.headers = headers
        self.body = body
    }

    /// Names written as "Mcp-Protocol-Version", not as `HTTPRequest` keeps them.
    init(_ request: HTTPRequest) {
        let names = request.headers.keys.sorted()
        self.init(
            method: request.method, path: request.path,
            headers: names.map { name in
                (name.split(separator: "-").map(\.capitalized).joined(separator: "-"), request.headers[name]!)
            },
            body: request.body)
    }

    subscript(name: String) -> String? {
        get { headers.first { $0.name.lowercased() == name.lowercased() }?.value }
        set {
            if let index = headers.firstIndex(where: { $0.name.lowercased() == name.lowercased() }) {
                if let newValue {
                    headers[index].value = newValue
                } else {
                    headers.remove(at: index)
                }
            } else if let newValue {
                headers.append((name, newValue))
            }
        }
    }

    var data: Data {
        var head = "\(method) \(path) HTTP/1.1\r\n"
        for (name, value) in headers where name.lowercased() != "content-length" {
            head += "\(name): \(value)\r\n"
        }
        head += "Content-Length: \(body.count)\r\n\r\n"
        return Data(head.utf8) + body
    }
}

func serialized(_ request: HTTPRequest) -> Data {
    WireRequest(request).data
}

/// Sends each request on its own connection and reads its response.
func exchange(_ requests: [WireRequest], port: UInt16) async throws -> [SocketClient.Response] {
    try await Task.detached {
        try requests.map { request in
            let client = try SocketClient(port: port)
            client.send(request.data)
            return try client.response()
        }
    }.value
}

/// Claude Code 2.1.340's requests, recorded on 2026-12-09 (docs/plan.md, T20), with
/// their headers as recorded. The recorder's session id is not sent, and the recorder's
/// tool is replaced by `read_map`.
func recordedRequests(key: String) throws -> [WireRequest] {
    let folder = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
    let text = try String(contentsOf: folder.appending(path: "claude-code-mcp/claude-code-2.1.340.jsonl"), encoding: .utf8)
    return try text.split(separator: "\n").map { line in
        let entry = try JSON(data: Data(line.utf8))
        guard case .object(let recorded)? = entry["headers"] else { throw POSIXError(.EINVAL) }
        // The recording's JSON object does not keep the header order, so they go sorted.
        var request = WireRequest(
            method: try #require(entry["method"]?.string), path: try #require(entry["path"]?.string),
            headers: recorded.keys.sorted().map { ($0, recorded[$0]!.string!) }, body: Data())
        request["Mcp-Session-Id"] = nil
        #expect(request["Authorization"] == "Bearer FAKE-PANEL-KEY")
        request["Authorization"] = "Bearer \(key)"
        var body = entry["body"] ?? .null
        if body["method"] == "tools/call", case .object(var message) = body, case .object(var params)? = message["params"] {
            params["name"] = "read_map"
            params["arguments"] = [:]
            message["params"] = .object(params)
            body = .object(message)
        }
        request.body = body == .null ? Data() : body.data()
        return request
    }
}

@MainActor
@Suite("MCP server over the network", .serialized)
final class MCPNetworkTests {
    let server = MCPServer(version: "test", guide: sampleGuide)
    let host = FakeHost(costsMap())
    let key: String
    let port: UInt16

    init() async throws {
        key = server.register(host)
        port = try await server.start()
    }

    isolated deinit {
        server.stop()
    }

    /// The answers each come from the spec's text (docs/plan.md, "T23'ün sonucu"), written
    /// by hand.
    @Test func claudeCodesRecordedRequestsGetTheAnswersTheSpecAsksFor() async throws {
        let requests = try recordedRequests(key: key)
        #expect(requests.map { (try? JSON(data: $0.body))?["method"] ?? .null } == [
            "server/discover", "initialize", "notifications/initialized", .null, "tools/list", "tools/call",
        ])
        let responses = try await Task.detached { [port] in
            let client = try SocketClient(port: port)
            return try requests.map { request in
                client.send(request.data)
                return try client.response()
            }
        }.value
        #expect(responses.map(\.status) == [400, 200, 202, 405, 200, 200])
        #expect(responses[0].body.isEmpty)
        #expect(responses[2].body.isEmpty)
        #expect(responses.allSatisfy { $0.headers["mcp-session-id"] == nil })
        for index in [1, 4, 5] {
            #expect(responses[index].headers["content-type"] == "application/json")
            #expect(try JSON(data: responses[index].body)["id"] == JSON(data: requests[index].body)["id"])
        }
        #expect(try JSON(data: responses[1].body)["result"]?["protocolVersion"] == "2025-11-25")
        #expect(try JSON(data: responses[1].body)["result"]?["capabilities"]?["tools"] != nil)
        guard case .array(let tools)? = try JSON(data: responses[4].body)["result"]?["tools"] else {
            Issue.record("no tool list")
            return
        }
        #expect(tools.map { $0["name"]?.string } == ["read_map", "change_map", "read_guide"])
        let result = try JSON(data: responses[5].body)["result"]
        #expect(result?["isError"] == false)
        #expect(result?["content"] == [["type": "text", "text": "Nodes:\n- 1 \"Costs\" (center)\n  - 2 \"Rent\" (link 3)\n\nRelationship links: none"]])
    }

    /// The boundary of ADR 0004: only a request with a registered key and no `Origin`
    /// reaches a map.
    @Test func noRequestWithoutTheRightKeyOrWithAnOriginReadsOrChangesTheMap() async throws {
        let closed = FakeHost(costsMap())
        let unregistered = server.register(closed)
        server.unregister(unregistered)
        let changes: JSON = ["changes": [["change": "setTitle", "node": 1, "title": "Spend"]]]
        let reaching = try recordedRequests(key: key) + [
            call("read_map", [:], key: key), call("change_map", changes, key: key), call("read_guide", [:], key: key),
            rpc("ping", key: key), HTTPRequest(method: "DELETE", path: "/mcp", headers: ["Authorization": "Bearer \(key)"]),
        ].map(WireRequest.init)
        let toolNames = server.tools.arrayItems.compactMap { $0["name"]?.string }
        #expect(Set(toolNames) == Set(reaching.compactMap { try? JSON(data: $0.body)["params"]?["name"]?.string }))

        let key = key
        let variants: [(String, (WireRequest) -> WireRequest, Int)] = [
            ("no key", { var r = $0; r["Authorization"] = nil; return r }, 401),
            ("wrong key", { var r = $0; r["Authorization"] = "Bearer \(String(repeating: "0", count: 64))"; return r }, 401),
            ("closed window's key", { var r = $0; r["Authorization"] = "Bearer \(unregistered)"; return r }, 401),
            ("key without Bearer", { var r = $0; r["Authorization"] = key; return r }, 401),
            ("right key from a browser", { var r = $0; r["Origin"] = "http://localhost:3000"; return r }, 403),
        ]
        let before = host.stored
        var sent = 0
        for (name, variant, status) in variants {
            let responses = try await exchange(reaching.map(variant), port: port)
            #expect(responses.allSatisfy { $0.status == status && $0.body.isEmpty }, "\(name)")
            sent += responses.count
        }
        #expect(sent == variants.count * reaching.count)
        #expect(reaching.count >= 10)
        #expect(host.reads == 0)
        #expect(host.applies == 0)
        #expect(host.stored == before)
        #expect(closed.reads == 0)

        let responses = try await exchange(reaching, port: port)
        #expect(responses.filter { $0.status == 401 || $0.status == 403 }.isEmpty)
        #expect(host.reads > 0)
        #expect(host.applies > 0)
    }

    @Test func aRefusedRequestIsAnsweredBeforeItsBodyArrivesAndTheConnectionCloses() async throws {
        let closed = try await Task.detached { [port] in
            let client = try SocketClient(port: port)
            client.send(Data("POST /mcp HTTP/1.1\r\nhost: 127.0.0.1\r\ncontent-length: 50000000\r\n\r\n".utf8))
            let response = try client.response()
            return (response.status, client.isClosed())
        }.value
        #expect(closed == (401, true))
    }

    @Test(arguments: ["HELLO\r\n\r\n", "POST /mcp HTTP/1.1\r\nContent-Length: many\r\n\r\n", "POST /mcp HTTP/1.1\r\nno colon\r\n\r\n"])
    func anUnreadableRequestIsAnswered400AndTheConnectionCloses(text: String) async throws {
        let closed = try await Task.detached { [port] in
            let client = try SocketClient(port: port)
            client.send(Data(text.utf8))
            let response = try client.response()
            return (response.status, client.isClosed())
        }.value
        #expect(closed == (400, true))
    }

    @Test func aRequestArrivingInPiecesIsAnswered() async throws {
        let bytes = serialized(call("read_map", ["under": 2], key: key))
        let response = try await Task.detached { [port] in
            let client = try SocketClient(port: port)
            var rest = bytes[...]
            while !rest.isEmpty {
                client.send(Data(rest.prefix(7)))
                rest = rest.dropFirst(7)
                usleep(2000)
            }
            return try client.response()
        }.value
        #expect(response.status == 200)
        #expect(try toolResult(HTTPResponse(status: 200, body: response.body)).text.hasPrefix("Nodes:\n- 2 \"Rent\""))
    }

    @Test func aBodyLongerThanOneReadAndTurkishLettersArriveWhole() async throws {
        let title = String(repeating: "Ğüşıöç İ ", count: 20_000)
        let change = call("change_map", ["changes": [["change": "setTitle", "node": 2, "title": .string(title)]]], key: key)
        #expect(change.body.count > 1 << 17)
        let responses = try await exchange([change, call("read_map", ["under": 2], key: key)].map(WireRequest.init), port: port)
        #expect(responses.map(\.status) == [200, 200])
        #expect(host.stored.nodes[NodeID(value: 2)]?.title == title)
        let read = try toolResult(HTTPResponse(status: 200, body: responses[1].body))
        #expect(read.text.contains(title))
    }

    /// The first request waits for the user, so the second would overtake it if the
    /// connection answered them side by side.
    @Test func requestsSentTogetherOnOneConnectionAreAnsweredInOrder() async throws {
        server.editWaitLimit = .seconds(5)
        host.isUserEditing = true
        let host = host
        server.clock = SteppingClock { now in
            if now.offset >= .milliseconds(300) {
                host.isUserEditing = false
            }
        }
        var first = call("change_map", ["changes": [["change": "setTitle", "node": 2, "title": "Spend"]]], key: key)
        first.body = try JSON(data: first.body).replacing(id: "first").data()
        var second = call("read_map", ["under": 2], key: key)
        second.body = try JSON(data: second.body).replacing(id: "second").data()
        let bytes = serialized(first) + serialized(second)
        let responses = try await Task.detached { [port] in
            let client = try SocketClient(port: port)
            client.send(bytes)
            return try [client.response(), client.response()]
        }.value
        #expect(try responses.map { try JSON(data: $0.body)["id"] } == ["first", "second"])
        #expect(try toolResult(HTTPResponse(status: 200, body: responses[1].body)).text.hasPrefix("Nodes:\n- 2 \"Spend\""))
    }

    @Test(.enabled(if: !otherAddresses().isEmpty))
    func theServerCannotBeReachedOnAnyOtherAddressOfThisMac() async throws {
        let addresses = await Task.detached { reachableOtherAddresses() }.value
        #expect(!addresses.isEmpty)
        let refused = await Task.detached { [port] in
            addresses.filter { (try? SocketClient(port: port, address: $0)) == nil }
        }.value
        #expect(refused == addresses)
        let reached = try await exchange([WireRequest(rpc("ping", key: key))], port: port)
        #expect(reached.map(\.status) == [200])
    }
}

/// The address and port as a socket address: IPv4, or IPv6 with an optional "%en0" scope.
func withSocketAddress<T>(_ address: String, port: UInt16, _ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
    if address.contains(":") {
        var target = sockaddr_in6()
        target.sin6_family = sa_family_t(AF_INET6)
        target.sin6_port = port.bigEndian
        let parts = address.split(separator: "%", maxSplits: 1)
        inet_pton(AF_INET6, String(parts[0]), &target.sin6_addr)
        if parts.count == 2 {
            target.sin6_scope_id = if_nametoindex(String(parts[1]))
        }
        return withUnsafePointer(to: &target) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_in6>.size)) }
        }
    }
    var target = sockaddr_in()
    target.sin_family = sa_family_t(AF_INET)
    target.sin_port = port.bigEndian
    inet_pton(AF_INET, address, &target.sin_addr)
    return withUnsafePointer(to: &target) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
    }
}

/// The addresses of this Mac, other than loopback, that a socket listening on every
/// address can be reached on. Reaching one of them proves nothing in the way, so the
/// server not answering there is down to where it listens.
func reachableOtherAddresses() -> [String] {
    otherAddresses().filter { address in
        let listener = socket(address.contains(":") ? AF_INET6 : AF_INET, SOCK_STREAM, 0)
        defer { close(listener) }
        let any = address.contains(":") ? "::" : "0.0.0.0"
        guard withSocketAddress(any, port: 0, { bind(listener, $0, $1) }) == 0, listen(listener, 4) == 0 else { return false }
        var bound = sockaddr_storage()
        var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
        _ = withUnsafeMutablePointer(to: &bound) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(listener, $0, &length) }
        }
        let port = withUnsafePointer(to: &bound) {
            $0.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt16(bigEndian: $0.pointee.sin_port) }
        }
        return (try? SocketClient(port: port, address: address)) != nil
    }
}

/// This Mac's addresses that are not loopback.
func otherAddresses() -> [String] {
    var first: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&first) == 0 else { return [] }
    defer { freeifaddrs(first) }
    var addresses: [String] = []
    var next = first
    while let entry = next {
        next = entry.pointee.ifa_next
        guard let address = entry.pointee.ifa_addr, entry.pointee.ifa_flags & UInt32(IFF_LOOPBACK) == 0,
              entry.pointee.ifa_flags & UInt32(IFF_UP) != 0 else { continue }
        let family = Int32(address.pointee.sa_family)
        guard family == AF_INET || family == AF_INET6 else { continue }
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else {
            continue
        }
        addresses.append(String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self))
    }
    return addresses
}

extension JSON {
    func replacing(id: JSON) -> JSON {
        guard case .object(var members) = self else { return self }
        members["id"] = id
        return .object(members)
    }

    var arrayItems: [JSON] {
        guard case .array(let items) = self else { return [] }
        return items
    }
}
