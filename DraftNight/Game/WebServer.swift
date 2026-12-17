import Darwin
import Foundation

/// A small web server for phones on the same Wi-Fi. It hands out the page they play on, takes
/// what they do, and keeps a line open to each one so the app can push the draft to it.
///
/// Plain sockets, because iOS only asks for local network permission when an app reaches out.
/// Waiting for phones to connect needs none.
final class WebServer: @unchecked Sendable {
    struct Request {
        var method: String
        var path: String
        var query: [String: String]
        var body: Data
    }

    struct Response {
        var status = 200
        var type = "application/json"
        var body = Data()
        var lasting = false
    }

    /// Answers everything except `/events`. Called on a background thread; reply from anywhere.
    var respond: (Request, @escaping (Response) -> Void) -> Void = { _, reply in reply(Response(status: 404)) }
    /// A phone's line opened or closed. Called on a background thread.
    var lineChanged: (_ key: String, _ open: Bool) -> Void = { _, _ in }

    private(set) var port: UInt16 = 0

    private let lock = NSLock()
    /// Signals when the thread that takes new phones has closed its socket and finished.
    private var finished: DispatchSemaphore?
    private var run = 0
    private var lines: [Line] = []

    /// One phone's open line. Only the newest message matters, so a slow phone skips to it.
    private final class Line: @unchecked Sendable {
        let socket: Int32
        let key: String
        let queue = DispatchQueue(label: "line")
        private let lock = NSLock()
        private var next: Data?
        private var closed = false

        init(socket: Int32, key: String) {
            self.socket = socket
            self.key = key
        }

        func send(_ data: Data) {
            lock.lock()
            let idle = next == nil
            next = data
            lock.unlock()
            guard idle else { return }
            queue.async { [self] in
                lock.lock()
                let data = next
                next = nil
                lock.unlock()
                if let data { write(data) }
            }
        }

        func ping() { queue.async { [self] in write(Data(":\n\n".utf8)) } }

        /// Hangs up. The thread waiting on this line notices and tidies it away.
        func hangUp() { queue.async { [self] in if !closed { shutdown(socket, SHUT_RDWR) } } }

        /// Runs after any write in progress, because the number gets reused for the next phone.
        func close() {
            queue.async { [self] in
                closed = true
                Darwin.close(socket)
            }
        }

        private func write(_ data: Data) {
            guard !closed else { return }
            if !WebServer.write(data, to: socket) { shutdown(socket, SHUT_RDWR) }
        }
    }

    // MARK: Starting and stopping

    /// False once iOS has broken the socket, which it does while the app is asleep.
    var isListening: Bool {
        lock.lock()
        defer { lock.unlock() }
        return finished != nil
    }

    /// Starts listening, or starts again on the same port so nobody has to scan twice.
    @discardableResult
    func start() -> Bool {
        stop()
        let wanted = port == 0 ? Array(8080...8099) : [port] + Array(8080...8099)
        for candidate in wanted {
            guard let socket = Self.listen(on: candidate) else { continue }
            let done = DispatchSemaphore(value: 0)
            lock.lock()
            finished = done
            port = candidate
            run += 1
            let current = run
            lock.unlock()
            let thread = Thread { [weak self] in self?.accept(on: socket, run: current, done: done) }
            thread.name = "Draft Night web server"
            thread.start()
            return true
        }
        return false
    }

    func stop() {
        lock.lock()
        run += 1
        let done = finished
        finished = nil
        let open = lines
        lock.unlock()
        // The port is only free again once the old socket is closed, a twentieth of a second at most.
        _ = done?.wait(timeout: .now() + 1)
        for line in open { line.hangUp() }
    }

    /// Sends each phone its own view of the draft.
    func push(_ view: (String) -> String) {
        lock.lock()
        let open = lines
        lock.unlock()
        var made: [String: Data] = [:]
        for line in open {
            let data = made[line.key] ?? Data("data: \(view(line.key))\n\n".utf8)
            made[line.key] = data
            line.send(data)
        }
    }

    /// Keeps quiet lines from being dropped. Call it every few seconds.
    func ping() {
        lock.lock()
        let open = lines
        lock.unlock()
        for line in open { line.ping() }
    }

    private func isCurrent(_ number: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return run == number
    }

    private static func listen(on port: UInt16) -> Int32? {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        set(fd, SOL_SOCKET, SO_REUSEADDR, 1)
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr = in_addr(s_addr: 0)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0, Darwin.listen(fd, 64) == 0 else {
            Darwin.close(fd)
            return nil
        }
        return fd
    }

    private func accept(on socket: Int32, run: Int, done: DispatchSemaphore) {
        while isCurrent(run) {
            var waiting = pollfd(fd: socket, events: Int16(POLLIN), revents: 0)
            let ready = poll(&waiting, 1, 50)
            guard ready > 0 else { continue }
            let fd = Darwin.accept(socket, nil, nil)
            guard fd >= 0 else {
                if errno == EINTR || errno == ECONNABORTED { continue }
                break
            }
            Self.set(fd, SOL_SOCKET, SO_NOSIGPIPE, 1)
            Self.set(fd, IPPROTO_TCP, TCP_NODELAY, 1)
            // A phone that walks out of range is gone after eight seconds, not several minutes.
            Self.set(fd, IPPROTO_TCP, TCP_RXT_CONNDROPTIME, 8)
            Self.setTimeout(fd, SO_RCVTIMEO, seconds: 15)
            Self.setTimeout(fd, SO_SNDTIMEO, seconds: 5)
            let thread = Thread { [weak self] in self?.serve(fd) }
            thread.start()
        }
        Darwin.close(socket)
        lock.lock()
        if finished === done { finished = nil }
        lock.unlock()
        done.signal()
    }

