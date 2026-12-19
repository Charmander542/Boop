import Foundation

/// Shared URL cleanup for Navidrome / companion fields on Login and Settings.
/// Defaults missing schemes to HTTPS so Subsonic tokens aren't sent in cleartext;
/// explicit `http://` (LAN) still works.
enum ServerURLNormalization {
    /// Default request timeout for companion wishlist/connect GETs.
    static let companionGETTimeout: TimeInterval = 25

    static func normalize(_ raw: String) -> URL? {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if !trimmed.contains("://") {
            trimmed = "https://" + trimmed
        }
        guard var components = URLComponents(string: trimmed),
              let host = components.host, !host.isEmpty else { return nil }
        // Strip trailing slash from path for cleaner base URLs.
        if components.path.hasSuffix("/") {
            components.path = String(components.path.dropLast())
        }
        return components.url
    }

    /// How exposed a server address is when it isn't HTTPS.
    enum CleartextRisk: Equatable {
        /// HTTPS (or another non-HTTP scheme): nothing to warn about.
        case encrypted
        /// Plain HTTP to this device, the home network or a Tailscale address.
        /// Still readable by anyone on that network, but it doesn't cross the
        /// internet in the clear.
        case localNetwork
        /// Plain HTTP to an internet address: the sign-in token and every
        /// request travel unencrypted and can be read or replayed on the way.
        case internet
    }

    static func cleartextRisk(_ url: URL) -> CleartextRisk {
        guard url.scheme?.lowercased() == "http" else { return .encrypted }
        return isLocalHost(url.host ?? "") ? .localNetwork : .internet
    }

    static func isLocalHost(_ rawHost: String) -> Bool {
        var host = rawHost.lowercased()
        while host.hasSuffix(".") { host.removeLast() }
        if host.hasPrefix("[") && host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        if host.isEmpty { return false }
        if host == "localhost" || host == "::1" { return true }
        for suffix in [".local", ".lan", ".home", ".home.arpa", ".internal", ".localdomain", ".ts.net"]
        where host.hasSuffix(suffix) { return true }
        if host.contains(":") {
            // IPv6: link-local fe80::/10 and unique-local fc00::/7.
            return host.hasPrefix("fe8") || host.hasPrefix("fe9") || host.hasPrefix("fea")
                || host.hasPrefix("feb") || host.hasPrefix("fc") || host.hasPrefix("fd")
        }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        let octets = parts.compactMap { UInt8($0) }
        if parts.count == 4 && octets.count == 4 {
            switch (octets[0], octets[1]) {
            case (10, _), (127, _), (192, 168), (169, 254): return true
            case (172, 16...31): return true
            case (100, 64...127): return true   // carrier-grade NAT, used by Tailscale
            default: return false
            }
        }
        // A bare name with no dots ("nas") only resolves on the local network.
        return !host.contains(".")
    }
}
