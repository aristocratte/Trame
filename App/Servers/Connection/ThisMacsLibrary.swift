import Foundation

extension ServerLibrary {
    /// The one of the app: the servers of this Mac. Until there is one, the way in, and the recorded copy behind it.
    ///
    /// Tests run inside the app. They must not open the servers of whoever runs them, so they start from an empty list.
    static func ofThisMac() -> ServerLibrary {
        let isTested = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        return library(copy: Copy(sessions: [ServerSession(name: "aris", link: RecordedLink())], address: "proxmox-maison"), shelf: isTested ? .nowhere : .standard)
    }

    /// For a picture or a trial: these are on show at once, and what is added is forgotten with them.
    static func keepingNothing(_ sessions: [ServerSession]) -> ServerLibrary {
        library(copy: Copy(sessions: sessions), isVisitingCopy: true, shelf: .nowhere)
    }

    private static func library(copy: Copy, isVisitingCopy: Bool = false, shelf: ServerShelf) -> ServerLibrary {
        ServerLibrary(copy: copy, isVisitingCopy: isVisitingCopy, shelf: shelf, vault: LoginKeychain(), door: ProxmoxDoor(mac: .current))
    }
}

nonisolated extension ServerShelf {
    /// A list that nobody will find again.
    fileprivate static var nowhere: ServerShelf { ServerShelf(file: .temporaryDirectory.appending(path: "\(UUID().uuidString).json")) }
}
