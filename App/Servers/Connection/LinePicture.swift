import SwiftUI

/// The app, the server, and how far they are from talking to each other. It stays from one question to the next.
struct LinePicture: View {
    let state: State
    /// Who is at the other end, as far as it is known.
    let caption: String
    /// On the first page it has the top of the card to itself.
    var isLarge = false

    enum State: Hashable {
        case resting
        case trying
        /// This Mac itself waits for the person to let the app out.
        case held
        /// Nobody at the other end, or not a Proxmox.
        case broken
        /// Somebody answers, and nobody has said yet that it is the right server.
        case unsure
        /// Not the one it was before.
        case blocked
        case open
    }

    var body: some View {
        HStack(spacing: isLarge ? 18 : 14) {
            AppTile(side: isLarge ? 52 : 40)
            VStack(spacing: 7) {
                strokes.frame(height: thickness)
                Text(caption.isEmpty ? " " : caption)
                    .font(.small)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .contentTransition(.opacity)
            }
            // The strokes stay on the line of the symbols.
            .padding(.top, 22)
            IconTile(symbol: "server.rack", tint: state == .held ? nil : state.color, side: isLarge ? 52 : 40)
        }
        .padding(.horizontal, isLarge ? 28 : 14)
        .padding(.vertical, isLarge ? 28 : 14)
        .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
        .animation(Motion.layout, value: state)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption)
        .accessibilityValue(state.words)
    }

    private var thickness: Double { isLarge ? 16 : 12 }

    @ViewBuilder private var strokes: some View {
        if state == .trying {
            WorkStrokes(share: nil, height: thickness)
        } else {
            LitStrokes(share: state.reach, color: state.color ?? Theme.track)
                .overlay {
                    if let symbol = state.symbol {
                        Image(systemName: symbol)
                            .font(.system(size: isLarge ? 16 : 13, weight: .semibold))
                            .foregroundStyle(state.color ?? Theme.secondary)
                            .frame(width: isLarge ? 42 : 34, height: 24)
                            .background(Theme.page)
                            .transition(.opacity)
                    }
                }
        }
    }
}

private extension LinePicture.State {
    var color: Color? {
        switch self {
        case .resting, .trying: nil
        case .broken, .blocked: Theme.danger
        case .held, .unsure: Theme.warning
        case .open: Theme.good
        }
    }

    /// How much of the line is lit, from this Mac.
    var reach: Double {
        switch self {
        case .resting, .trying, .held: 0
        case .broken, .unsure, .blocked: 0.5
        case .open: 1
        }
    }

    /// What is in the way, in the middle of the line.
    var symbol: String? {
        switch self {
        case .resting, .trying: nil
        case .broken: "xmark"
        case .unsure: "questionmark"
        case .held, .blocked: "hand.raised.fill"
        case .open: "lock.fill"
        }
    }

    var words: String {
        switch self {
        case .resting: "Pas encore connecté"
        case .trying: "Connexion en cours"
        case .held: "En attente de votre accord"
        case .broken: "Pas de réponse"
        case .unsure: "Certificat à vérifier"
        case .blocked: "Certificat différent"
        case .open: "Serveur reconnu"
        }
    }
}

/// `Ticks` with nothing left of a share that is not there, and that grow from one share to the next.
private struct LitStrokes: View, @MainActor Animatable {
    var share: Double
    let color: Color

    var animatableData: Double {
        get { share }
        set { share = newValue }
    }

    var body: some View {
        StrokeStrip { index, count in Double(index) < share * Double(count) ? color : Theme.track }
    }
}
