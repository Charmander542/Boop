import Foundation

@main
struct TransportSecurityTests {
    static var failures = 0

    static func check(_ condition: Bool, _ message: String) {
        if condition {
            print("ok   \(message)")
        } else {
            failures += 1
            print("FAIL \(message)")
        }
    }

    static func risk(_ raw: String) -> ServerURLNormalization.CleartextRisk {
        ServerURLNormalization.cleartextRisk(ServerURLNormalization.normalize(raw)!)
    }

    static func main() {
        // Plain HTTP warnings
        check(risk("music.example.com") == .encrypted, "an address without a scheme becomes https")
        check(risk("https://music.example.com") == .encrypted, "https is encrypted")
        check(risk("http://music.example.com") == .internet, "http to an internet name warns strongly")
        check(risk("http://203.0.113.7:4533") == .internet, "http to a public IP warns strongly")
        check(risk("http://192.168.1.20:4533") == .localNetwork, "192.168/16 is the home network")
        check(risk("http://10.0.0.5") == .localNetwork, "10/8 is the home network")
        check(risk("http://172.20.1.1") == .localNetwork, "172.16/12 is the home network")
        check(risk("http://172.32.1.1") == .internet, "172.32 is outside the private range")
        check(risk("http://100.101.102.103") == .localNetwork, "Tailscale's 100.64/10 counts as private")
        check(risk("http://nas.local:4533") == .localNetwork, ".local is the home network")
        check(risk("http://nas.tailnet-1234.ts.net") == .localNetwork, "Tailscale names count as private")
        check(risk("http://nas:4533") == .localNetwork, "a bare host name is the home network")
        check(risk("http://localhost:4533") == .localNetwork, "localhost is local")
        check(risk("http://[fd12::1]:4533") == .localNetwork, "unique-local IPv6 is the home network")
        check(risk("http://[2001:db8::1]:4533") == .internet, "global IPv6 warns strongly")

        // Self-signed certificate pinning (trust on first use)
        let a = "AA11BB22", b = "CC33DD44"
        check(CertificatePinPolicy.decide(systemTrusts: true, fingerprint: a, pinned: b) == .systemTrusted,
              "a certificate the system trusts is handled normally, whatever is saved")
        check(CertificatePinPolicy.decide(systemTrusts: false, fingerprint: a, pinned: nil) == .accept(pinNew: true),
              "the first self-signed certificate is accepted and saved")
        check(CertificatePinPolicy.decide(systemTrusts: false, fingerprint: a, pinned: a) == .accept(pinNew: false),
              "the saved certificate is accepted")
        check(CertificatePinPolicy.decide(systemTrusts: false, fingerprint: "aa:11:bb:22", pinned: a) == .accept(pinNew: false),
              "fingerprints compare without case or colons")
        check(CertificatePinPolicy.decide(systemTrusts: false, fingerprint: b, pinned: a) == .reject,
              "a different certificate is refused")
        check(CertificatePinPolicy.decide(systemTrusts: false, fingerprint: nil, pinned: nil) == .reject,
              "an unreadable certificate is refused")
        check(CertificatePinPolicy.key(forHost: "Music.Example.COM.") == "music.example.com",
              "pins are keyed by lowercase host without a trailing dot")
        check(CertificatePinPolicy.display("aa11bb2") == "AA:11:BB:2", "fingerprints show as colon pairs")

        print(failures == 0 ? "All transport security checks passed" : "\(failures) failure(s)")
        exit(failures == 0 ? 0 : 1)
    }
}
