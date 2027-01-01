import CryptoKit

/// A password the way Linux keeps one, which nobody can read back: `$6$k8Zr.w/Q2mXa$…`
///
/// SHA-512 five thousand times over. What is mixed with what is laid down in https://www.akkadia.org/drepper/SHA-crypt.txt
struct EncryptedPassword {
    let text: String

    init(_ password: String, salt: String = Self.newSalt()) {
        let (password, salt) = (Array(password.utf8), Array(salt.utf8))
        let mixture = Self.digest([password, salt, password])

        var parts = [password, salt, Self.fill(password.count, with: mixture)]
        var length = password.count
        while length > 0 {
            parts.append(length % 2 == 1 ? mixture : password)
            length /= 2
        }
        var result = Self.digest(parts)

        let longPassword = Self.fill(password.count, with: Self.digest(Array(repeating: password, count: password.count)))
        let longSalt = Self.fill(salt.count, with: Self.digest(Array(repeating: salt, count: 16 + Int(result[0]))))
        for round in 0..<5000 {
            let isOdd = round % 2 == 1
            result = Self.digest([
                isOdd ? longPassword : result, round % 3 == 0 ? [] : longSalt, round % 7 == 0 ? [] : longPassword, isOdd ? result : longPassword,
            ])
        }
        text = "$6$\(String(decoding: salt, as: UTF8.self))$\(Self.spelled(result))"
    }

    private static func digest(_ parts: [[UInt8]]) -> [UInt8] {
        var hash = SHA512()
        for part in parts { hash.update(data: part) }
        return Array(hash.finalize())
    }

    /// The same bytes again and again.
    private static func fill(_ count: Int, with bytes: [UInt8]) -> [UInt8] { (0..<count).map { bytes[$0 % bytes.count] } }

    private static let alphabet = Array("./0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")

    /// Three bytes make four letters. They are taken from each third in turn, and the last byte is alone.
    private static func spelled(_ result: [UInt8]) -> String {
        func letters(_ count: Int, _ bytes: [UInt8]) -> String {
            let bits = bytes.reduce(0) { $0 << 8 | Int($1) }
            return String((0..<count).map { alphabet[bits >> (6 * $0) & 63] })
        }
        return (0..<21).map { place in letters(4, (0..<3).map { result[place + 21 * ((place + $0) % 3)] }) }.joined() + letters(2, [result[63]])
    }

    private static func newSalt() -> String { String((0..<16).map { _ in alphabet[.random(in: alphabet.indices)] }) }
}
