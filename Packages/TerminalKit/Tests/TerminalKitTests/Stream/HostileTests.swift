import Testing
@testable import TerminalKit

struct HostileTests {
    @Test(arguments: 1...12)
    func `noise breaks nothing, at any size`(seed: Int) {
        var noise = Noise(seed)
        var bench = Bench(noise.number(1...40), noise.number(1...12))
        for step in 0..<1500 {
            bench.say(noise.words())
            if step % 50 == 0 { bench.resize(noise.number(0...60), noise.number(0...20)) }
            if step % 400 == 0 { bench.change { $0.clear() } }
            _ = bench.answers()
            guard step % 10 == 0 else { continue }
            let damage = bench.screen.damage
            #expect(damage.isEmpty, "step \(step)")
            if !damage.isEmpty { return }
        }
    }

    @Test func `endless text without a line end stays within bounds`() {
        var bench = Bench(80, 24)
        let block = String(repeating: "abcdefgh", count: 8192)
        for _ in 0..<32 { bench.say(block) }
        #expect(bench.screen.history.count == History.mostLines)
        bench.resize(40, 24)
        #expect(bench.screen.history.count == History.mostLines)
        #expect(bench.screen.damage.isEmpty)
    }

    /// A build log, `ls` and `grep` with their colours. In a release build it takes a tenth of a second.
    @Test func `ten megabytes of coloured text are read at once`() {
        var noise = Noise(1)
        var text = ""
        while text.utf8.count < 1_000_000 {
            for _ in 0..<noise.number(3...10) {
                text += ["\(csi)01;34m", "\(csi)38;5;208m", "\(csi)38;2;12;200;99m", "\(csi)0m\(csi)K"].randomElement(using: &noise)!
                text += ["usr/lib/ ", "drwxr-xr-x  2 root root ", "main.c:42: warning: ", "é─"].randomElement(using: &noise)!
            }
            text += "\(csi)0m\r\n"
        }
        let bytes = Array(text.utf8)
        var bench = Bench(120, 40)
        let time = ContinuousClock().measure { for _ in 0..<10 { bench.say(bytes) } }
        #expect(bench.screen.history.count == History.mostLines)
        #if DEBUG
        #expect(time < .seconds(15))
        #else
        #expect(time < .seconds(1))
        #endif
    }
}
