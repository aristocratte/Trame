import ProxmoxKit
import SwiftUI

/// Something read from a server, as far as the reading has got.
nonisolated enum Reading<Value: Sendable>: Sendable {
    case pending
    case ready(Value)
    case failed(String)

    var value: Value? {
        if case .ready(let value) = self { value } else { nil }
    }
}

nonisolated extension Reading {
    init(_ request: @Sendable () async throws(ProxmoxError) -> Value) async {
        do { self = .ready(try await request()) } catch { self = .failed(error.explanation) }
    }

    /// What was read before is still worth reading when nothing comes any more.
    func over(_ known: Reading) -> Reading { value == nil && known.value != nil ? known : self }
}

struct ReadingView<Value: Sendable, Content: View>: View {
    let reading: Reading<Value>
    @ViewBuilder let content: (Value) -> Content

    var body: some View {
        switch reading {
        // An answer takes a fraction of a second: a spinner would only flash.
        case .pending: Color.clear.frame(height: 1)
        case .ready(let value): content(value)
        case .failed(let reason): Explanation(text: reason)
        }
    }
}

/// Why something did not work, in the server's own words when it gave some.
struct Explanation: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
            Text(text)
                .font(.text)
                .textSelection(.enabled)
        }
        .foregroundStyle(Theme.danger)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What the server has just refused, until it has been read. What was typed is not lost when it can be corrected.
struct RefusalNotice: View {
    let reason: String
    var correct: (() -> Void)?
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Explanation(text: reason)
                .padding(.trailing, 8)
            if let correct { Button("Corriger", action: correct).buttonStyle(.secondary) }
            Button("Compris") { withAnimation(Motion.state, dismiss) }
                .buttonStyle(.secondary)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, Spacing.inset)
        .background(Theme.block, in: .rect(cornerRadius: Radius.block))
        .transition(.opacity)
    }
}

/// Nothing yet, and what would change that.
struct EmptyLine<Action: View>: View {
    let symbol: String
    let text: String
    @ViewBuilder let action: Action

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(Theme.muted)
            Text(text)
                .font(.text)
                .foregroundStyle(Theme.secondary)
            action
        }
        .frame(maxWidth: .infinity, minHeight: 170)
    }
}

extension EmptyLine where Action == EmptyView {
    init(symbol: String, text: String) {
        self.init(symbol: symbol, text: text) { EmptyView() }
    }
}

/// A state said in words, led by its colour.
struct StateText: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text)
                .font(.label)
                .foregroundStyle(Theme.ink)
                .contentTransition(.opacity)
        }
        .animation(Motion.state, value: text)
        .accessibilityElement(children: .combine)
    }
}

/// What follows from what a sheet is about to do, when that is not obvious.
struct Consequence: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "arrow.turn.down.right").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted)
            Text(text).font(.text).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The text of a file, as it is.
struct FileText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.code)
            .foregroundStyle(Theme.ink)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
    }
}
