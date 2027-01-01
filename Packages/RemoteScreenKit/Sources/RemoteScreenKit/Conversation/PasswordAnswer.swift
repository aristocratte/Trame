import CommonCrypto

/// Proves that the password is known without saying it: VNC has the 16 bytes it sends encrypted with it.
///
/// DES is all that VNC knows. Eight characters count, and each is read from its lightest bit, unlike anywhere else.
func passwordAnswer(_ password: String, to challenge: [UInt8]) -> [UInt8] {
    let letters = Array(password.utf8.prefix(kCCKeySizeDES))
    let key = (letters + Array(repeating: 0, count: kCCKeySizeDES - letters.count)).map(\.mirrored)
    var answer = [UInt8](repeating: 0, count: challenge.count)
    var written = 0
    let status = CCCrypt(
        CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmDES), CCOptions(kCCOptionECBMode), key, key.count, nil,
        challenge, challenge.count, &answer, answer.count, &written
    )
    // Only sizes can make it fail, and they are fixed here.
    precondition(status == kCCSuccess && written == challenge.count)
    return answer
}

extension UInt8 {
    /// The same bits from the other end: 1 becomes 128.
    fileprivate var mirrored: UInt8 { (0..<8).reduce(0) { $0 << 1 | (self >> $1 & 1) } }
}
