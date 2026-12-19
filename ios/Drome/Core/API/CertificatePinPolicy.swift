import Foundation

/// What to do with a TLS certificate from the listener's own server when
/// "Allow self-signed certificate" is on.
///
/// The rule is trust on first use: a certificate the system already trusts is
/// handled normally; otherwise the first certificate Boop sees for that host is
/// remembered (by its SHA-256 fingerprint) and only that exact certificate is
/// accepted afterwards. A different one is refused, so someone between the
/// device and the server can't swap in their own. When the server really did
/// get a new certificate, the listener forgets the saved one in Settings.
enum CertificatePinDecision: Equatable {
    /// The system trusts the certificate; use normal handling.
    case systemTrusted
    /// Accept the self-signed certificate. `pinNew` means it's the first one
    /// seen for this host and should be remembered now.
    case accept(pinNew: Bool)
    /// A different certificate from the one remembered (or none could be read).
    case reject
}

enum CertificatePinPolicy {
    static func decide(systemTrusts: Bool, fingerprint: String?, pinned: String?) -> CertificatePinDecision {
        if systemTrusts { return .systemTrusted }
        guard let fingerprint = normalized(fingerprint) else { return .reject }
        guard let pinned = normalized(pinned) else { return .accept(pinNew: true) }
        return pinned == fingerprint ? .accept(pinNew: false) : .reject
    }

    /// Pins are kept per host name, ignoring case, the port and a trailing dot.
    static func key(forHost host: String) -> String {
        var out = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while out.hasSuffix(".") { out.removeLast() }
        return out
    }

    /// `AB:CD:EF:…` for showing a fingerprint to the listener.
    static func display(_ fingerprint: String) -> String {
        let hex = normalized(fingerprint) ?? ""
        var pairs: [String] = []
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2, limitedBy: hex.endIndex) ?? hex.endIndex
            pairs.append(String(hex[index..<next]))
            index = next
        }
        return pairs.joined(separator: ":")
    }

    private static func normalized(_ fingerprint: String?) -> String? {
        guard let fingerprint else { return nil }
        let hex = fingerprint.uppercased().filter { $0.isHexDigit }
        return hex.isEmpty ? nil : hex
    }
}
