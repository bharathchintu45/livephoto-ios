import Foundation

enum LocalNetwork {
    /// Private, link-local and loopback addresses only (IPv4, IPv6, and IPv4-mapped IPv6).
    static func isLocalPeer(_ ip: String) -> Bool {
        let host = String(ip.split(separator: "%", maxSplits: 1).first ?? "")
        var v4 = in_addr()
        if inet_pton(AF_INET, host, &v4) == 1 {
            return isLocalV4(withUnsafeBytes(of: v4.s_addr) { Array($0) })
        }
        var v6 = in6_addr()
        guard inet_pton(AF_INET6, host, &v6) == 1 else { return false }
        let b = withUnsafeBytes(of: v6) { Array($0) }
        if b[0..<10].allSatisfy({ $0 == 0 }) && b[10] == 0xFF && b[11] == 0xFF { return isLocalV4(Array(b[12..<16])) }
        if b[0..<15].allSatisfy({ $0 == 0 }) && b[15] == 1 { return true }       // ::1
        if b[0] == 0xFE && (b[1] & 0xC0) == 0x80 { return true }                  // fe80::/10
        return (b[0] & 0xFE) == 0xFC                                               // fc00::/7
    }

    private static func isLocalV4(_ b: [UInt8]) -> Bool {
        switch (b[0], b[1]) {
        case (10, _), (127, _), (192, 168), (169, 254): return true
        case (172, 16...31): return true
        default: return false
        }
    }

    /// IPv4 addresses of this device the camera can reach: en0 = Wi-Fi, bridge100 = Hotspot.
    static func addresses() -> [(label: String, ip: String)] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }
        var list: [(label: String, ip: String)] = []
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            guard let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
                  (ifa.ifa_flags & UInt32(IFF_UP)) != 0 else { continue }
            let name = String(cString: ifa.ifa_name)
            if name == "lo0" { continue }
            var sin = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
            var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &sin.sin_addr, &buf, socklen_t(INET_ADDRSTRLEN)) != nil else { continue }
            let label = name == "en0" ? "Wi-Fi" : name == "bridge100" ? "Hotspot" : name
            list.append((label, String(cString: buf)))
        }
        return list
    }
}
