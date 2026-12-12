import Foundation

/// opencode's own database as a test writes it: the places it keeps
/// messages in, each with its own columns and JSON, as opencode's migrations
/// make them — `message` (opencode 1) and `session_message` (opencode 2). An
/// install upgraded from 1 keeps both (#566).
enum OpenCodeStore {
    /// A table opencode keeps messages in.
    enum Place: String, Sendable, CaseIterable {
        case message
        case sessionMessage = "session_message"
    }

    /// A message as opencode writes it in `place`. A `nil` time or cost
    /// leaves the field out, as a message without it is.
    struct Message: Sendable {
        var id: String
        var at: Int64?
        var provider: String
        var role = "assistant"
        var input = 0
        var output = 0
        /// The model's reasoning output, which opencode counts apart from
        /// `output` — the two are added.
        var reasoning = 0
        var cacheRead = 0
        var cacheWrite = 0
        var cost: Double? = 0
        var place: Place = .sessionMessage
    }

    /// A login as opencode 2 keeps it: one row of `credential`, `active` the
    /// one it uses for its integration.
    struct Login: Sendable {
        var integration: String
        var value: String
        var active = true
        var at: Int64 = 1

        static func key(_ key: String, for integration: String, active: Bool = true, at: Int64 = 1) -> Login {
            Login(integration: integration, value: #"{"type":"key","key":"\#(key)"}"#, active: active, at: at)
        }

        /// The account sign-in, with the workspace it chose. `expires` is in
        /// epoch milliseconds, 0 for one that states no end.
        static func signIn(_ token: String, workspace: String = "wrk_1", expires: Int64 = 0,
                           server: String = "https://opencode.ai/console") -> Login {
            Login(integration: "opencode", value: #"{"type":"oauth","methodID":"device","refresh":"renewal","access":"\#(token)","expires":\#(expires),"metadata":{"server":"\#(server)","orgID":"\#(workspace)"}}"#)
        }
    }

    /// The SQL that adds opencode 2's `credential` table, holding `logins`.
    static func sql(logins: [Login]) -> String {
        "CREATE TABLE credential(id TEXT PRIMARY KEY, integration_id TEXT, label TEXT NOT NULL, value TEXT NOT NULL, connector_id TEXT, method_id TEXT, active INTEGER, time_created INTEGER NOT NULL, time_updated INTEGER NOT NULL);"
            + logins.enumerated().map { index, login in
                "INSERT INTO credential VALUES ('cred_\(index)', '\(login.integration)', 'default', '\(login.value)', NULL, NULL, \(login.active ? 1 : 0), \(login.at), \(login.at));"
            }.joined()
    }

    /// The SQL that makes a store holding `places` and `messages`.
    static func sql(places: Set<Place>, _ messages: [Message]) -> String {
        var sql = ""
        if places.contains(.message) {
            sql += "CREATE TABLE message(id TEXT PRIMARY KEY, session_id TEXT NOT NULL, time_created INTEGER NOT NULL, time_updated INTEGER NOT NULL, data TEXT NOT NULL);"
        }
        if places.contains(.sessionMessage) {
            sql += "CREATE TABLE session_v2(id TEXT PRIMARY KEY);"
            sql += "CREATE TABLE session_message(id TEXT PRIMARY KEY, session_id TEXT NOT NULL, type TEXT NOT NULL, seq INTEGER NOT NULL, time_created INTEGER NOT NULL, time_updated INTEGER NOT NULL, data TEXT NOT NULL);"
        }
        for (seq, message) in messages.enumerated() {
            let created = message.at ?? 0
            switch message.place {
            case .message:
                sql += "INSERT INTO message VALUES ('\(message.id)', 'ses_1', \(created), \(created), '\(data(message))');"
            case .sessionMessage:
                sql += "INSERT INTO session_message VALUES ('\(message.id)', 'ses_1', '\(message.role)', \(seq), \(created), \(created), '\(data(message))');"
            }
        }
        return sql
    }

    /// Makes the store at `url`; `logins` is `nil` for one opencode 1 wrote,
    /// which has no table for them.
    static func make(at url: URL, places: Set<Place>, _ messages: [Message], logins: [Login]? = nil) throws {
        try SQLiteFiles.make(at: url, sql(places: places, messages) + (logins.map(sql(logins:)) ?? ""))
    }

    /// `data` as the place writes it: 1 with the provider and role at the
    /// top, 2 with the provider inside `model` and the role as the row's type.
    private static func data(_ message: Message) -> String {
        var fields = [#""id":"\#(message.id)""#]
        switch message.place {
        case .message: fields.append(#""providerID":"\#(message.provider)","role":"\#(message.role)""#)
        case .sessionMessage: fields.append(#""model":{"providerID":"\#(message.provider)","id":"claude-x"}"#)
        }
        if let at = message.at { fields.append(#""time":{"created":\#(at)}"#) }
        fields.append(#""tokens":{"input":\#(message.input),"output":\#(message.output),"reasoning":\#(message.reasoning),"cache":{"read":\#(message.cacheRead),"write":\#(message.cacheWrite)}}"#)
        if let cost = message.cost { fields.append(#""cost":\#(cost)"#) }
        return "{" + fields.joined(separator: ",") + "}"
    }
}
