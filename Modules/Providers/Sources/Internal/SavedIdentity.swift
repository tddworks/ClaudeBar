import DataSources

/// An added login's identity as `settings.json` keeps it, among the login's
/// values — the one place that knows those names.
extension Identity {
    static let savedPerson = "accountId"
    private static let savedOrganization = "organizationId"

    /// `nil` when the values say no one: a login added by its key.
    init?(savedIn values: [String: String]) {
        guard let person = values[Self.savedPerson] else { return nil }
        self.init(person: person, organization: values[Self.savedOrganization])
    }

    var savedValues: [String: String] {
        var values = [Self.savedPerson: person]
        values[Self.savedOrganization] = organization
        return values
    }
}
