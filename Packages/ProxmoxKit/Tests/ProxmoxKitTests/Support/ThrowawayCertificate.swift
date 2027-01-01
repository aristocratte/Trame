import Foundation
import Security

/// A certificate made by the system's openssl. It never enters a keychain.
struct ThrowawayCertificate {
    let identity: sec_identity_t
    let der: Data
    /// SHA-256, as openssl prints it: `F6:4B:…`
    let fingerprint: String

    enum Failure: Error {
        case openssl(String)
        case importing(OSStatus)
    }

    /// Self-signed, or signed by an authority that can only be found at `issuerURL`.
    init(commonName: String, issuerURL: String? = nil) throws {
        let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }

        if let issuerURL {
            try Self.openssl("req -x509 -newkey rsa:2048 -nodes -keyout authority.key -out authority.pem -days 2 -subj /CN=Authority", in: directory)
            try Self.openssl("req -newkey rsa:2048 -nodes -keyout key.pem -out request.pem -subj /CN=\(commonName)", in: directory)
            try Data("authorityInfoAccess=caIssuers;URI:\(issuerURL)\n".utf8).write(to: directory.appending(component: "extensions"))
            try Self.openssl(
                "x509 -req -in request.pem -CA authority.pem -CAkey authority.key -CAcreateserial -extfile extensions -days 2 -out certificate.pem",
                in: directory
            )
        } else {
            try Self.openssl("req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out certificate.pem -days 2 -subj /CN=\(commonName)", in: directory)
        }
        try Self.openssl("pkcs12 -export -inkey key.pem -in certificate.pem -out identity.p12 -passout pass:test", in: directory)
        try Self.openssl("x509 -in certificate.pem -outform der -out certificate.der", in: directory)
        der = try Data(contentsOf: directory.appending(component: "certificate.der"))
        // `SHA256 Fingerprint=F6:4B:…`
        let printed = try Self.openssl("x509 -in certificate.pem -noout -fingerprint -sha256", in: directory)
        fingerprint = printed.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "=").last ?? ""

        let options = [kSecImportExportPassphrase: "test", kSecImportToMemoryOnly: true] as [CFString: Any]
        var items: CFArray?
        let status = SecPKCS12Import(try Data(contentsOf: directory.appending(component: "identity.p12")) as CFData, options as CFDictionary, &items)
        guard status == errSecSuccess,
              let item = (items as? [[CFString: Any]])?.first?[kSecImportItemIdentity],
              CFGetTypeID(item as CFTypeRef) == SecIdentityGetTypeID(),
              let identity = sec_identity_create(item as! SecIdentity)
        else { throw Failure.importing(status) }
        self.identity = identity
    }

    @discardableResult
    private static func openssl(_ arguments: String, in directory: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/openssl")
        process.arguments = arguments.components(separatedBy: " ")
        process.currentDirectoryURL = directory
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let printed = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure.openssl(arguments) }
        return String(decoding: printed, as: UTF8.self)
    }
}
