/// Asked for when Proxmox keeps something for root and his password, with what it said. What comes back serves for that call alone.
///
/// `nil` when nobody lets root in: the refusal then stands.
public typealias RootPass = @Sendable (_ refusal: String) async -> SignIn.Session?
