import Darwin
import Foundation

/// Addresses that lead back to the owner's Mac (localhost, loopback) or to devices named on their network (.local).
/// Two layers use this: URLPolicy checks pages and frames, and the WebKit block list also covers what a page
/// loads in the background. Neither sees which address a public name points to.
public enum LocalAddress {
    public static func isLocal(host: String) -> Bool {
        var h = host.lowercased()
        if h.hasPrefix("["), h.hasSuffix("]") { h = String(h.dropFirst().dropLast()) }
        if h.hasSuffix(".") { h.removeLast() }
        if ["localhost", "local"].contains(where: { h == $0 || h.hasSuffix("." + $0) }) { return true }

        // inet_aton also reads the short, decimal, octal and hex spellings, such as 127.1.
        var v4 = in_addr()
        if inet_aton(h, &v4) != 0 { return isLocal(v4: UInt32(bigEndian: v4.s_addr)) }

        var v6 = in6_addr()
        guard inet_pton(AF_INET6, h, &v6) == 1 else { return false }
        let b = withUnsafeBytes(of: v6) { Array($0) }
        let v4Part = b[12...].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        let isIPv4Inside = b[..<10].allSatisfy { $0 == 0 }
            && (b[10...11].allSatisfy { $0 == 0 } || b[10...11].allSatisfy { $0 == 0xff })
        return isIPv4Inside && (v4Part == 1 || isLocal(v4: v4Part))
    }

    /// 127.0.0.0/8, and 0.0.0.0, which also reaches this Mac.
    private static func isLocal(v4: UInt32) -> Bool { v4 >> 24 == 127 || v4 == 0 }

    /// WebKit's block list has no "or", so each form gets its own pattern.
    static let blockedPatterns = [
        #"127\.[0-9]+\.[0-9]+\.[0-9]+[:/]"#,
        #"0\.0\.0\.0[:/]"#,
        #"([^/:@]+\.)?localhost\.?[:/]"#,
        #"([^/:@]+\.)?local\.?[:/]"#,
        #"\[::1?\]"#,
        #"\[::(ffff:)?7f[0-9a-f][0-9a-f]:"#,
        #"\[::ffff:0:0\]"#,
    ].map { "^[a-z]+://([^/@]*@)?" + $0 }

    /// The block list in WebKit's content rule format.
    public static var contentRules: String {
        var rules = blockedPatterns.map { rule($0, "block") }
        #if DEBUG
        rules.append(rule("^http://" + testPage + "/", "ignore-previous-rules"))
        #endif
        return String(decoding: try! JSONSerialization.data(withJSONObject: rules), as: UTF8.self)
    }

    private static func rule(_ filter: String, _ action: String) -> [String: [String: String]] {
        ["trigger": ["url-filter": filter], "action": ["type": action]]
    }

    #if DEBUG
    /// The escape test page, the one local address test builds may open. Scripts/check-release.sh proves
    /// Release doesn't contain it.
    static let testPage = "localhost:8765"
    #endif

    static func isTestPage(_ url: URL) -> Bool {
        #if DEBUG
        url.scheme == "http" && "\(url.host ?? ""):\(url.port ?? 80)" == testPage
        #else
        false
        #endif
    }
}
