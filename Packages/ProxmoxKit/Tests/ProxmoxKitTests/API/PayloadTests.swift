import Foundation
import Testing
@testable import ProxmoxKit

struct PayloadTests {
    private let loose = Result {
        try Payload(data: #"""
        {"text":"web","numericText":110,"integer":3,"quoted":"10240","float":2.0,"average":1024.6,"exponent":"1e3",
         "large":9223372036854775807,"yes":1,"no":"0","true":true,"two":2,"empty":"","none":null,"list":[1,"2"],"when":1798387980}
        """#, path: "/loose")
    }

    @Test func `reads numbers, texts and flags however they are typed`() throws {
        let loose = try loose.get()
        #expect(try loose["text"].decode() == "web")
        #expect(try loose["numericText"].decode() == "110")
        #expect(try loose["integer"].decode() == 3)
        #expect(try loose["quoted"].decode() == Int64(10_240))
        #expect(try loose["float"].decode() == 2)
        #expect(try loose["average"].decode() == Int64(1025))
        #expect(try loose["exponent"].decode() == 1000)
        #expect(try loose["large"].decode() == Int64.max)
        #expect(try loose["quoted"].decode() == 10_240.0)
        #expect(try loose["yes"].decode() == true)
        #expect(try loose["no"].decode() == false)
        #expect(try loose["true"].decode() == true)
        #expect(try loose["when"].decode() == Date(timeIntervalSince1970: 1_798_387_980))
        #expect(try loose["integer"].decode() == Duration.seconds(3))
        #expect(try loose["list"].elements().map { try $0.decode() as Int } == [1, 2])
    }

    @Test(arguments: ["empty", "none", "unheard-of"])
    func `treats empty, null and missing alike`(key: String) throws {
        let field = try loose.get()[key]
        #expect(try field.decodeIfPresent() as Int? == nil)
        #expect(throws: ProxmoxError.unexpectedResponse("/loose.\(key): missing")) { try field.decode() as Int }
    }

    @Test func `says where an unusable value is and what it is`() throws {
        let loose = try loose.get()
        #expect(throws: ProxmoxError.unexpectedResponse(#"/loose.text: expected a whole number, found "web""#)) {
            try loose["text"].decodeIfPresent() as Int?
        }
        #expect(throws: ProxmoxError.unexpectedResponse("/loose.two: expected 0 or 1, found 2")) { try loose["two"].decode() as Bool }
        #expect(throws: ProxmoxError.unexpectedResponse("/loose.list: expected text, found a list")) { try loose["list"].decode() as String }
        #expect(throws: ProxmoxError.unexpectedResponse("/loose.integer: expected a list, found 3")) { try loose["integer"].elements() }
        #expect(throws: ProxmoxError.unexpectedResponse("/loose.list[0].name: missing")) {
            try loose["list"].elements()[0]["name"].decode() as String
        }
    }

    @Test(arguments: ["nan", "inf", "1e400", "99999999999999999999999"])
    func `refuses numbers that would not survive`(text: String) throws {
        let value = try Payload(data: "\"\(text)\"")
        #expect(throws: ProxmoxError.self) { try value.decode() as Int64 }
    }

    @Test func `a journal may only say what it found, but it has to be one`() async throws {
        let server = try StubServer(["GET /nodes/pve/journal": [.http(200, #"{"data":["a","b"]}"#), .http(200, #"{"ok":true}"#)]])
        #expect(try await server.client.api.printout(["nodes", "pve", "journal"]).elements().count == 2)
        await #expect(throws: ProxmoxError.notProxmox) { try await server.client.api.printout(["nodes", "pve", "journal"]) }
    }
}
