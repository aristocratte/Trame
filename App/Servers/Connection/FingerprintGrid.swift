import ProxmoxKit
import SwiftUI

/// The fingerprint of a certificate in the order Proxmox writes it, cut into groups the eye can follow: four lines of eight pairs.
struct FingerprintGrid: View {
    let pairs: [Substring]
    var size = 15.0
    var color = Theme.ink

    init(_ fingerprint: CertificateFingerprint, size: Double = 15, color: Color = Theme.ink) {
        pairs = fingerprint.description.split(separator: ":")
        (self.size, self.color) = (size, color)
    }

    var body: some View {
        VStack(spacing: size * 0.55) {
            ForEach(Array(stride(from: 0, to: pairs.count, by: 8)), id: \.self) { start in
                HStack(spacing: 0) {
                    ForEach(start..<min(start + 8, pairs.count), id: \.self) { index in
                        // A gap in the middle of the line.
                        if index == start + 4 { Color.clear.frame(width: size * 0.9, height: 1) }
                        Text(pairs[index])
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .font(.system(size: size, weight: .medium))
        .monospacedDigit()
        .foregroundStyle(color)
        .help("Dans Proxmox\u{00A0}: votre nœud, Système, Certificats, puis «\u{00A0}Afficher le certificat\u{00A0}».")
        .accessibilityElement()
        .accessibilityLabel("Empreinte du certificat")
        .accessibilityValue(pairs.joined(separator: " "))
    }
}
