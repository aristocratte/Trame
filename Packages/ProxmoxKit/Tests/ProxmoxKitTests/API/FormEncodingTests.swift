import Testing
@testable import ProxmoxKit

struct FormEncodingTests {
    @Test(arguments: [
        ("azAZ09-._~", "azAZ09-._~"),
        ("root@pam!trame", "root%40pam%21trame"),
        ("a+b&c=d e", "a%2Bb%26c%3Dd%20e"),
        ("PVE:!tfa!%7B%22totp%22:6B30::x/y==", "PVE%3A%21tfa%21%257B%2522totp%2522%3A6B30%3A%3Ax%2Fy%3D%3D"),
        ("clé\n", "cl%C3%A9%0A"),
        ("", ""),
    ])
    func `escapes everything but unreserved characters`(text: String, encoded: String) {
        #expect(text.percentEncoded == encoded)
        #expect(encoded.removingPercentEncoding == text)
    }

    @Test func `joins parameters in the order given`() {
        let parameters: Parameters = ["username": "root@pam", "password": "p+w&d", "comment": ""]
        #expect(parameters.formEncoded == "username=root%40pam&password=p%2Bw%26d&comment=")
    }

    @Test func `parameters can be filled in one by one, and nothing is sent for the missing ones`() {
        var parameters: Parameters = ["snapname": "avant-maj", "vmstate": "1"]
        parameters["description"] = "Noyau 6.8"
        parameters["vmstate"] = nil
        parameters["parent"] = nil
        #expect(parameters.formEncoded == "snapname=avant-maj&description=Noyau%206.8")
    }
}
