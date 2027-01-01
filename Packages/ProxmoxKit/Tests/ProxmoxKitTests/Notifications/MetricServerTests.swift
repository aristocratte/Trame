import Testing
@testable import ProxmoxKit

struct MetricServerTests {
    @Test func `each is read whole, one of a later version too`() async throws {
        let server = try StubServer([
            "GET /cluster/metrics/server": [.data(#"[{"id":"maison","type":"influxdb","server":"influx.example.com","port":8086,"disable":0},{"id":"cave","type":"opentelemetry"}]"#)],
            "GET /cluster/metrics/server/maison": [.data(#"{"type":"influxdb","server":"influx.example.com","port":"8086","influxdbproto":"https","bucket":"serveur","organization":"maison","verify-certificate":0,"digest":"abc"}"#)],
            "GET /cluster/metrics/server/cave": [.data(#"{"type":"opentelemetry","server":"otel.example.com","port":4318,"disable":1}"#)],
            "PUT /cluster/metrics/server/maison": [.data("null")],
        ])
        let servers = try await server.client.metricServers()
        guard case .influx(var influx) = servers[0].kind else { Issue.record("not InfluxDB"); return }
        #expect(influx.transport == .https && influx.bucket == "serveur" && !influx.checksCertificate && servers[1].type == "opentelemetry" && !servers[1].isOn)
        (influx.checksCertificate, influx.bucket, influx.transport) = (true, "", .udp)
        var new = servers[0]
        (new.kind, new.port) = (.influx(influx), 8089)
        try await server.client.change(servers[0], to: new, token: "")
        // All at once here, with commas.
        #expect(server.requests.last?.body == "influxdbproto=udp&delete=bucket%2Ctoken%2Cverify-certificate&server=influx.example.com&port=8089")
    }

    @Test func `a new one says what it is, and its token once`() async throws {
        let server = try StubServer("POST /cluster/metrics/server/maison", .data("null"))
        try await server.client.add(MetricServer("maison", server: "influx.example.com", port: 8086, kind: .influx(.init())), token: "s3cret")
        #expect(server.requests.first?.body == "influxdbproto=http&port=8086&server=influx.example.com&token=s3cret&type=influxdb")
    }
}
