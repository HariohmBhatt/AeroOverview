import Darwin
import Dispatch

public enum SwipeDirection: String, Sendable {
    case up, down, left, right

    public var isHorizontal: Bool { self == .left || self == .right }
    public var sign: Double { self == .up || self == .right ? 1 : -1 }

    fileprivate var beginCode: UInt64 {
        switch self {
        case .up: return 1
        case .down: return 2
        case .left: return 6
        case .right: return 7
        }
    }
}

public enum GestureEvent: Equatable, Sendable {
    case begin(SwipeDirection, travel: Double, velocity: Double)
    case progress(travel: Double, velocity: Double)
    case end(velocity: Double)
    case cancel
    case tap
}

public struct GestureFrame: Sendable {
    public let id: UInt64
    public let timestamp: UInt64
    public let event: GestureEvent

    public init(id: UInt64, timestamp: UInt64, event: GestureEvent) {
        self.id = id
        self.timestamp = timestamp
        self.event = event
    }
}

private struct WireFrame {
    // Five little-endian 64-bit words. The high bytes of kind carry the protocol version.
    static let version: UInt64 = 0xa30_0000_0000_0100
    static let size = 40

    let kind: UInt64
    let id: UInt64
    let timestamp: UInt64
    let travel: UInt64
    let velocity: UInt64

    init(_ frame: GestureFrame) {
        let payload: (UInt64, Double, Double)
        switch frame.event {
        case .begin(let direction, let travel, let velocity):
            payload = (direction.beginCode, travel, velocity)
        case .progress(let travel, let velocity):
            payload = (3, travel, velocity)
        case .end(let velocity):
            payload = (4, 0, velocity)
        case .cancel:
            payload = (5, 0, 0)
        case .tap:
            payload = (8, 0, 0)
        }
        kind = (Self.version | payload.0).littleEndian
        id = frame.id.littleEndian
        timestamp = frame.timestamp.littleEndian
        travel = payload.1.bitPattern.littleEndian
        velocity = payload.2.bitPattern.littleEndian
    }

    static func decode(_ bytes: UnsafeRawBufferPointer) -> GestureFrame? {
        guard bytes.count == size else { return nil }
        func word(_ index: Int) -> UInt64 {
            UInt64(littleEndian: bytes.loadUnaligned(fromByteOffset: index * 8, as: UInt64.self))
        }
        let kind = word(0)
        let id = word(1)
        let timestamp = word(2)
        let travel = Double(bitPattern: word(3))
        let velocity = Double(bitPattern: word(4))
        guard kind & ~0xff == version, id != 0, timestamp != 0,
              travel.isFinite, velocity.isFinite else { return nil }

        let event: GestureEvent
        switch kind & 0xff {
        case 1: event = .begin(.up, travel: travel, velocity: velocity)
        case 2: event = .begin(.down, travel: travel, velocity: velocity)
        case 3: event = .progress(travel: travel, velocity: velocity)
        case 4: event = .end(velocity: velocity)
        case 5: event = .cancel
        case 6: event = .begin(.left, travel: travel, velocity: velocity)
        case 7: event = .begin(.right, travel: travel, velocity: velocity)
        case 8: event = .tap
        default: return nil
        }
        return GestureFrame(id: id, timestamp: timestamp, event: event)
    }
}

private struct GestureAddress {
    let path: String
    var address: sockaddr_un

    init?() {
        // The GUI and launchd process may inherit different TMPDIR values.
        var directory = [CChar](repeating: 0, count: 1024)
        let length = confstr(_CS_DARWIN_USER_TEMP_DIR, &directory, directory.count)
        guard length > 1, length <= directory.count else { return nil }
        path = String(cString: directory) + "aerooverview-v1.sock"
        let bytes = path.utf8CString
        var address = sockaddr_un()
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &address.sun_path) { destination in
            bytes.withUnsafeBytes { destination.copyBytes(from: $0) }
        }
        self.address = address
    }

    func withAddress<T>(_ use: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
        withUnsafePointer(to: address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                use($0, socklen_t(address.sun_len))
            }
        }
    }

    static func makeSocket() -> Int32? {
        let fd = socket(AF_UNIX, SOCK_DGRAM, 0)
        guard fd >= 0 else { return nil }
        guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0, fcntl(fd, F_SETFD, FD_CLOEXEC) == 0 else {
            close(fd)
            return nil
        }
        return fd
    }
}

public final class GestureSender {
    private let endpoint: GestureAddress
    private let fd: Int32

    public init?() {
        guard let endpoint = GestureAddress(), let fd = GestureAddress.makeSocket() else { return nil }
        self.endpoint = endpoint
        self.fd = fd
    }

    deinit { close(fd) }

    public func send(_ frame: GestureFrame) -> Bool {
        withUnsafeBytes(of: WireFrame(frame)) { bytes in
            endpoint.withAddress { address, length in
                sendto(fd, bytes.baseAddress, bytes.count, 0, address, length) == bytes.count
            }
        }
    }
}

public final class GestureReceiver {
    private let source: DispatchSourceRead

    // Only the existing app instance lock holder may bind this address.
    public init?(receive: @escaping (GestureFrame) -> Void) {
        guard let endpoint = GestureAddress(), let fd = GestureAddress.makeSocket() else { return nil }
        unlink(endpoint.path)
        guard endpoint.withAddress({ bind(fd, $0, $1) }) == 0 else {
            close(fd)
            return nil
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        self.source = source
        source.setEventHandler {
            // Bound each drain so a backlog cannot monopolize the AppKit run loop.
            withUnsafeTemporaryAllocation(byteCount: WireFrame.size + 1, alignment: 8) { buffer in
                for _ in 0..<64 {
                    let size = recv(fd, buffer.baseAddress, buffer.count, 0)
                    guard size >= 0 else { break }
                    let bytes = UnsafeRawBufferPointer(start: buffer.baseAddress, count: size)
                    if let frame = WireFrame.decode(bytes) { receive(frame) }
                }
            }
        }
        // The next lock holder removes the stale path, including after a crash.
        source.setCancelHandler { close(fd) }
        source.resume()
    }

    deinit { source.cancel() }
}
