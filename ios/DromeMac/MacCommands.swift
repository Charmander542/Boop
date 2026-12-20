import AppKit
import SwiftUI

/// The Mac menu bar: a Playback menu with Music's shortcuts, the window's
/// panes and sidebar rows in View (⌘1 … ⌘9), Settings on ⌘, opening the
/// sidebar's Settings page, and no "New Window" (Boop has one).
struct BoopCommands: Commands {
    @ObservedObject var env: AppEnvironment

    var body: some Commands {
        CommandGroup(replacing: .newItem) {}
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                NotificationCenter.default.post(name: .boopOpenSettings, object: nil)
            }
            .keyboardShortcut(",", modifiers: .command)
        }
        CommandGroup(after: .sidebar) {
            Divider()
            Button("Now Playing") { NowPlayingPresenter.open() }
                .keyboardShortcut("l", modifiers: .command)
                .disabled(env.session == nil)
            Button("Up Next") {
                NotificationCenter.default.post(name: .boopToggleUpNext, object: nil)
            }
            .keyboardShortcut("u", modifiers: [.command, .option])
            .disabled(env.session == nil)
            Divider()
            ForEach(WideSection.allCases.filter { $0.shortcutDigit != nil }) { section in
                Button(section.title) {
                    NotificationCenter.default.post(name: .boopOpenSection, object: section.rawValue)
                }
                .keyboardShortcut(KeyEquivalent(section.shortcutDigit!), modifiers: .command)
                .disabled(env.session == nil)
            }
        }
        CommandMenu("Playback") {
            if let session = env.session {
                PlaybackMenuItems(player: session.player, podcast: env.podcastPlayer,
                                  audiobook: session.audiobookPlayer, radio: session.radio,
                                  meditation: session.meditationPlayer)
            } else {
                Button("Play") {}.disabled(true)
            }
        }
    }
}

/// Acts on whatever is playing: music, or a podcast, book, station or
/// meditation (`ActivePlayback`). The players are observed only so the
/// titles and enabled states follow along.
private struct PlaybackMenuItems: View {
    @ObservedObject var player: PlayerEngine
    @ObservedObject var podcast: PodcastPlayer
    @ObservedObject var audiobook: AudiobookPlayer
    @ObservedObject var radio: RadioPlayer
    @ObservedObject var meditation: MeditationPlayer

    var body: some View {
        let kind = ActivePlayback.kind
        let skipsTime = ActivePlayback.skipsTime
        // Space plays and pauses too (MacSpaceKey), except while typing.
        Button(ActivePlayback.isPlaying ? "Pause" : "Play") { ActivePlayback.playPause() }
            .disabled(kind == .none)
        Button(skipsTime ? "Skip Forward" : "Next") { ActivePlayback.forward() }
            .keyboardShortcut(.rightArrow, modifiers: .command)
            .disabled(!ActivePlayback.canSkip)
        Button(skipsTime ? "Skip Back" : "Previous") { ActivePlayback.back() }
            .keyboardShortcut(.leftArrow, modifiers: .command)
            .disabled(!ActivePlayback.canSkip)
        Divider()
        Toggle("Shuffle", isOn: Binding(
            get: { player.shuffleMode != .off },
            set: { player.shuffleMode = $0 ? .smart : .off }))
            .disabled(kind != .music)
        Button(repeatTitle) { player.cycleRepeatMode() }
            .disabled(kind != .music)
    }

    private var repeatTitle: String {
        switch player.repeatMode {
        case .off: return "Repeat: Off"
        case .all: return "Repeat: All"
        case .one: return "Repeat: One"
        }
    }
}

/// Space plays and pauses, as in Music, unless a text field has the keyboard
/// or a sheet is up.
@MainActor
enum MacSpaceKey {
    private static var monitor: Any?

    static func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock)
            guard event.charactersIgnoringModifiers == " ", flags.isEmpty else { return event }
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let window = NSApp.keyWindow,
                      window.attachedSheet == nil,
                      !(window.firstResponder is NSText),
                      ActivePlayback.kind != .none
                else { return false }
                ActivePlayback.playPause()
                return true
            }
            return handled ? nil : event
        }
    }
}
