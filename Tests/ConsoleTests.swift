import AppKit
import ProxmoxKit
import Synchronization
import Testing
@testable import Trame

struct ConsoleOfferTests {
    private func offer(_ running: [String: String], stored: [String: String]? = nil, wanted: [String: String]? = nil) -> ConsoleOffer {
        let inventory = Inventory(
            running: Configuration(running), stored: Configuration(stored ?? running), wanted: Configuration(wanted ?? stored ?? running)
        )
        return ConsoleOffer(.virtualMachine, inventory)
    }

    @Test func `a container has a terminal, and nothing else`() {
        let nothing = Configuration()
        #expect(ConsoleOffer(.container, Inventory(running: nothing, stored: nothing, wanted: nothing)).ways == [.init(kind: .terminal, gap: nil)])
    }

    @Test func `a virtual machine opens on its screen`() {
        #expect(offer([:]).ways == [.init(kind: .screen, gap: nil), .init(kind: .terminal, gap: .missing(.serialPort))])
        #expect(offer(["serial0": "socket"]).ways == [.init(kind: .screen, gap: nil), .init(kind: .terminal, gap: nil)])
    }

    @Test func `one that is displayed on its serial port opens on its terminal, and says why it has no screen`() {
        let text = ["vga": "serial0", "serial0": "socket"]
        #expect(offer(text).ways == [.init(kind: .terminal, gap: nil), .init(kind: .screen, gap: .missing(.displayOffSerialPort))])
        // Once it has been given one.
        #expect(offer(text, stored: ["serial0": "socket"]).way(.screen).gap == .atNextStart)
        // In a window of its own there is nothing to do about it.
        #expect(offer(text).onlyOpen.ways.map(\.kind) == [.terminal])
        #expect(offer(["vga": "none"]).onlyOpen.ways.count == 2)
    }

    @Test func `only a machine without a tablet keeps the pointer of the Mac`() {
        #expect(!offer([:]).hasRelativePointer)
        #expect(offer(["tablet": "0"]).hasRelativePointer)
        #expect(offer(["vga": "qxl2,memory=32"]).hasRelativePointer)
    }

    @Test func `without any display, the terminal is all there is`() {
        #expect(offer(["vga": "none", "serial2": "socket"]).ways.first == .init(kind: .terminal, gap: nil))
        #expect(offer(["vga": "none"]).ways == [.init(kind: .screen, gap: .missing(.display)), .init(kind: .terminal, gap: .missing(.serialPort))])
    }

    @Test func `the picture of a machine with its own graphics card comes out of the card`() {
        let card = offer(["hostpci1": "0000:01:00,x-vga=1", "vga": "std"])
        #expect(card.way(.screen).gap == .missing(.displayOffCard(slot: "hostpci1")))
        #expect(offer(["hostpci1": "0000:01:00"]).way(.screen).gap == nil)
    }

    @Test func `a port that leads to the host is not a terminal, nor one that is not the display`() {
        #expect(offer(["serial0": "/dev/ttyS0"]).way(.terminal).gap == .missing(.serialPort))
        // Proxmox then only tries the port of the display.
        #expect(offer(["vga": "serial1", "serial0": "socket"]).way(.terminal).gap == .missing(.serialPort))
    }

    @Test func `what has been added is there once it is applied, then at the next start`() {
        let port = ["serial0": "socket"]
        #expect(offer([:], wanted: port).way(.terminal).gap == .onceApplied)
        #expect(offer([:], stored: port).way(.terminal).gap == .atNextStart)
        // Taken away again before that.
        #expect(offer(port, stored: [:]).way(.terminal).gap == nil)
    }

    @Test func `somebody can prefer the other one`() {
        let both = offer(["serial0": "socket"])
        #expect(both.way(nil).kind == .screen)
        #expect(both.way(.terminal).kind == .terminal)
    }
}

struct ConsoleLoginTests {
    private func login(_ running: String?, stored: String? = nil) -> ConsoleLogin {
        func configuration(_ mode: String?) -> Configuration { Configuration(mode.map { ["cmode": $0] } ?? [:]) }
        return ConsoleLogin(Inventory(running: configuration(running), stored: configuration(stored ?? running), wanted: configuration(stored ?? running)))
    }

