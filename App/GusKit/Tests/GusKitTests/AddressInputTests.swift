import Foundation
import Testing
@testable import GusKit

@Suite("Address bar")
struct AddressInputTests {
    @Test func emptyTextGoesNowhere() {
        #expect(AddressInput.destination(for: "   ") == nil)
    }

    @Test func fullWebAddressIsKept() {
        #expect(AddressInput.destination(for: "http://example.com/a")?.absoluteString == "http://example.com/a")
    }

    @Test func bareDomainGetsHTTPS() {
        #expect(AddressInput.destination(for: " example.com/path ")?.absoluteString == "https://example.com/path")
    }

    @Test func hostWithPortGetsAWebAddress() {
        #expect(AddressInput.destination(for: "example.com:8080/a")?.absoluteString == "https://example.com:8080/a")
    }

    @Test func localhostWithPortUsesPlainHTTP() {
        #expect(AddressInput.destination(for: "localhost:8765")?.absoluteString == "http://localhost:8765")
        #expect(AddressInput.destination(for: "127.0.0.1:8765/x")?.absoluteString == "http://127.0.0.1:8765/x")
    }

    @Test func schemeWithDigitsIsNotAPort() {
        // "facetime:5551234" must never be read as host "facetime" on port 5551234... it becomes a search.
        #expect(AddressInput.destination(for: "facetime:5551234")?.host == AddressInput.searchHost)
    }

    @Test func wordsBecomeASearch() {
        let url = AddressInput.destination(for: "cats and dogs")
        #expect(url?.host == AddressInput.searchHost)
        #expect(url?.absoluteString.contains("q=cats%20and%20dogs") == true)
    }

    @Test(arguments: ["mailto:a@example.com", "file:///etc/hosts", "facetime:someone"])
    func otherSchemesBecomeASearchNotALaunch(_ s: String) {
        let url = AddressInput.destination(for: s)
        #expect(url?.scheme == "https")
        #expect(url?.host == AddressInput.searchHost)
    }

    @Test func everyDestinationPassesTheURLPolicy() {
        for s in ["example.com", "cats", "mailto:x@y.z", "https://a.b", "file:///x", "1.2.3.4"] {
            let url = AddressInput.destination(for: s)
            #expect(URLPolicy.decide(url: url, shouldPerformDownload: false) == .allow, "\(s)")
        }
    }
}
