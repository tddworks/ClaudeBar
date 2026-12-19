import Foundation
import Testing
@testable import Alerting

/// The Lark (Feishu) custom bot's signature: `timestamp + "\n" + secret` is
/// the HMAC-SHA256 key over an empty message, Base64-encoded — the timestamp
/// in seconds, within an hour of the send.
@Suite
struct LarkSignTests {
    @Test func `should sign an empty message with the timestamp, a newline and the secret as the key`() {
        let signed = LarkSign.sign(secret: "demo-secret", at: Date(timeIntervalSince1970: 1_792_662_060))

        #expect(signed.timestamp == "1792662060")
        #expect(signed.sign == "sddTP6H17rT4KXJEeIfzM7eM7wp+fwVcxTltti77+bo=")
    }

    @Test func `should sign another secret and timestamp differently`() {
        let signed = LarkSign.sign(secret: "demo", at: Date(timeIntervalSince1970: 1_599_360_473))

        #expect(signed.timestamp == "1599360473")
        #expect(signed.sign == "l1N0gAcBjdwBvGm1xMjOF0XSyaLRpR7tuO5dHfhAYc8=")
    }
}
