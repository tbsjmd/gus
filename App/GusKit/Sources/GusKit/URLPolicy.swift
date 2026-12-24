import Foundation

public enum NavigationDecision: Equatable, Sendable {
    case allow
    case cancel
}

/// The guest browser only follows web addresses. Anything that would hand off to another app is cancelled.
public enum URLPolicy {
    public static let allowedSchemes: Set<String> = ["http", "https", "about", "blob", "data"]

    public static func decide(url: URL?, shouldPerformDownload: Bool) -> NavigationDecision {
        guard !shouldPerformDownload, let scheme = url?.scheme?.lowercased(),
              allowedSchemes.contains(scheme) else { return .cancel }
        return .allow
    }
}
