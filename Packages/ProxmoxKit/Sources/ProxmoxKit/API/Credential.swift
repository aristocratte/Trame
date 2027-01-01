import Foundation

/// What proves to Proxmox who is asking.
enum Credential: Sendable {
    case token(APIToken)
    case session(SignIn.Session)

    func sign(_ request: inout URLRequest) {
        switch self {
        case .token(let token):
            request.setValue(token.authorizationHeader, forHTTPHeaderField: "Authorization")
        case .session(let session):
            request.setValue("PVEAuthCookie=\(session.ticket.percentEncoded)", forHTTPHeaderField: "Cookie")
            if request.httpMethod != ProxmoxAPI.Method.get.rawValue {
                request.setValue(session.csrfToken, forHTTPHeaderField: "CSRFPreventionToken")
            }
        }
    }
}