    @Test func `a container asks who is there, unless it opens a shell`() {
        #expect(login(nil) == .asked)
        #expect(login("console") == .asked)
        #expect(login("shell") == .skipped)
        // The setting is there, the container still runs without it.
        #expect(login("tty", stored: "shell") == .askedUntilNextStart)
        #expect(login("shell", stored: "tty") == .skipped)
    }
}

struct ConsoleStandingTests {
    private static let load = Machine.Load(processor: 0, memory: 1, memoryOnHost: 1, disk: nil, uptime: .seconds(9), received: 0, sent: 0)
    private static let on = Machine.State.running(load)

    private func standing(
        _ state: Machine.State, job: MachineJob? = nil, lock: String? = nil, isCopy: Bool = false, gap: ConsoleOffer.Gap? = nil, stage: ConsoleCall.Stage? = nil
    ) -> ConsoleStanding {
        let machine = Machine(
            id: 110, node: "pve", kind: .virtualMachine, name: "home-lab", state: state, limits: .init(cores: 1, memory: 1, disk: 1), tags: [], lock: lock
        )
        return ConsoleStanding(of: machine, doing: job, isCopy: isCopy, way: .ready(.init(kind: .terminal, gap: gap)), stage: stage)
    }

    @Test func `a machine that is on is called, and shows once it has answered`() {
        #expect(standing(Self.on) == .connecting)
        #expect(standing(Self.on, stage: .connecting) == .connecting)
        #expect(standing(Self.on, stage: .live) == .live)
        #expect(standing(Self.on, stage: .ended(.hungUp)) == .ended(.hungUp))
    }

    @Test func `nobody answers behind a copy, whatever its machines look like`() {
        #expect(standing(Self.on, isCopy: true) == .copy)
        #expect(standing(.stopped, isCopy: true) == .copy)
    }

    @Test func `one that is off can be started from here`() {
        #expect(standing(.stopped) == .resting(.start))
        #expect(standing(.stopped, lock: "suspended") == .resting(.resume))
        #expect(standing(.stopped, job: .power(.start)) == .busy)
        #expect(standing(.stopped, lock: "backup") == .busy)
        // What the last call said is of no interest any more.
        #expect(standing(.stopped, stage: .ended(.broken("…"))) == .resting(.start))
    }

    @Test func `a line that answers knows better than a list that is late`() {
        #expect(standing(.stopped, stage: .live) == .live)
        #expect(standing(.stopped, stage: .connecting) == .connecting)
        #expect(standing(.unknown, stage: .live) == .live)
        #expect(standing(.unknown) == .unknown)
    }

    @Test func `a paused machine does not answer, even on an open line`() {
        #expect(standing(.paused(Self.load), stage: .live) == .resting(.resume))
        #expect(standing(.paused(Self.load)) == .resting(.resume))
    }

    @Test func `hanging up is no surprise when the machine is being turned off`() {
        #expect(standing(Self.on, job: .power(.shutdown), stage: .ended(.hungUp)) == .busy)
        #expect(standing(Self.on, job: .power(.reboot), stage: .ended(.broken("…"))) == .busy)
        // Taken back to a snapshot, then started again.
        #expect(standing(Self.on, job: .restoreSnapshot("propre"), stage: .ended(.hungUp)) == .busy)
        #expect(standing(Self.on, job: .power(.start), stage: .ended(.hungUp)) == .busy)
        // It still has something to say until then.
        #expect(standing(Self.on, job: .power(.shutdown)) == .connecting)
        #expect(standing(Self.on, job: .backUp(BackupOptions(storage: "local")), stage: .ended(.hungUp)) == .ended(.hungUp))
    }

    @Test func `what is missing is said before asking to start the machine for nothing`() {
        #expect(standing(.stopped, gap: .missing(.serialPort)) == .closed(.terminal, .missing(.serialPort)))
        #expect(standing(Self.on, gap: .atNextStart) == .closed(.terminal, .atNextStart))
        // It is about to start, or to start again.
        #expect(standing(.stopped, gap: .atNextStart) == .resting(.start))
        #expect(standing(Self.on, job: .power(.reboot), gap: .atNextStart) == .busy)
    }

