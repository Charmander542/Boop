import SwiftUI

struct SettingsConnectionsView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var session: AppSession
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Binding var path: NavigationPath

    @AppStorage(CloudSync.enabledKey) private var cloudSyncOn = true
    @State private var wishlistURLText = ""
    @State private var savedMessage: String?
    /// Bumped after forgetting a certificate so the section re-reads the pin.
    @State private var pinRevision = 0

    private var companionPlaceholder: String {
        dynamicTypeSize.isAccessibilitySize
            ? "Companion URL"
            : "https://wishlist.example.com"
    }

    var body: some View {
        List {
            Section {
                Button {
                    path.append(SettingsView.Route.tvPairing)
                } label: {
                    row("Send to Apple TV", systemImage: "appletv")
                }
                .buttonStyle(.borderless)

                if session.connect != nil {
                    Button {
                        path.append(SettingsView.Route.connect)
                    } label: {
                        row(
                            session.connect?.isRemote == true ? "Playing elsewhere" : "Connect devices",
                            systemImage: "hifispeaker.2")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("drome.settings.tile.connect")
                }
            } header: {
                Text("Devices")
            }
            .listRowBackground(DromeTheme.elevated)

            serverSecuritySection

            Section {
                Toggle(isOn: $cloudSyncOn) {
                    Text("Sync with iCloud")
                }
                .tint(DromeTheme.accent)
                .onChange(of: cloudSyncOn) { _, on in CloudSync.shared.setEnabled(on) }
            } header: {
                Text("iCloud")
            } footer: {
                Text("Keeps your settings, Tune Your Taste, skips, podcast subscriptions and episode progress the same on your iPhone, iPad, Mac and Apple TV. Your library, playlists and ratings already sync through your server.")
            }
            .listRowBackground(DromeTheme.elevated)

            Section {
                TextField(companionPlaceholder, text: $wishlistURLText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                Button {
                    saveWishlistURL()
                } label: {
                    Label("Save companion URL", systemImage: "checkmark.circle")
                }
                if let savedMessage {
                    Text(savedMessage)
                        .font(.caption)
                        .foregroundStyle(DromeTheme.accent)
                }
            } header: {
                Text("Wishlist companion")
            } footer: {
                Text("Keeps your wishlist and powers karaoke, lyrics extras, handoff and recommendations. Made for you daypart + Daily Mixes run on-device without this.")
            }
            .listRowBackground(DromeTheme.elevated)
        }
        .settingsListPage()
        .navigationTitle("Connections")
        .onAppear {
            wishlistURLText = session.account.wishlistURL?.absoluteString ?? ""
        }
    }

    @ViewBuilder
    private var serverSecuritySection: some View {
        let server = session.account.serverURL
        let host = server.host ?? ""
        let risk = ServerURLNormalization.cleartextRisk(server)
        let _ = pinRevision
        let pin = session.account.allowSelfSigned && !host.isEmpty
            ? CertificatePins.pin(forHost: host) : nil
        Section {
            HStack(spacing: 14) {
                Image(systemName: risk == .encrypted ? "lock.fill" : "lock.open.fill")
                    .foregroundStyle(risk == .internet ? Color.orange : DromeTheme.accent)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(risk == .encrypted ? "Encrypted connection" : "Unencrypted connection")
                        .foregroundStyle(.white)
                    Text(server.absoluteString)
                        .font(.caption)
                        .foregroundStyle(DromeTheme.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .accessibilityElement(children: .combine)

            Toggle(isOn: Binding(
                get: { session.account.allowSelfSigned },
                set: { newValue in
                    var account = session.account
                    account.allowSelfSigned = newValue
                    if !newValue, let host = account.serverURL.host {
                        CertificatePins.forget(host: host)
                    }
                    env.accounts.update(account)
                    env.activate(account)
                    pinRevision += 1
                }
            )) {
                Text("Allow self-signed certificate")
            }
            .tint(DromeTheme.accent)

            if session.account.allowSelfSigned && !host.isEmpty && CertificatePins.hadMismatch(host: host) {
                Label("The server showed a different certificate from the saved one, so Boop refused it.",
                      systemImage: "exclamationmark.shield.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            if let pin {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Saved certificate (SHA-256)")
                        .font(.caption)
                        .foregroundStyle(DromeTheme.muted)
                    Text(CertificatePinPolicy.display(pin))
                        .font(.caption2.monospaced())
                        .foregroundStyle(.white.opacity(0.8))
                        .textSelection(.enabled)
                }
            }

            if session.account.allowSelfSigned && !host.isEmpty
                && (pin != nil || CertificatePins.hadMismatch(host: host)) {
                Button(role: .destructive) {
                    CertificatePins.forget(host: host)
                    pinRevision += 1
                } label: {
                    Text("Forget saved certificate")
                }
            }
        } header: {
            Text("Server security")
        } footer: {
            Text(serverSecurityFooter(risk))
        }
        .listRowBackground(DromeTheme.elevated)
    }

    private func serverSecurityFooter(_ risk: ServerURLNormalization.CleartextRisk) -> String {
        var parts: [String] = []
        switch risk {
        case .internet:
            parts.append("This server address uses http://, so your sign-in and what you play cross the internet unencrypted. Switch the server to https:// if you can.")
        case .localNetwork:
            parts.append("This server address uses http://. That's usual on a home network, but anyone on the same network could read your sign-in.")
        case .encrypted:
            break
        }
        parts.append("Allow self-signed certificates only for a server you run yourself. Boop saves the certificate it sees first and refuses any other, so if you replace your server's certificate, forget the saved one here.")
        return parts.joined(separator: " ")
    }

    private func row(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .foregroundStyle(DromeTheme.accent)
                .frame(width: 28)
            Text(title)
                .foregroundStyle(.white)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.28))
        }
    }

    private func saveWishlistURL() {
        var account = session.account
        let trimmed = wishlistURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            account.wishlistURL = nil
        } else {
            guard let url = ServerURLNormalization.normalize(trimmed) else {
                savedMessage = "Invalid URL"
                return
            }
            account.wishlistURL = url
        }
        env.accounts.update(account)
        env.activate(account)
        savedMessage = "Saved"
    }
}
