import Foundation
import Testing
@testable import GusKit

@Suite("Which links the guest browser follows")
struct URLPolicyTests {
    @Test(arguments: [
        "https://example.com", "http://example.com/a?b=c", "about:blank",
        "blob:https://example.com/1234", "data:text/plain,hi",
    ])
    func webAddressesAreAllowed(_ s: String) {
        #expect(URLPolicy.decide(url: URL(string: s), shouldPerformDownload: false) == .allow)
    }

    @Test(arguments: [
        "mailto:a@example.com", "tel:5551234", "sms:5551234", "facetime:a@example.com",
        "facetime-audio:a@example.com", "file:///etc/hosts", "ftp://example.com",
        "itms-apps://apps.apple.com/app/id1", "macappstore://apps.apple.com",
        "x-apple-reminderkit://x", "zoommtg://zoom.us/join", "slack://open",
        "javascript:alert(1)", "news:comp.lang", "vnc://host", "ssh://host", "smb://host",
        "shortcuts://run-shortcut?name=x", "photos-redirect://", "message://x",
    ])
    func linksToOtherAppsAreCancelled(_ s: String) {
        #expect(URLPolicy.decide(url: URL(string: s), shouldPerformDownload: false) == .cancel)
    }

    @Test func schemeCaseDoesNotMatter() {
        #expect(URLPolicy.decide(url: URL(string: "HTTPS://example.com"), shouldPerformDownload: false) == .allow)
        #expect(URLPolicy.decide(url: URL(string: "MAILTO:a@example.com"), shouldPerformDownload: false) == .cancel)
    }

    @Test func missingURLIsCancelled() {
        #expect(URLPolicy.decide(url: nil, shouldPerformDownload: false) == .cancel)
    }

    @Test func downloadsAreCancelledEvenOverHTTPS() {
        #expect(URLPolicy.decide(url: URL(string: "https://example.com/file.zip"), shouldPerformDownload: true) == .cancel)
    }
}
