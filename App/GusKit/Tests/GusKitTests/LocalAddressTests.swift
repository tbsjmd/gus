import Foundation
import Testing
import WebKit
@testable import GusKit

@Suite("Pages on the owner's own Mac")
struct LocalAddressTests {
    static let blocked = [
        "localhost", "LOCALHOST", "localhost.", "foo.localhost", "127.0.0.1", "127.0.0.1.", "127.0.0.2", "127.1",
        "2130706433", "0x7f.1", "0177.0.0.1", "0.0.0.0", "0", "::1", "[::1]", "::", "::ffff:127.0.0.1",
        "[::ffff:7f00:1]", "::ffff:0.0.0.0", "printer.local", "printer.local.", "Bens-Mac.LOCAL", "local",
    ]
    static let allowed = [
        "example.com", "localhost.example.com", "notlocal.com", "notlocalhost", "local.example.com", "mylocal",
        "127.example.com", "192.168.1.1", "10.0.0.1", "172.16.0.1", "fe80::1", "2606:4700::1", "128.0.0.1", "",
    ]

    @Test(arguments: blocked) func isBlocked(_ host: String) { #expect(LocalAddress.isLocal(host: host)) }
    @Test(arguments: allowed) func isAllowed(_ host: String) { #expect(!LocalAddress.isLocal(host: host)) }

    @Test(arguments: ["http://127.0.0.1:3000/", "https://localhost/", "http://localhost:8766/", "http://[::1]:8765/",
                      "http://127.0.0.1:8765/", "https://localhost:8765/", "http://printer.local/"])
    func linksToThisMacAreCancelled(_ s: String) {
        #expect(URLPolicy.decide(url: URL(string: s), shouldPerformDownload: false) == .cancel)
    }

    @Test func onlyTheTestPageIsAllowedInDebug() {
        #expect(URLPolicy.decide(url: URL(string: "http://localhost:8765/?x"), shouldPerformDownload: false) == .allow)
    }

    @Test @MainActor func webKitAcceptsTheBlockList() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gus-rules-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try #require(WKContentRuleListStore(url: dir))
        let list = try await store.compileContentRuleList(forIdentifier: "t",
                                                          encodedContentRuleList: LocalAddress.contentRules)
        #expect(list != nil)
    }

    /// WebKit normalises addresses before it checks the rules, so these are the forms it sees.
    @Test(arguments: [
        ("http://127.0.0.1/", true), ("https://127.9.9.9:3000/a", true), ("ws://localhost:3000/", true),
        ("http://user:pw@localhost/", true), ("http://a.localhost:1/", true), ("http://localhost./", true),
        ("http://0.0.0.0:80/", true), ("http://[::1]:3000/", true), ("http://[::]/", true),
        ("http://[::ffff:7f00:1]/", true), ("http://printer.local/", true), ("http://printer.local.:631/", true),
        ("https://example.com/", false), ("https://localhost.example.com/", false),
        ("https://example.com/?u=http://localhost/", false), ("https://example.com/a@localhost/", false),
        ("https://notlocal.com/", false), ("https://127.example.com/", false), ("http://192.168.1.1/", false),
    ])
    func blockListMatches(_ url: String, _ expected: Bool) throws {
        let hit = try LocalAddress.blockedPatterns.contains {
            try Regex($0).firstMatch(in: url) != nil
        }
        #expect(hit == expected)
    }
}
