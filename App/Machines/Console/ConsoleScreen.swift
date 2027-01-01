import AppKit
import ProxmoxKit
import RemoteScreenKit
import SwiftUI
import TerminalKit

/// What the machine shows, or why it shows nothing. It calls the machine by itself, and takes the keyboard once it is there.
struct ConsoleScreen: View {
    let desk: ConsoleDesk
    @Binding var hasKeyboard: Bool
    /// What leads away from the console. `nil` for what cannot be done from here.
    let errand: (ConsoleNotice.Step) -> ConsoleDeed?

    /// Goes through the sections with the keyboard. To hold on to it here would stop them.
    @State private var isPassingBy = NSApp.currentEvent?.isArrow == true
    /// Gives the keyboard. To know who has it, see `KeyboardWatch`.
    @FocusState private var isWanted: Bool

    var body: some View {
        let (notice, call, isLive) = (desk.notice, desk.call, desk.standing == .live)
        // What was there is still worth reading, under what is said about it.
        let isLeft = !isLive && call?.hasShown == true
        ZStack {
            if let call {
                ConsoleFace(face: call.face)
                    .focused($isWanted)
                    .background { KeyboardWatch(hasKeyboard: $hasKeyboard) }
                    .opacity(isLive ? 1 : isLeft ? 0.35 : 0)
                    .id(ObjectIdentifier(call))
            }
            if let notice {
                ConsoleNoticeView(notice: notice, isAbove: isLeft) { desk.deed(for: $0) ?? errand($0) }
                    .id(notice)
                    .transition(.opacity)
            }
        }
        .animation(Motion.state, value: notice)
        .environment(\.colorScheme, .dark)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: desk.isCallMissing ? desk.way.value?.kind : nil) {
            guard desk.isCallMissing else { return }
            // Whoever goes by does not stay that long.
            guard (try? await Task.sleep(for: .milliseconds(200))) != nil else { return }
            desk.dial()
        }
        .onChange(of: desk.job) { before, now in
            // The list of machines takes a few seconds to say so, and what a machine shows first does not wait.
            if before?.turnsOn == true, now == nil, desk.session.jobs[desk.machine.id] == nil { desk.dial() }
        }
        .onChange(of: desk.call?.stage) { _, stage in
            // It may be the machine that went off.
            if case .ended = stage { Task { await desk.session.refresh() } }
        }
        .task(id: desk.standing == .live) {
            guard desk.standing == .live, !isPassingBy else { return }
            // Once whatever was pressed to get here has let go of it.
            try? await Task.sleep(for: .milliseconds(80))
            isWanted = true
        }
    }
}

/// The terminal or the screen itself.
struct ConsoleFace: View {
    let face: ConsoleCall.Face
    @AppStorage(ConsoleHabit.typeSize) private var typeSize = TerminalLook.usualSize
    @AppStorage(ConsoleHabit.fitsScreen) private var fits = true

    var body: some View {
        switch face {
        case .terminal(let terminal, _):
            TerminalView(terminal, style: TerminalLook.style(size: typeSize))
                .overlay(alignment: .topTrailing) {
                    if terminal.search != nil { TerminalFinder(terminal: terminal).transition(.opacity) }
                }
                .animation(Motion.state, value: terminal.search != nil)
        case .screen(let screen):
            RealSizeFrame(size: fits ? nil : screen.size) { RemoteScreenView(screen) }
        }
    }
}

extension NSEvent {
    fileprivate var isArrow: Bool {
        type == .keyDown && [NSEvent.SpecialKey.upArrow, .downArrow, .leftArrow, .rightArrow].contains(specialKey)
    }
}