    @Test func `a template has no console`() {
        #expect(standing(.template) == .template)
    }

    @Test func `what it runs with has to be read first`() {
        let machine = Machine.sample(id: 110)
        #expect(ConsoleStanding(of: machine, doing: nil, isCopy: false, way: .pending, stage: nil) == .reading)
        #expect(ConsoleStanding(of: machine, doing: nil, isCopy: false, way: .failed("non"), stage: nil) == .unreadable("non"))
    }
}

struct ConsoleNoticeTests {
    private let machine = Machine.sample(id: 110, name: "home-lab")

    private func notice(_ standing: ConsoleStanding) -> ConsoleNotice? { ConsoleNotice(standing, of: machine, status: "Démarrage…") }

    @Test func `there is nothing to say when the console is there`() {
        #expect(notice(.live) == nil)
        // It takes a tenth of a second: anything would only flash.
        #expect(notice(.reading) == nil)
    }

    @Test(arguments: [
        .copy, .resting(.start), .ended(.hungUp), .ended(.broken("…")), .ended(.refused("…")), .ended(.forbidden("…")), .unreadable("…"),
        .closed(.terminal, .missing(.serialPort)), .closed(.screen, .missing(.display)), .closed(.screen, .missing(.displayOffSerialPort)),
        .closed(.screen, .missing(.displayOffCard(slot: "hostpci0"))), .closed(.terminal, .atNextStart),
    ] as [ConsoleStanding])
    func `whatever stops somebody says what to press`(standing: ConsoleStanding) {
        #expect(notice(standing)?.steps.isEmpty == false)
    }

    @Test(arguments: [.connecting, .busy] as [ConsoleStanding])
    func `what goes away by itself shows that it is going on`(standing: ConsoleStanding) {
        #expect(notice(standing)?.isWorking == true)
    }

    @Test func `a missing right is named`() {
        #expect(notice(.ended(.forbidden("Permission check failed (/vms/110, VM.Console)")))?.detail == "VM.Console sur /vms/110")
        #expect(notice(.ended(.forbidden("no such user")))?.detail == "no such user")
    }
}

/// A line whose machine says what the test wants.
private nonisolated final class ScriptedConsole: TerminalLine {
    let output: AsyncThrowingStream<Data, any Error>
    private let machine: AsyncThrowingStream<Data, any Error>.Continuation
    private let seen = Mutex(Seen())

    struct Seen {
        var typed = ""
        var sizes: [String] = []
        var isClosed = false
    }

    init() { (output, machine) = AsyncThrowingStream.makeStream() }

    func say(_ text: String) { machine.yield(Data(text.utf8)) }
    func hangUp() { machine.finish() }
    func cut(_ reason: String) { machine.finish(throwing: ProxmoxError.unreachable(reason)) }

    var typed: String { seen.withLock(\.typed) }
    var sizes: [String] { seen.withLock(\.sizes) }
    var isClosed: Bool { seen.withLock(\.isClosed) }

    func type(_ data: Data) async throws(ProxmoxError) { seen.withLock { $0.typed += String(decoding: data, as: UTF8.self) } }
    func resize(columns: Int, rows: Int) async throws(ProxmoxError) { seen.withLock { $0.sizes.append("\(columns)x\(rows)") } }
    func close() { seen.withLock { $0.isClosed = true } }
}

/// Lets everything else go on until something has happened, or the test has lasted for too long.
private func until(_ condition: () -> Bool) async {
    while !condition(), (try? await Task.sleep(for: .milliseconds(2))) != nil {}
}

@Suite(.timeLimit(.minutes(1)))
struct ConsoleCallTests {
    private let line = ScriptedConsole()

    private func call() -> ConsoleCall { ConsoleCall(terminal: { [line] () async throws(ProxmoxError) in line }) }

