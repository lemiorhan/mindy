import Foundation

public struct HTTPRequest: Sendable {
    public var method: String
    public var path: String
    /// Names are lowercased.
    public var headers: [String: String]
    public var body: Data

    public init(method: String, path: String, headers: [String: String] = [:], body: Data = Data()) {
        self.method = method
        self.path = path
        self.headers = Dictionary(headers.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { $1 })
        self.body = body
    }
}

public struct HTTPResponse: Equatable, Sendable {
    public var status: Int
    public var headers: [String: String]
    public var body: Data

    public init(status: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.status = status
        self.headers = headers
        self.body = body
    }

    static func json(_ value: JSON, status: Int = 200) -> HTTPResponse {
        HTTPResponse(status: status, headers: ["Content-Type": "application/json"], body: value.data())
    }

    func serialized(closing: Bool) -> Data {
        var head = "HTTP/1.1 \(status) \(Self.reasons[status] ?? "Status")\r\n"
        for (name, value) in headers.sorted(by: { $0.key < $1.key }) {
            head += "\(name): \(value)\r\n"
        }
        head += "Content-Length: \(body.count)\r\n"
        if closing {
            head += "Connection: close\r\n"
        }
        head += "\r\n"
        return Data(head.utf8) + body
    }

    private static let reasons = [
        200: "OK", 202: "Accepted", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden",
        404: "Not Found", 405: "Method Not Allowed",
    ]
}

/// Splits the bytes of one connection into requests. Bytes arrive in pieces, and one
/// piece can end inside a request or hold several.
struct HTTPRequestReader {
    enum Next {
        /// The head is read and its body is not: the server can refuse it before the
        /// body arrives.
        case head(HTTPRequest)
        case request(HTTPRequest)
        case needMore
        case malformed
    }

    private var buffer = Data()
    private var head: (request: HTTPRequest, length: Int)?

    mutating func append(_ data: Data) {
        buffer.append(data)
    }

    mutating func next() -> Next {
        if let (request, length) = head {
            guard buffer.count >= length else { return .needMore }
            var complete = request
            complete.body = Data(buffer.prefix(length))
            buffer = Data(buffer.dropFirst(length))
            head = nil
            return .request(complete)
        }
        guard let end = buffer.firstRange(of: Data("\r\n\r\n".utf8)) else { return .needMore }
        guard let text = String(data: buffer[buffer.startIndex..<end.lowerBound], encoding: .utf8) else {
            return .malformed
        }
        buffer = Data(buffer[end.upperBound...])
        var lines = text.components(separatedBy: "\r\n")
        let start = lines.removeFirst().split(separator: " ")
        guard start.count == 3, start[2].hasPrefix("HTTP/1.") else { return .malformed }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { return .malformed }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length: Int
        if let declared = headers["content-length"] {
            guard let number = Int(declared), number >= 0 else { return .malformed }
            length = number
        } else {
            length = 0
        }
        let request = HTTPRequest(method: String(start[0]), path: String(start[1]), headers: headers)
        head = (request, length)
        return .head(request)
    }
}
