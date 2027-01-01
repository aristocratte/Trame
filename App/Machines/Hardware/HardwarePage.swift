import ProxmoxKit
import SwiftUI

/// What the machine is made of.
struct HardwarePage: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile

    var body: some View {
        ReadingView(reading: file.setup) { _ in
            ProcessorBlock(session: session, snapshot: snapshot, machine: machine, file: file)
            MemoryBlock(session: session, snapshot: snapshot, machine: machine, file: file)
            DrivesBlock(session: session, snapshot: snapshot, machine: machine, file: file)
            CardsBlock(session: session, machine: machine, file: file)
            if machine.kind == .virtualMachine {
                DisplayBlock(file: file)
                FirmwareBlock(session: session, machine: machine, file: file)
            }
            DevicesBlock(session: session, machine: machine, file: file)
        }
    }
}