    @Test func `what the machine says shows, and what is typed reaches it`() async throws {
        let call = call()
        guard case .terminal(let terminal, _) = call.face else { throw Missing() }
        // Before anybody has answered.
        terminal.onInput?(Data("ro".utf8))
        terminal.onInput?(Data("ot\r".utf8))
        await until { call.stage == .live && line.typed == "root\r" }
        line.say("\u{1B}]0;root@web\u{7}")
        await until { terminal.title == "root@web" }
    }

    @Test func `the machine learns the size of the window at once, and only the last one when it is pulled`() async throws {
        let call = call()
        guard case .terminal(let terminal, _) = call.face else { throw Missing() }
        for width in 60...132 { terminal.onResize?(width, 40) }
        await until { call.stage == .live && !line.sizes.isEmpty }
        #expect(line.sizes == ["132x40"])
    }

    private struct Missing: Error {}

    @Test func `it ends when the machine hangs up, and lets go of the line`() async {
        let call = call()
        await until { call.stage == .live }
        line.hangUp()
        await until { call.stage == .ended(.hungUp) && line.isClosed }
    }

    @Test func `a line that breaks says why`() async {
        let call = call()
        await until { call.stage == .live }
        line.cut("Plus de réseau.")
        await until { call.stage != .live }
        #expect(call.stage == .ended(.broken("Le serveur ne répond pas. Plus de réseau.")))
    }

    @Test func `one that never opened is not one that broke`() async {
        let refused = ConsoleCall(terminal: { () async throws(ProxmoxError) in throw .rejected("VM 110 not running") })
        await until { refused.stage == .ended(.refused("VM 110 not running")) }
        #expect(!refused.hasShown)
        let forbidden = ConsoleCall(screen: { () async throws(ProxmoxError) in throw .forbidden("VM.Console") })
        await until { forbidden.stage == .ended(.forbidden("VM.Console")) }
    }

    @Test func `hanging up closes the line, even one that opens too late`() async {
        let call = call()
        await until { call.stage == .live }
        call.hangUp()
        await until { line.isClosed }

        let late = ScriptedConsole()
        let hasty = ConsoleCall(terminal: { () async throws(ProxmoxError) in
            try? await Task.sleep(for: .milliseconds(30))
            return late
        })
        await Task.yield()
        hasty.hangUp()
        await until { late.isClosed }
    }

    @Test func `a call nobody holds any more closes its line, and leaves nothing behind`() async throws {
        var call: ConsoleCall? = call()
        await until { call?.stage == .live }
        let left = Left()
        if case .terminal(let terminal, _)? = call?.face {
            terminal.onInput?(Data("ls".utf8))
            left.terminal = terminal
        }
        #expect(left.terminal != nil)
        call = nil
        await until { line.isClosed && left.terminal == nil }
        #expect(left.terminal == nil)
    }

    private final class Left { weak var terminal: AnyObject? }

    @Test func `a machine that never stops talking does not take the window with it`() async {
        let call = call()
        await until { call.stage == .live }
        for _ in 0..<400 { line.say(String(repeating: "y\r\n", count: 20_000)) }
        // Something else that needs the main thread.
        let start = ContinuousClock.now
        for _ in 0..<5 { try? await Task.sleep(for: .milliseconds(1)) }
        #expect(ContinuousClock.now - start < .seconds(1))
        call.hangUp()
    }
}

@Suite(.timeLimit(.minutes(1)))
struct MachineConsoleTests {
    private let session = ServerSession(name: "test", link: RecordedLink(pace: 0))
    private let console = MachineConsole()
    private let line = ScriptedConsole()

