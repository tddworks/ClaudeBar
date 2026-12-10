import DataSources
import Testing

/// Who a login is: a person in an organization, because a vendor gives one
/// person separate limits in each (#722).
@Suite
struct IdentityTests {
    private let miaAtAcme = Identity(person: "mia@acme.com", organization: "acme")

    @Test
    func `should be the same login only for the same person in the same organization`() {
        #expect(miaAtAcme.isSame(as: Identity(person: "mia@acme.com", organization: "acme")))
        #expect(!miaAtAcme.isSame(as: Identity(person: "mia@acme.com", organization: "home")))
        #expect(!miaAtAcme.isSame(as: Identity(person: "sam@acme.com", organization: "acme")))
    }

    @Test
    func `should go by the person alone when either login doesn't name its organization`() {
        let mia = Identity(person: "mia@acme.com")

        #expect(miaAtAcme.isSame(as: mia))
        #expect(mia.isSame(as: miaAtAcme))
        #expect(!mia.isSame(as: Identity(person: "sam@acme.com")))
    }
}
