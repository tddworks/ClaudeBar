import Foundation
import CryptoKit

/// The Lark (Feishu) custom bot's signature: `timestamp + "\n" + secret` is
/// the HMAC-SHA256 key, the message empty, the digest Base64-encoded — the
/// timestamp in seconds, within an hour of the send
/// ([the bot guide](https://open.feishu.cn/document/client-docs/bot-v3/add-custom-bot)).
public enum LarkSign {
    /// The timestamp the signature is cut for, and the signature itself.
    public static func sign(secret: String, at date: Date) -> (timestamp: String, sign: String) {
        let timestamp = String(Int(date.timeIntervalSince1970))
        let key = SymmetricKey(data: Data("\(timestamp)\n\(secret)".utf8))
        let digest = HMAC<SHA256>.authenticationCode(for: Data(), using: key)
        return (timestamp, Data(digest).base64EncodedString())
    }
}
