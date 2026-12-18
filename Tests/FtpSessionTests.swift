import XCTest
@testable import LivePhotoSpike

final class FtpSessionTests: XCTestCase {
    private func session(loggedIn: Bool = true) -> FtpSession {
        let s = FtpSession(config: FtpConfig(password: "12345678"), clientIP: "192.168.1.9")
        if loggedIn {
            _ = s.handle(FtpCommand(verb: "USER", argument: "livephoto"))
            _ = s.handle(FtpCommand(verb: "PASS", argument: "12345678"))
        }
        return s
    }

    private func replies(_ s: FtpSession, _ line: String) -> [FtpAction] { s.handle(FtpCommand.parse(line)!) }

    private func code(_ actions: [FtpAction]) -> Int? {
        for a in actions { if case let .reply(c, _) = a { return c } }
        return nil
    }

    private func text(_ actions: [FtpAction]) -> String? {
        for a in actions { if case let .reply(_, t) = a { return t } }
        return nil
    }

    private func withPassive(_ s: FtpSession) -> FtpSession {
        _ = replies(s, "PASV")
        _ = s.passiveOpened(serverIP: "192.168.1.5", port: 40000)
        return s
    }

    func testParse() {
        XCTAssertEqual(FtpCommand.parse("stor DSC 1.JPG\r\n"), FtpCommand(verb: "STOR", argument: "DSC 1.JPG"))
        XCTAssertEqual(FtpCommand.parse("NOOP"), FtpCommand(verb: "NOOP", argument: ""))
        XCTAssertNil(FtpCommand.parse("\r\n"))
    }

    func testGreetingAndLogin() {
        let s = session(loggedIn: false)
        XCTAssertEqual(code(s.greeting()), 220)
        XCTAssertEqual(code(replies(s, "USER livephoto")), 331)
        XCTAssertEqual(code(replies(s, "PASS 12345678")), 230)
        XCTAssertTrue(s.isLoggedIn)
    }

    func testWrongPassword() {
        let s = session(loggedIn: false)
        _ = replies(s, "USER livephoto")
        XCTAssertEqual(code(replies(s, "PASS 00000000")), 530)
        XCTAssertFalse(s.isLoggedIn)
    }

    func testCommandsBeforeLogin() {
        let s = session(loggedIn: false)
        XCTAssertEqual(code(replies(s, "CWD /DCIM")), 530)
        XCTAssertEqual(code(replies(s, "AUTH TLS")), 502)
        XCTAssertEqual(replies(s, "SYST"), [.reply(215, "UNIX Type: L8")])
        let feat = replies(s, "FEAT")
        XCTAssertEqual(code(feat), 211)
        for item in ["EPSV", "PASV", "SIZE", "UTF8"] { XCTAssertTrue(text(feat)!.contains(" \(item)\n"), item) }
        XCTAssertEqual(code(replies(s, "OPTS UTF8 ON")), 200)
        XCTAssertEqual(replies(s, "QUIT"), [.reply(221, "Bye"), .close])
    }

    func testLoggedInCommands() {
        let s = session()
        for line in ["TYPE I", "TYPE A", "MODE S", "STRU F", "NOOP"] { XCTAssertEqual(code(replies(s, line)), 200, line) }
        XCTAssertEqual(text(replies(s, "PWD")), "\"/\" is the current folder")
        XCTAssertEqual(code(replies(s, "CWD /DCIM/100MSDCF")), 250)
        XCTAssertEqual(text(replies(s, "PWD")), "\"/DCIM/100MSDCF\" is the current folder")
        XCTAssertEqual(code(replies(s, "CDUP")), 250)
        XCTAssertEqual(text(replies(s, "PWD")), "\"/DCIM\" is the current folder")
        XCTAssertEqual(code(replies(s, "MKD /DCIM")), 257)
        XCTAssertEqual(code(replies(s, "MKD /DCIM")), 257)
        let expected: [(String, Int)] = [
            ("SIZE x.jpg", 550), ("MDTM x.jpg", 550), ("REST 1000", 502), ("PORT 1,2,3,4,5,6", 502),
            ("EPRT |1|1.2.3.4|5000|", 502), ("RETR a.jpg", 550), ("RNFR a.tmp", 350), ("RNTO a.jpg", 250),
            ("DELE a.jpg", 250), ("ALLO 100", 202), ("SITE x", 502), ("XYZZY", 502),
        ]
        for (line, c) in expected { XCTAssertEqual(code(replies(s, line)), c, line) }
        XCTAssertEqual(text(replies(s, "PORT 1,2,3,4,5,6")), "Use passive mode")
        XCTAssertEqual(text(replies(s, "RETR a.jpg")), "Downloads are not allowed")
    }

