import Foundation
import Security
import CryptoKit

/// Remembers the self-signed certificate of the listener's own server and
/// answers TLS challenges for it (see `CertificatePinPolicy` for the rule).
///
/// On iPhone and iPad the pins live in the app group so the Messages extension
/// checks the same certificate; elsewhere they stay in the app's own defaults.
enum CertificatePins {
    static let appGroupID = "group.drome.app"
    private static let pinsKey = "drome.certificatePins"
    private static let mismatchKey = "drome.certificatePinMismatches"
    private static let lock = NSLock()

    private static var defaults: UserDefaults {
        #if os(iOS)
        return UserDefaults(suiteName: appGroupID) ?? .standard
        #else
        return .standard
        #endif
    }

    static func pin(forHost host: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return (defaults.dictionary(forKey: pinsKey) as? [String: String])?[CertificatePinPolicy.key(forHost: host)]
    }

    static func forget(host: String) {
        let key = CertificatePinPolicy.key(forHost: host)
        lock.lock(); defer { lock.unlock() }
        var pins = defaults.dictionary(forKey: pinsKey) as? [String: String] ?? [:]
        pins[key] = nil
        defaults.set(pins, forKey: pinsKey)
        var mismatches = defaults.stringArray(forKey: mismatchKey) ?? []
        mismatches.removeAll { $0 == key }
        defaults.set(mismatches, forKey: mismatchKey)
    }

    /// True when the server last presented a certificate that didn't match the
    /// saved one, so Settings and sign-in can say why the connection failed.
    static func hadMismatch(host: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return (defaults.stringArray(forKey: mismatchKey) ?? []).contains(CertificatePinPolicy.key(forHost: host))
    }

    private static func save(_ fingerprint: String, host: String) {
        let key = CertificatePinPolicy.key(forHost: host)
        lock.lock(); defer { lock.unlock() }
        var pins = defaults.dictionary(forKey: pinsKey) as? [String: String] ?? [:]
        pins[key] = fingerprint
        defaults.set(pins, forKey: pinsKey)
        var mismatches = defaults.stringArray(forKey: mismatchKey) ?? []
        mismatches.removeAll { $0 == key }
        defaults.set(mismatches, forKey: mismatchKey)
    }

    private static func noteMismatch(host: String) {
        let key = CertificatePinPolicy.key(forHost: host)
        lock.lock(); defer { lock.unlock() }
        var mismatches = defaults.stringArray(forKey: mismatchKey) ?? []
        if !mismatches.contains(key) { mismatches.append(key) }
        defaults.set(mismatches, forKey: mismatchKey)
    }

    /// SHA-256 of the server's leaf certificate, as uppercase hex.
    static func fingerprint(of trust: SecTrust) -> String? {
        guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let leaf = chain.first
        else { return nil }
        let der = SecCertificateCopyData(leaf) as Data
        return SHA256.hash(data: der).map { String(format: "%02X", $0) }.joined()
    }

    /// How to answer a server-trust challenge. Hosts other than `trustedHost`
    /// (and every host when it's nil) get normal system handling. For the
    /// listener's server: system-trusted certificates pass as usual, the first
    /// self-signed one is saved, the saved one is accepted, and any other is
    /// left to the system, which refuses it.
    static func answer(_ challenge: URLAuthenticationChallenge,
                       trustedHost: String?) -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trustedHost,
              challenge.protectionSpace.host.caseInsensitiveCompare(trustedHost) == .orderedSame,
              let trust = challenge.protectionSpace.serverTrust
        else { return (.performDefaultHandling, nil) }

        let host = challenge.protectionSpace.host
        let systemTrusts = SecTrustEvaluateWithError(trust, nil)
        let fingerprint = systemTrusts ? nil : fingerprint(of: trust)
        switch CertificatePinPolicy.decide(systemTrusts: systemTrusts,
                                           fingerprint: fingerprint,
                                           pinned: pin(forHost: host)) {
        case .systemTrusted:
            return (.performDefaultHandling, nil)
        case .accept(let pinNew):
            if pinNew, let fingerprint { save(fingerprint, host: host) }
            return (.useCredential, URLCredential(trust: trust))
        case .reject:
            noteMismatch(host: host)
            return (.performDefaultHandling, nil)
        }
    }
}
