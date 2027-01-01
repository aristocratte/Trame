import ProxmoxKit
import SwiftUI

/// Opens what sets up a storage: another one, or one that is there.
struct AddStorageAction {
    private let open: (StorageDefinition.ID?) -> Void

    init(_ open: @escaping (StorageDefinition.ID?) -> Void) { self.open = open }

    func callAsFunction(_ storage: StorageDefinition.ID? = nil) { open(storage) }
}

extension EnvironmentValues {
    /// `nil` where nothing can add one: nobody is then invited to.
    @Entry var addStorage: AddStorageAction?
}
