# Transport security

Boop talks to a music server the listener runs themselves. This page records
what the app allows on the network, and why.

## App Transport Security stays open (`NSAllowsArbitraryLoads`)

The iPhone / iPad, Mac, Apple TV and Messages Info.plists set
`NSAllowsArbitraryLoads`. We chose this on purpose:

- **The server address is typed by the listener.** It can be any host name or
  IP address, and many home Navidrome servers only speak `http://` on the local
  network. ATS exceptions have to name domains when the app is built, so they
  can't cover an address the listener enters later.
- **Podcasts and radio come from all over the web.** Podcast feeds, episode
  files and internet radio streams are often only available over `http://`.
- `NSAllowsLocalNetworking` alone isn't enough: it would block `http://`
  servers reached by a public name (dynamic DNS, a VPS) and every `http://`
  feed and stream. Adding it next to `NSAllowsArbitraryLoads` would also make
  iOS ignore `NSAllowsArbitraryLoads`.

What the app does instead:

- An address typed without a scheme becomes `https://`
  (`ServerURLNormalization.normalize`).
- An `http://` address gets a warning on the sign-in screen and in
  Settings → Connections → Server security. The warning is stronger when the
  host is on the internet than when it's on the home network, `localhost` or a
  Tailscale address (`ServerURLNormalization.cleartextRisk`).
- The Subsonic protocol signs requests with a salted token (`t` and `s`
  query parameters), never the password itself. Over `http://` that token can
  still be read and replayed, and servers often log query strings, so the
  warnings say to use HTTPS.

## Self-signed certificates are pinned on first use

"Allow self-signed certificate" (sign-in → More options, and Settings →
Connections) only applies to the listener's own server host. Every other host
always gets normal system trust checks.

For that host (`CertificatePins`, `CertificatePinPolicy`):

1. A certificate the system already trusts is handled normally.
2. Otherwise, the first certificate Boop sees is saved by its SHA-256
   fingerprint and accepted.
3. After that, only that exact certificate is accepted. A different one is
   refused, and both the sign-in screen and Settings explain why.
4. Settings → Connections → Server security shows the saved fingerprint and
   has **Forget saved certificate** for when the listener replaces their
   server's certificate. Turning the toggle off forgets the saved certificate
   too.

On iPhone and iPad the pins live in the `group.drome.app` app group so the
Messages extension checks the same certificate. On the Mac and Apple TV they
stay in the app's own defaults.

Tests: `ios/scripts/run-transport-security-tests.sh`.