    func testPassiveActions() {
        let s = session()
        XCTAssertEqual(replies(s, "PASV"), [.openPassive(.pasv)])
        XCTAssertEqual(replies(s, "EPSV"), [.openPassive(.epsv)])
    }

    func testStorNeedsPassive() {
        XCTAssertEqual(code(replies(session(), "STOR a.jpg")), 425)
    }

    func testTransferCommandsAfterPassive() {
        let stor = replies(withPassive(session()), "STOR DSC00001.JPG")
        XCTAssertEqual(code(stor), 150)
        guard stor.count == 2, case let .receive(stored, original) = stor[1] else { return XCTFail("\(stor)") }
        XCTAssertEqual(original, "DSC00001.JPG")
        XCTAssertTrue(stored.hasSuffix("DSC00001.JPG"))
        for verb in ["APPE a.jpg", "STOU"] {
            let r = replies(withPassive(session()), verb)
            XCTAssertEqual(code(r), 150, verb)
            guard r.count == 2, case .receive = r[1] else { return XCTFail("\(verb): \(r)") }
        }
        for verb in ["LIST", "NLST"] {
            XCTAssertEqual(replies(withPassive(session()), verb), [.reply(150, "Opening data connection"), .sendList], verb)
        }
    }

    func testPassiveRepliesAreFormatted() {
        let s = session()
        _ = replies(s, "PASV")
        XCTAssertEqual(s.passiveOpened(serverIP: "192.168.1.5", port: 40000), [.reply(227, "Entering Passive Mode (192,168,1,5,156,64)")])
        _ = replies(s, "EPSV")
        XCTAssertEqual(s.passiveOpened(serverIP: "192.168.1.5", port: 40000), [.reply(229, "Entering Extended Passive Mode (|||40000|)")])
    }

    func testTransferRepliesMatchTheResult() {
        let s = session()
        let cases: [(TransferResult, Int)] = [
            (.jpeg(bytes: 1, sha256: "a"), 226), (.skipped(ext: "arw"), 226), (.listed, 226),
            (.notJpeg, 551), (.incomplete(bytes: 1), 551), (.tooLarge, 552),
        ]
        for (result, c) in cases { XCTAssertEqual(code(s.transferFinished(result)), c, "\(result)") }
    }

    func testEveryCameraCommandGetsAReply() {
        let verbs = ["USER livephoto", "PASS 12345678", "SYST", "FEAT", "OPTS UTF8 ON", "TYPE I", "TYPE A", "MODE S",
                     "STRU F", "NOOP", "PWD", "XPWD", "CWD /DCIM/100MSDCF", "CDUP", "MKD /DCIM", "XMKD /DCIM", "SIZE a.jpg",
                     "MDTM a.jpg", "REST 0", "PORT 1,2,3,4,5,6", "EPRT |1|1.2.3.4|5|", "PASV", "EPSV", "STOR a.jpg",
                     "APPE a.jpg", "STOU", "LIST", "NLST", "RETR a.jpg", "RNFR a", "RNTO b", "DELE a", "ALLO 1", "SITE x",
                     "AUTH TLS", "HELP", "XYZZY"]
        for line in verbs {
            let actions = replies(withPassive(session()), line)
            XCTAssertFalse(actions.isEmpty, line)
            XCTAssertNotEqual(actions, [.close], line)
        }
        XCTAssertEqual(replies(session(), "QUIT").last, .close)
    }

    func testStoredNameIsSafeAndUnique() {
        let s = withPassive(session())
        guard case let .receive(a, _)? = replies(s, "STOR DCIM/100MSDCF/DSC00001.JPG").last else { return XCTFail() }
        _ = withPassive(s)
        guard case let .receive(b, _)? = replies(s, "STOR ../../DSC00001.JPG").last else { return XCTFail() }
        for name in [a, b] {
            XCTAssertFalse(name.contains("/") || name.contains("\\") || name.contains(".."), name)
            XCTAssertTrue(name.hasSuffix("DSC00001.JPG"), name)
        }
        XCTAssertNotEqual(a, b)
    }

    func testFormatMultiLine() {
        XCTAssertEqual(FtpReplies.format(211, "Features:\n EPSV\nEnd"), "211-Features:\r\n EPSV\r\n211 End\r\n")
        XCTAssertEqual(FtpReplies.format(200, "OK"), "200 OK\r\n")
    }
}
