import ProxmoxKit
import SwiftUI

/// What the machine starts from, tried from top to bottom. Rows are dragged into place and switched on or off.
struct BootDeviceList: View {
    let file: MachineFile
    @State private var held: Held?

    /// The row under the pointer, and the order it would make if it were let go now.
    private struct Held {
        let device: BootSequence.Device.ID
        let origin: Int
        var travel = 0.0
        var sequence: BootSequence
    }

    private static let pitch = 46.0

    var body: some View {
        let sequence = held?.sequence ?? BootSequence(in: file.configuration)
        VStack(spacing: 2) {
            ForEach(Array(sequence.devices.enumerated()), id: \.element.id) { place, device in
                let isHeld = held?.device == device.id
                BootDeviceRow(
                    device: device, face: BootDeviceFace(device.id, in: file.configuration), isHeld: isHeld,
                    canMove: device.isOn && sequence.order.count > 1
                ) { isOn in
                    var changed = sequence
                    changed.turn(device.id, on: isOn)
                    withAnimation(Motion.layout) { write(changed) }
                }
                .frame(height: Self.pitch - 2)
                // Under the pointer, wherever its place in the list is by now.
                .offset(y: isHeld ? (held?.travel ?? 0) - Double(place - (held?.origin ?? place)) * Self.pitch : 0)
                .zIndex(isHeld ? 1 : 0)
                .gesture(drag(device, from: place, in: sequence), isEnabled: device.isOn && sequence.order.count > 1)
                .accessibilityActions {
                    if device.isOn, place > 0 { Button("Essayer plus tôt") { move(device, to: place - 1, in: sequence) } }
                    if device.isOn, place < sequence.order.count - 1 { Button("Essayer plus tard") { move(device, to: place + 1, in: sequence) } }
                }
            }
        }
    }

    private func drag(_ device: BootSequence.Device, from place: Int, in sequence: BootSequence) -> some Gesture {
        // Its own space moves along with the row.
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .onChanged { value in
                var held = held ?? Held(device: device.id, origin: place, sequence: sequence)
                let last = held.sequence.order.count - 1
                held.travel = min(Double(last - held.origin) * Self.pitch, max(-Double(held.origin) * Self.pitch, value.translation.height))
                let target = held.origin + Int((held.travel / Self.pitch).rounded())
                guard held.sequence.order.firstIndex(of: device.id) != target else {
                    self.held = held
                    return
                }
                held.sequence.move(device.id, to: target)
                withAnimation(Motion.state) { self.held = held }
            }
            .onEnded { _ in
                withAnimation(Motion.state) {
                    if let held { write(held.sequence) }
                    held = nil
                }
            }
    }

    private func move(_ device: BootSequence.Device, to place: Int, in sequence: BootSequence) {
        var changed = sequence
        changed.move(device.id, to: place)
        withAnimation(Motion.layout) { write(changed) }
    }

    private func write(_ sequence: BootSequence) { file[.bootDevices] = sequence.order }
}

private struct BootDeviceRow: View {
    let device: BootSequence.Device
    let face: BootDeviceFace
    let isHeld: Bool
    let canMove: Bool
    let turn: (Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: face.symbol, side: 30)
            HStack(spacing: 8) {
                Text(face.title).font(.label).foregroundStyle(device.isOn ? Theme.ink : Theme.secondary)
                Text(face.detail).font(.text).monospacedDigit().foregroundStyle(Theme.secondary).truncationMode(.middle)
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            if canMove {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isHeld ? Theme.ink : Theme.muted)
                    .frame(width: 24, height: 30)
                    .contentShape(.rect)
                    .pointerStyle(isHeld ? .grabActive : .grabIdle)
                    .help("Glisser pour changer l’ordre")
                    .transition(.opacity)
            }
            Switch(title: "Démarrer depuis \(face.title)", isOn: Binding { device.isOn } set: { turn($0) })
        }
        .frame(maxHeight: .infinity)
        .padding(.horizontal, 8)
        .background(isHeld ? Theme.controlHover : .clear, in: .rect(cornerRadius: Radius.control + 2))
        .contentShape(.rect)
        .padding(.horizontal, -8)
    }
}

/// What a device is called in the list.
private struct BootDeviceFace {
    let symbol: String
    let title: String
    let detail: String

    init(_ slot: String, in configuration: Configuration) {
        if let disk = configuration.disk(slot) {
            let isOptical = disk.use == .media
            (symbol, title) = isOptical ? ("opticaldisc", "Lecteur \(slot)") : ("internaldrive", "Disque \(slot)")
            detail = if isOptical {
                disk.volume == "none" ? "Vide" : String(disk.volume.split(separator: "/").last ?? "")
            } else {
                [disk.size.map { Amount.text($0) }, disk.storage.map { "sur \($0)" }].compactMap(\.self).joined(separator: " ")
            }
        } else if slot.hasPrefix("net") {
            (symbol, title, detail) = ("network", "Carte réseau \(slot)", configuration[.bridge(of: slot)])
        } else if slot.hasPrefix("usb") {
            (symbol, title, detail) = ("cable.connector", "USB \(slot)", configuration[.usbDevice(of: slot)])
        } else {
            (symbol, title, detail) = ("memorychip", "PCI \(slot)", configuration[.pciDevice(of: slot)])
        }
    }
}