    private func machine(_ id: Machine.ID) throws -> Machine { try #require(session.snapshot?.machine(id)) }

    private func start() {
        console.start(ConsoleCall(terminal: { [line] () async throws(ProxmoxError) in line }), on: 110, of: session)
    }

    @Test func `a line lasts until the machine goes off`() async throws {
        await session.refresh()
        start()
        await until { console.calls[.terminal]?.stage == .live }
        for _ in 0..<3 { await session.refresh() }
        #expect(!line.isClosed)
        await session.launch(.power(.stop), on: try machine(110))
        await until { line.isClosed && console.calls.isEmpty }
    }

    @Test func `a machine that has just started may still be said to be off`() async throws {
        await session.refresh()
        await session.launch(.power(.stop), on: try machine(110))
        start()
        await until { console.calls[.terminal]?.stage == .live }
        await session.refresh()
        try await Task.sleep(for: .milliseconds(30))
        #expect(!line.isClosed)
        // Seen on, then off: this time it is.
        await session.launch(.power(.start), on: try machine(110))
        try await Task.sleep(for: .milliseconds(30))
        await session.launch(.power(.stop), on: try machine(110))
        await until { line.isClosed }
    }

    @Test func `a new call takes the place of the one before`() async {
        await session.refresh()
        start()
        await until { console.calls[.terminal]?.stage == .live }
        console.start(ConsoleCall(terminal: { () async throws(ProxmoxError) in ScriptedConsole() }), on: 110, of: session)
        await until { line.isClosed && console.calls[.terminal]?.stage == .live }
    }

    @Test func `everybody who asks for a machine finds the same console, until its server is gone`() async {
        await session.refresh()
        let (consoles, place) = (Consoles(), Consoles.Place(server: "aris", machine: 110))
        let console = consoles.console(at: place)
        #expect(consoles.console(at: place) === console)
        #expect(consoles.console(at: .init(server: "autre", machine: 110)) !== console)
        console.start(ConsoleCall(terminal: { [line] () async throws(ProxmoxError) in line }), on: 110, of: session)
        await until { console.calls[.terminal]?.stage == .live }
        consoles.forget(allBut: ["autre"])
        await until { line.isClosed }
        #expect(consoles.console(at: place) !== console)
    }
}

@Suite(.timeLimit(.minutes(1)))
struct TerminalSilenceTests {
    private let silence = TerminalSilence(patience: .milliseconds(40))

    @Test func `a login that was there before only shows once somebody presses Return`() async {
        silence.begin()
        silence.hear(Data("starting serial terminal on interface serial0\r\n".utf8))
        #expect(silence.depth == .none)
        await until { silence.depth == .waitingForReturn }
        silence.type()
        silence.hear(Data("\r\nhome-lab login: ".utf8))
        #expect(silence.depth == .none)
    }

    /// `dtach` empties the screen, then `lxc-console` says how to leave.
    @Test func `the greeting of a container is not a login either`() async {
        silence.begin()
        silence.hear(Data("\u{1B}[H\u{1B}[J".utf8))
        silence.hear(Data("Connected to tty 1\r\nType <Ctrl+a q> to exit the console\r\n".utf8))
        await until { silence.depth == .waitingForReturn }
    }

    @Test func `a prompt that waits is not a silence`() async throws {
        silence.begin()
        silence.hear(Data("root@web:~# ".utf8))
        try await Task.sleep(for: .milliseconds(90))
        #expect(silence.depth == .none)
    }

    @Test func `a port with nobody behind does not even answer Return`() async {
        silence.begin()
        silence.type()
        await until { silence.depth == .deaf }
        silence.hear(Data("\r\nweb login: ".utf8))
        #expect(silence.depth == .none)
    }

    @Test func `what a terminal answers by itself is not typed by anybody`() async {
        silence.begin()
        // The machine asks where the cursor is, and the terminal says so.
        silence.hear(Data("\u{1B}[6n".utf8)) { silence.type() }
        await until { silence.depth == .waitingForReturn }
    }

