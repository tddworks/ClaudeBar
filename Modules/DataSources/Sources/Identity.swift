/// WHO A LOGIN IS: a person in an organization, because a vendor gives one
/// person a separate plan, with its own limits, in each (#722). What it is
/// called, an email or an organization's name, can change without it becoming
/// another login, so neither is here (CANONICAL §5).
public struct Identity: Sendable, Equatable, Codable {
    /// The vendor's id for the person: an email, an account id.
    public let person: String
    /// The vendor's id for the organization. `nil` where `person` already
    /// names it, or for a login saved before it was kept.
    public let organization: String?

    public init(person: String, organization: String? = nil) {
        self.person = person
        self.organization = organization
    }

    /// The same login: the same person in the same organization. Where either
    /// doesn't name its organization, the person alone decides.
    public func isSame(as other: Identity) -> Bool {
        guard person == other.person else { return false }
        guard let organization, let others = other.organization else { return true }
        return organization == others
    }
}
