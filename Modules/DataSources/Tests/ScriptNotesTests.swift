import Foundation
import Quotas
import Testing
@testable import DataSources

/// Mapping scripts can return ungrouped notes with a label and unit (metric cards
/// without a quota limit) as well as grouped notes under a section.
@Suite
struct ScriptNotesTests {
    private func read(_ script: String) throws -> UsageSnapshot {
        let mapper = ScriptMapper(file: "s.js", source: script, engine: QuickJSEngine(),
                                  zone: Zones.seoul, now: { Date() })
        return try mapper.read(Response(text: "{}"), facts: MappingFacts(), providerId: "acme")
    }

    @Test func `should show a script's ungrouped note as a metric card with its label and unit`() throws {
        let snapshot = try read("""
        function read() {
            return {quotas: [], notes: [{label: 'Monthly', text: '3,293', unit: 'AI credits used'}]};
        }
        """)
        #expect(snapshot.quotas.isEmpty)
        #expect(snapshot.extensionMetrics == [ExtensionMetric(label: "Monthly", value: "3,293", unit: "AI credits used")])
        #expect(!snapshot.hasNoQuotaData)
    }

    @Test func `should say on the note's own card when its count starts over`() throws {
        let snapshot = try read("""
        function read() {
            return {notes: [{label: 'Monthly', text: '3,293', unit: 'AI credits used', resetsAt: 1798761600}]};
        }
        """)
        #expect(snapshot.extensionMetrics == [
            ExtensionMetric(label: "Monthly", value: "3,293", unit: "AI credits used",
                            resetsAt: Date(timeIntervalSince1970: 1_798_761_600)),
        ])
    }

    @Test func `should keep a grouped note under its section with no unit when none is named`() throws {
        let snapshot = try read("""
        function read() {
            return {quotas: [], notes: [{group: 'Work', text: 'No usage reported'}]};
        }
        """)
        #expect(snapshot.extensionMetrics == [ExtensionMetric(label: "Work", value: "No usage reported", unit: "", group: "Work")])
    }

    @Test func `should fall back to the group name when a grouped note has an empty label`() throws {
        let snapshot = try read("""
        function read() {
            return {quotas: [], notes: [{group: 'Work', label: '', text: 'No usage reported'}]};
        }
        """)
        #expect(snapshot.extensionMetrics == [ExtensionMetric(label: "Work", value: "No usage reported", unit: "", group: "Work")])
    }

    @Test func `should reject a script note that names neither a label nor a group`() throws {
        #expect(throws: UsageError.self) {
            try read("""
            function read() {
                return {quotas: [], notes: [{text: 'orphan'}]};
            }
            """)
        }
    }
}
