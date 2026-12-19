import Foundation

/// URLSession delegate for the listener's own server when "Allow self-signed
/// certificate" is on. That host's first certificate is remembered and only it
/// is accepted afterwards (`CertificatePins`); every other host stays on normal
/// system trust evaluation.
final class ServerTrustDelegate: NSObject, URLSessionDelegate, URLSessionTaskDelegate {
    private let trustedHost: String?

    init(trustedHost: String?) {
        self.trustedHost = trustedHost
    }

    func urlSession(_ session: URLSession,
                    didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let (disposition, credential) = CertificatePins.answer(challenge, trustedHost: trustedHost)
        completionHandler(disposition, credential)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let (disposition, credential) = CertificatePins.answer(challenge, trustedHost: trustedHost)
        completionHandler(disposition, credential)
    }
}
