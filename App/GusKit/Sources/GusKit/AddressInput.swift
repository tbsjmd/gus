import Foundation

public enum AddressInput {
    /// Placeholder search engine for the Phase 1 lock test. The real choice is a Phase 2 decision.
    public static let searchHost = "duckduckgo.com"

    public static func destination(for text: String) -> URL? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if let url = URL(string: t), let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https", url.host != nil {
            return url
        }
        if let m = t.wholeMatch(of: /(localhost|[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+):\d{1,5}(?:\/\S*)?/) {
            let host = String(m.output.1)
            let scheme = (host == "localhost" || host == "127.0.0.1") ? "http" : "https"
            if let url = URL(string: scheme + "://" + t), url.host != nil { return url }
        }
        let looksLikeDomain = !t.contains(where: \.isWhitespace) && t.contains(".") && !t.contains(":")
        if looksLikeDomain, let url = URL(string: "https://" + t), url.host != nil {
            return url
        }
        var c = URLComponents()
        c.scheme = "https"
        c.host = searchHost
        c.path = "/"
        c.queryItems = [URLQueryItem(name: "q", value: t)]
        return c.url
    }
}
