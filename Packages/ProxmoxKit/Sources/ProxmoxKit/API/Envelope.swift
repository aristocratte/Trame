import Foundation

extension Payload {
    /// What an answer of the `extjs` formatter holds under `data`. `nil` when the answer has another shape.
    init?(answer body: Data, to path: String) throws(ProxmoxError) {
        guard let envelope = try Payload(envelope: body, to: path) else { return nil }
        self.init(path: path, value: envelope["data"].value)
    }

    /// Opens an answer of the `extjs` formatter: `{"success":1,"data":…}`. Throws what `{"success":0,"status":500,"message":…}` says.
    ///
    /// HTTP says 200 in both cases, the real status is inside. `nil` when the answer has another shape.
    init?(envelope body: Data, to path: String) throws(ProxmoxError) {
        guard let json = try? JSONDecoder().decode(JSONValue.self, from: body) else { return nil }
        let envelope = Payload(path: path, value: json)
        guard let succeeded: Bool = try? envelope["success"].decode() else { return nil }
        guard succeeded else { throw ProxmoxError(refusal: envelope) }
        self = envelope
    }

    /// `{"data":…}` and nothing that says whether it went well. `nil` when the answer has another shape.
    init?(bare body: Data, to path: String) {
        guard let json = try? JSONDecoder().decode(JSONValue.self, from: body), !Payload(path: path, value: json)["data"].isAbsent else { return nil }
        self.init(path: path, value: Payload(path: path, value: json)["data"].value)
    }
}

extension ProxmoxError {
    /// Explains an answer to an API call that never went through the formatter.
    init(withoutEnvelope httpStatus: Int) {
        switch httpStatus {
        // A bad token or ticket is refused before the formatter.
        case 401: self = .signInRefused
        // A reverse proxy stands in front, and Proxmox does not answer it.
        case 502...504: self = .unreachable("HTTP \(httpStatus)")
        // Proxmox could not pass the request on to another node of the cluster.
        case 595...599: self = .rejected("The node does not answer (HTTP \(httpStatus)).")
        case 500...: self = .rejected("HTTP \(httpStatus)")
        default: self = .notProxmox
        }
    }

    fileprivate init(refusal envelope: Payload) {
        let details = envelope["errors"].fields.map { parameter, reason in
            "\(parameter): \(String(loose: reason.value) ?? "\(reason.value)")"
        }
        let lines = ([String(loose: envelope["message"].value) ?? ""] + details)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let message = lines.isEmpty ? "Proxmox gave no reason." : lines.joined(separator: "\n")

        // Said with one status or another, and only by its words.
        if message.contains(/(?i)only root(@pam)? (can|may)|only allowed for root@pam|user != root@pam/) {
            self = .rootOnly(message)
            return
        }
        switch Int(loose: envelope["status"].value) {
        case 401: self = .signInRefused
        case 403: self = .forbidden(message)
        default: self = .rejected(message)
        }
    }
}
