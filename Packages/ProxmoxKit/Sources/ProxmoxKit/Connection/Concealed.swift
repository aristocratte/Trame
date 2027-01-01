/// Something that holds a secret. Its description says whose it is and nothing more, so that the secret cannot end up in a log or a message by accident.
///
/// `dump` and a failed test look through a value instead of asking for its description: they get no more.
protocol Concealed: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {}

extension Concealed {
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}

extension APIToken: Concealed {
    public var description: String { id }
}

extension SignIn.Session: Concealed {
    public var description: String { "\(user)" }
}

extension SignIn.CodeChallenge: Concealed {
    public var description: String { "\(user)" }
}
