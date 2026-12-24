import DataSources
import Foundation
import Quotas
import Testing

/// A place in the answer can say it has no limit while still sending a
/// percentage (Codex's `"limit": "unlimited"`, with 100% left): that is no
/// quota, not a full one.
@Suite
struct QuotaUnlessTests {
    private func usage(_ body: String) throws -> UsageSnapshot {
        let definition = try JSONDecoder().decode(DataSourceDefinition.self, from: Data("""
        { "kind": "api", "fetch": { "http": { "url": "https://example.com" } }, "mapping": { "json": { "quotas": [
          { "kind": "time", "name": "Monthly", "at": "$.member", "leftPercent": "left",
            "unless": { "path": "limit", "equals": "unlimited" } }
        ] } } }
        """.utf8))
        return try DataSources.make(definition, providerId: "codex").read(Response(status: 200, body: Data(body.utf8)))
    }

    @Test
    func `should show no quota when the answer says there is no limit`() throws {
        #expect(try usage(#"{"member":{"limit":"unlimited","left":100}}"#).quotas.isEmpty)
    }

    @Test
    func `should show the quota when the answer says how much the limit is`() throws {
        #expect(try usage(#"{"member":{"limit":"1000","left":75}}"#).quotas.map(\.percentRemaining) == [75])
    }
}