    @Test func `once somebody has answered, a long command is only a long command`() async throws {
        silence.begin()
        silence.type()
        silence.hear(Data("\r\n".utf8))
        silence.type()
        try await Task.sleep(for: .milliseconds(90))
        #expect(silence.depth == .none)
    }
}

struct CursorLineTests {
    @Test(arguments: [
        ("", true), ("starting serial terminal on interface serial0\r\n", true), ("home-lab login: ", false), ("\u{1B}[H\u{1B}[J", true),
        // The title of the window is not on the screen, and the colours of a prompt do not hide it.
        ("\r\n\u{1B}]0;root@web: ~\u{7}", true), ("\u{1B}[1;32mroot@web\u{1B}[0m:~# ", false), ("\u{1B}]0;titre\u{1B}\\\u{1B}(B\u{1B}[m# ", false),
        ("$ \u{1B}[2J", true),
    ])
    func `letters are told from orders`(said: String, isEmpty: Bool) {
        var line = CursorLine()
        // One byte at a time, as a slow line gives them.
        for byte in said.utf8 { line.read(CollectionOfOne(byte)) }
        #expect(line.isEmpty == isEmpty)
    }
}

struct ConsoleFailureTests {
    @Test(arguments: [
        .rejected("The machine is off."), .rejected("This virtual machine has no serial port."), .rejected("This virtual machine has no screen to show."),
        .rejected("The console has expired. Open it again."), .rejected("Something in front of Proxmox does not let WebSockets through."),
        .rejected("Proxmox turned the terminal down. Before versions 8.4.19 and 9.1.9 it takes no API token there."),
        .unreachable("The other side has hung up."), .unreachable("No answer within 15 seconds."),
    ] as [ProxmoxError])
    func `the reasons of the line are said in French`(error: ProxmoxError) {
        #expect(!error.consoleExplanation.contains(" the ") && !error.consoleExplanation.contains("No answer") && error.consoleExplanation != error.explanation)
    }

    @Test func `what Proxmox says itself is left as it is`() {
        #expect(ProxmoxError.rejected("VM is locked (backup)").consoleExplanation == "VM is locked (backup)")
    }
}

struct RealSizeTests {
    private let frame = CGSize(width: 1000, height: 600)

    @Test func `a picture that fits stays in the middle, wherever the pointer is`() {
        for pointer in [CGPoint.zero, CGPoint(x: 999, y: 3)] {
            #expect(RealSize.origin(of: CGSize(width: 640, height: 400), in: frame, pointer: pointer) == CGPoint(x: 180, y: 100))
        }
    }

    @Test func `all of a larger one can be reached`() {
        let picture = CGSize(width: 1920, height: 1080)
        #expect(RealSize.origin(of: picture, in: frame, pointer: .zero) == .zero)
        #expect(RealSize.origin(of: picture, in: frame, pointer: CGPoint(x: 1000, y: 600)) == CGPoint(x: -920, y: -480))
        #expect(RealSize.origin(of: picture, in: frame, pointer: CGPoint(x: 500, y: 300)) == CGPoint(x: -460, y: -240))
        // Taller only: it does not move sideways.
        #expect(RealSize.origin(of: CGSize(width: 800, height: 1200), in: frame, pointer: CGPoint(x: 0, y: 600)) == CGPoint(x: 100, y: -600))
    }
}

struct TerminalLookTests {
    private func light(_ color: UInt32) -> Double {
        let parts = [16, 8, 0].map { shift -> Double in
            let part = Double(color >> UInt32(shift) & 255) / 255
            return part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
    }

    private func contrast(_ one: UInt32, _ other: UInt32) -> Double {
        let (bright, dark) = (max(light(one), light(other)), min(light(one), light(other)))
        return (bright + 0.05) / (dark + 0.05)
    }

    @Test func `every colour can be read, on the ground and on what is selected`() {
        #expect(TerminalLook.palette.count == 16)
        // Black is a ground for the others: it only has to be told from the one there is.
        for color in TerminalLook.palette.dropFirst() + [TerminalLook.text] {
            #expect(contrast(color, TerminalLook.background) >= 4.5, "\(String(color, radix: 16)) on the ground")
        }
        #expect(contrast(TerminalLook.text, TerminalLook.selection) >= 7)
        for color in TerminalLook.palette[1...7] { #expect(contrast(color, TerminalLook.palette[0]) >= 3, "\(String(color, radix: 16)) on black") }
    }

    @Test func `there is no violet, nor indigo`() {
        for color in TerminalLook.palette {
            let shade = NSColor(srgbRed: Double(color >> 16 & 255) / 255, green: Double(color >> 8 & 255) / 255, blue: Double(color & 255) / 255, alpha: 1)
            #expect(shade.saturationComponent < 0.15 || !(228.0...318).contains(shade.hueComponent * 360), "\(String(color, radix: 16))")
        }
    }
}
