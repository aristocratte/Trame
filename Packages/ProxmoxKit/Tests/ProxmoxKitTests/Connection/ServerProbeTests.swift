import Foundation
import Testing
@testable import ProxmoxKit

struct ServerProbeTests {
    @Test func `built-in realms come first, and a realm without a comment shows its name`() throws {
        let domains = try Payload(data: #"""
        [{"realm":"zitadel","type":"openid"},
         {"realm":"pve","type":"pve","comment":"Proxmox VE authentication server"},
         {"realm":"Annuaire","type":"ldap","comment":""},
         {"realm":"pam","type":"pam","comment":"Linux PAM standard authentication"}]
        """#)
        let realms = try ServerProbe.realms(in: domains)
        #expect(realms.map(\.id) == ["pam", "pve", "Annuaire", "zitadel"])
        #expect(realms.map(\.title) == ["Linux PAM standard authentication", "Proxmox VE authentication server", "Annuaire", "zitadel"])
    }
}