    // MARK: One request

    private func serve(_ fd: Int32) {
        guard let request = Self.read(from: fd) else {
            Darwin.close(fd)
            return
        }
        if request.method == "GET", request.path == "/events", let key = request.query["key"], key.count <= 64 {
            hold(fd, key: key)
            return
        }
        respond(request) { response in
            DispatchQueue.global(qos: .userInitiated).async {
                let names = [200: "OK", 400: "Bad Request", 404: "Not Found"]
                var head = "HTTP/1.1 \(response.status) \(names[response.status] ?? "Error")\r\n"
                head += "Content-Type: \(response.type)\r\nContent-Length: \(response.body.count)\r\n"
                head += "Cache-Control: \(response.lasting ? "max-age=86400" : "no-store")\r\n"
                head += "X-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n"
                _ = Self.write(Data(head.utf8) + (request.method == "HEAD" ? Data() : response.body), to: fd)
                shutdown(fd, SHUT_WR)
                Darwin.close(fd)
            }
        }
    }

    /// Keeps a phone's line open until it goes away.
    private func hold(_ fd: Int32, key: String) {
        let head = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-store\r\nConnection: keep-alive\r\n\r\nretry: 1000\n\n"
        guard Self.write(Data(head.utf8), to: fd) else {
            Darwin.close(fd)
            return
        }
        let line = Line(socket: fd, key: key)
        lock.lock()
        lines.append(line)
        lock.unlock()
        lineChanged(key, true)

        var scrap = [UInt8](repeating: 0, count: 256)
        while true {
            let count = recv(fd, &scrap, scrap.count, 0)
            if count > 0 { continue }
            if count < 0, errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR { continue }
            break
        }

        lock.lock()
        lines.removeAll { $0 === line }
        let another = lines.contains { $0.key == key }
        lock.unlock()
        line.close()
        if !another { lineChanged(key, false) }
    }

    private static func read(from fd: Int32) -> Request? {
        var data = Data()
        var chunk = [UInt8](repeating: 0, count: 8192)
        let gap = Data("\r\n\r\n".utf8)
        var end: Range<Data.Index>?
        while end == nil {
            let count = recv(fd, &chunk, chunk.count, 0)
            guard count > 0, data.count < 32_768 else { return nil }
            data.append(contentsOf: chunk[0..<count])
            end = data.range(of: gap)
        }
        guard let end else { return nil }
        let lines = String(decoding: data[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let parts = lines[0].split(separator: " ")
        guard parts.count >= 2, let url = URLComponents(string: String(parts[1])) else { return nil }
        var length = 0
        for line in lines.dropFirst() where line.lowercased().hasPrefix("content-length:") {
            length = Int(line.dropFirst(15).trimmingCharacters(in: .whitespaces)) ?? 0
        }
        guard length >= 0, length <= 32_768 else { return nil }
        var body = Data(data[end.upperBound...])
        while body.count < length {
            let count = recv(fd, &chunk, chunk.count, 0)
            guard count > 0 else { return nil }
            body.append(contentsOf: chunk[0..<count])
        }
        var query: [String: String] = [:]
        for item in url.queryItems ?? [] { query[item.name] = item.value ?? "" }
        return Request(method: String(parts[0]), path: url.path, query: query, body: body)
    }

    private static func write(_ data: Data, to fd: Int32) -> Bool {
        data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) -> Bool in
            guard let base = buffer.baseAddress else { return true }
            var sent = 0
            while sent < buffer.count {
                let count = Darwin.send(fd, base + sent, buffer.count - sent, 0)
                if count > 0 { sent += count } else if count < 0, errno == EINTR { continue } else { return false }
            }
            return true
        }
    }

    private static func set(_ fd: Int32, _ level: Int32, _ option: Int32, _ value: Int32) {
        var value = value
        setsockopt(fd, level, option, &value, socklen_t(MemoryLayout<Int32>.size))
    }

    private static func setTimeout(_ fd: Int32, _ option: Int32, seconds: Int) {
        var time = timeval(tv_sec: seconds, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, option, &time, socklen_t(MemoryLayout<timeval>.size))
    }

    // MARK: Where to find it

    /// This device's address on the Wi-Fi, or on its own hotspot.
    static func localAddress() -> String? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let start = first else { return nil }
        defer { freeifaddrs(first) }
        var best: (rank: Int, address: String)?
        for item in sequence(first: start, next: { $0.pointee.ifa_next }) {
            let flags = Int32(item.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0, flags & IFF_BROADCAST != 0,
                  let address = item.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: item.pointee.ifa_name)
            let rank = name == "en0" ? 0 : name.hasPrefix("en") ? 1 : name.hasPrefix("bridge") ? 2 : 9
            guard rank < 9, rank < best?.rank ?? 9 else { continue }
            var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let found = String(cString: text)
            // 169.254 means the Wi-Fi never gave this device a real address.
            if !found.hasPrefix("169.254.") { best = (rank, found) }
        }
        return best?.address
    }
}
