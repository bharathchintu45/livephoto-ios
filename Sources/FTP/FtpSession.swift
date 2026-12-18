import Foundation

/// One camera's control connection, without the network: commands in, actions out.
final class FtpSession {
    private let config: FtpConfig
    private let clientIP: String
    private let now: () -> Date
    private var pendingUser: String?
    private var cwd = "/"
    private var pendingPassive: PassiveMode?
    private var passiveReady = false
    private(set) var isLoggedIn = false

    /// Process-wide so two connections in the same millisecond still get different names.
    private static let counterLock = NSLock()
    private static var counter = 0

    private static let beforeLogin: Set<String> = ["USER", "PASS", "AUTH", "SYST", "FEAT", "OPTS", "QUIT", "NOOP"]

    init(config: FtpConfig, clientIP: String, now: @escaping () -> Date = Date.init) {
        self.config = config
        self.clientIP = clientIP
        self.now = now
    }

    func greeting() -> [FtpAction] { [.reply(220, "LivePhoto test FTP ready")] }

    func handle(_ c: FtpCommand) -> [FtpAction] {
        SpikeLog.shared.add("ftp", c.verb == "PASS" ? "\(clientIP) PASS ****" : "\(clientIP) \(c.verb) \(c.argument)")
        if !isLoggedIn && !Self.beforeLogin.contains(c.verb) { return [.reply(530, "Please log in")] }
        switch c.verb {
        case "USER":
            pendingUser = c.argument
            isLoggedIn = false
            return [.reply(331, "Password required")]
        case "PASS":
            guard let user = pendingUser else { return [.reply(503, "Send USER first")] }
            pendingUser = nil
            isLoggedIn = user == config.user && c.argument == config.password
            SpikeLog.shared.add("ftp", "\(clientIP) login \(isLoggedIn ? "ok" : "refused") user=\(user)")
            return isLoggedIn ? [.reply(230, "Logged in")] : [.reply(530, "Login incorrect")]
        case "AUTH": return [.reply(502, "TLS is not supported")]
        case "SYST": return [.reply(215, "UNIX Type: L8")]
        case "FEAT": return [.reply(211, "Features:\n EPSV\n PASV\n SIZE\n UTF8\nEnd")]
        case "OPTS": return [.reply(200, "OK")]
        case "QUIT": return [.reply(221, "Bye"), .close]
        case "TYPE", "MODE", "STRU", "NOOP": return [.reply(200, "OK")]
        case "PWD", "XPWD": return [.reply(257, "\"\(cwd)\" is the current folder")]
        case "CWD", "XCWD":
            cwd = resolve(c.argument)
            return [.reply(250, "Folder changed")]
        case "CDUP", "XCUP":
            cwd = resolve("..")
            return [.reply(250, "Folder changed")]
        case "MKD", "XMKD": return [.reply(257, "\"\(resolve(c.argument))\" created")]
        case "SIZE", "MDTM": return [.reply(550, "No such file")]
        case "REST": return [.reply(502, "Resume is not supported")]
        case "PORT", "EPRT": return [.reply(502, "Use passive mode")]
        case "PASV":
            pendingPassive = .pasv
            return [.openPassive(.pasv)]
        case "EPSV":
            pendingPassive = .epsv
            return [.openPassive(.epsv)]
        case "STOR", "APPE", "STOU":
            let original = c.verb == "STOU" ? "photo.jpg" : c.argument
            if original.isEmpty { return [.reply(501, "File name needed")] }
            guard takePassive() else { return [.reply(425, "Use PASV first")] }
            return [.reply(150, "Opening data connection"), .receive(storedName: storedName(for: original), originalName: original)]
        case "LIST", "NLST":
            guard takePassive() else { return [.reply(425, "Use PASV first")] }
            return [.reply(150, "Opening data connection"), .sendList]
        case "RETR": return [.reply(550, "Downloads are not allowed")]
        case "RNFR": return [.reply(350, "Ready for RNTO")]
        case "RNTO": return [.reply(250, "Renamed")]
        case "DELE": return [.reply(250, "Deleted")]
        case "ALLO": return [.reply(202, "No storage allocation needed")]
        default: return [.reply(502, "Command not implemented")]
        }
    }

    func passiveOpened(serverIP: String, port: UInt16) -> [FtpAction] {
        passiveReady = true
        if pendingPassive == .epsv { return [.reply(229, FtpReplies.epsv(port: port))] }
        return [.reply(227, FtpReplies.pasv(ip: serverIP, port: port))]
    }

    func transferFinished(_ r: TransferResult) -> [FtpAction] {
        switch r {
        case .jpeg, .skipped: return [.reply(226, "Transfer complete")]
        case .listed: return [.reply(226, "Listing sent")]
        case .notJpeg: return [.reply(551, "Not a JPEG")]
        case .incomplete: return [.reply(551, "Transfer incomplete")]
        case .tooLarge: return [.reply(552, "File too large")]
        }
    }

    private func takePassive() -> Bool {
        defer { passiveReady = false; pendingPassive = nil }
        return passiveReady
    }

    /// Virtual folders: cameras only need CWD/PWD to agree.
    private func resolve(_ path: String) -> String {
        var parts = path.hasPrefix("/") ? [] : cwd.split(separator: "/").map(String.init)
        for p in path.split(separator: "/").map(String.init) where p != "." {
            if p == ".." { _ = parts.popLast() } else { parts.append(p) }
        }
        return "/" + parts.joined(separator: "/")
    }

    private func storedName(for original: String) -> String {
        let last = original.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? ""
        let kept = last.filter { $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0)) }
        var safe = String(kept.drop(while: { $0 == "." }).prefix(100))
        if safe.isEmpty { safe = "photo.jpg" }
        Self.counterLock.lock()
        Self.counter += 1
        let n = Self.counter
        Self.counterLock.unlock()
        return "\(Int64(now().timeIntervalSince1970 * 1000))-\(n)-\(safe)"
    }
}
