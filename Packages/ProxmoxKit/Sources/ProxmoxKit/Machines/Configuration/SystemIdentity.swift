import Foundation

/// What a virtual machine says about itself to the system inside, like the label under a computer. Empty: nothing.
public struct SystemIdentity: Hashable, Sendable {
    /// `5f0c2d1e-7a3b-4c6d-9e8f-0a1b2c3d4e5f`
    public var uuid: String
    public var manufacturer: String
    public var product: String
    public var version: String
    public var serial: String
    public var sku: String
    public var family: String

    public init(
        uuid: String = "", manufacturer: String = "", product: String = "", version: String = "", serial: String = "", sku: String = "", family: String = ""
    ) {
        self.uuid = uuid
        self.manufacturer = manufacturer
        self.product = product
        self.version = version
        self.serial = serial
        self.sku = sku
        self.family = family
    }
}

extension Setting where Value == SystemIdentity {
    /// Proxmox takes 512 characters at most, once encoded.
    public static var systemIdentity: Setting {
        Setting(
            id: "smbios1", option: "smbios1", fallback: SystemIdentity(),
            read: { SystemIdentity(Fields($0["smbios1"] ?? "")) },
            write: { identity, configuration in
                configuration.edit("smbios1") { fields, found in
                    if identity == SystemIdentity(found) { fields = found } else { identity.write(to: &fields) }
                }
            }
        )
    }
}

extension SystemIdentity {
    private static let texts: [(name: String, value: WritableKeyPath<SystemIdentity, String> & Sendable)] = [
        ("manufacturer", \.manufacturer), ("product", \.product), ("version", \.version), ("serial", \.serial), ("sku", \.sku), ("family", \.family),
    ]

    fileprivate init(_ fields: Fields) {
        self.init(uuid: fields["uuid"] ?? "")
        let isEncoded = fields["base64"].flatMap(Spelling<Bool>.flag.read) ?? false
        for (name, value) in Self.texts {
            guard let text = fields[name] else { continue }
            self[keyPath: value] = isEncoded ? Data(base64Encoded: text).map { String(decoding: $0, as: UTF8.self) } ?? text : text
        }
    }

    /// Encoded like the web interface of Proxmox does: the option itself takes nothing but letters and digits.
    fileprivate func write(to fields: inout Fields) {
        fields["uuid"] = uuid.isEmpty ? nil : uuid
        // Said last, as Proxmox does, and only when there is something to decode.
        fields["base64"] = nil
        for (name, value) in Self.texts {
            let text = self[keyPath: value]
            fields[name] = text.isEmpty ? nil : Data(text.utf8).base64EncodedString()
        }
        if Self.texts.contains(where: { fields[$0.name] != nil }) { fields["base64"] = "1" }
    }
}
