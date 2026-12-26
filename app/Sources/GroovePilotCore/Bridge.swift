import Foundation

public typealias JSON = [String: Any]

public struct BridgeError: LocalizedError {
    public let message: String
    public init(_ m: String) { message = m }
    public var errorDescription: String? { message }
}

/// Blocking JSON-lines client for the Ableton side. Call it off the main thread.
public enum Bridge {
    public static var infoPath: String {
        ProcessInfo.processInfo.environment["GROOVEPILOT_INFO"]
            ?? NSHomeDirectory() + "/Library/Application Support/GroovePilot/bridge.json"
    }

    public static func send(_ request: JSON, timeout: Int = 15) throws -> JSON {
        let offline = BridgeError(L("Ableton ist nicht verbunden.", "Ableton is not connected."))
        guard let d = FileManager.default.contents(atPath: infoPath),
              let info = try? JSONSerialization.jsonObject(with: d) as? JSON,
              let port = info["port"] as? Int, let token = info["token"] as? String else { throw offline }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw offline }
        defer { close(fd) }
        var tv = timeval(tv_sec: timeout, tv_usec: 0), one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, 4)
        var a = sockaddr_in()
        a.sin_family = sa_family_t(AF_INET)
        a.sin_port = in_port_t(UInt16(truncatingIfNeeded: port)).bigEndian
        a.sin_addr.s_addr = inet_addr("127.0.0.1")
        let rc = withUnsafePointer(to: &a) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard rc == 0 else { throw offline }
        var req = request
        req["token"] = token
        req["lang"] = Language.english ? "en" : "de"
        let out = try JSONSerialization.data(withJSONObject: req) + Data([10])
        var sent = 0
        while sent < out.count {
            let n = out.withUnsafeBytes { Darwin.send(fd, $0.baseAddress! + sent, out.count - sent, 0) }
            guard n > 0 else { throw offline }
            sent += n
        }
        var data = Data(), buf = [UInt8](repeating: 0, count: 65536)
        while data.last != 10 {
            let n = recv(fd, &buf, buf.count, 0)
            guard n > 0 else { throw BridgeError(L("Ableton antwortet nicht. Prüfe in Live, ob die Änderung angekommen ist.", "Ableton does not answer. Check in Live whether the change arrived.")) }
            data.append(contentsOf: buf[0..<n])
        }
        guard let r = try JSONSerialization.jsonObject(with: data) as? JSON else { throw offline }
        return r
    }
}
