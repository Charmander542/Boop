#if os(iOS) || os(macOS)
import Foundation

/// Keyboard and menu playback (Space, ⌘← / ⌘→, the Mac's Playback menu) for
/// whatever is actually playing. Music stays loaded and paused under a
/// podcast or book, so sending these to the music player alone used to play
/// the paused song instead.
@MainActor
enum ActivePlayback {
    static var kind: MiniPlayerKind {
        guard let env = AppEnvironment.shared, let session = env.session else { return .none }
        return MiniPlayerKind.resolve(
            hasMusicCurrent: session.player.current != nil,
            hasPodcastEpisode: env.podcastPlayer.currentEpisode != nil,
            hasAudiobook: session.audiobookPlayer.loaded != nil,
            hasRadio: session.radio.current != nil,
            hasMeditation: session.meditationPlayer.session != nil)
    }

    static var isPlaying: Bool {
        guard let env = AppEnvironment.shared, let session = env.session else { return false }
        switch kind {
        case .music: return session.player.isPlaying
        case .podcast: return env.podcastPlayer.isPlaying
        case .audiobook: return session.audiobookPlayer.isPlaying
        case .radio: return session.radio.isPlaying
        case .meditation: return session.meditationPlayer.isPlaying
        case .none: return false
        }
    }

    /// Spoken audio skips by its own interval; radio has nothing to skip.
    static var skipsTime: Bool {
        switch kind {
        case .podcast, .audiobook, .meditation: return true
        default: return false
        }
    }

    static var canSkip: Bool { kind != .none && kind != .radio }

    static func playPause() {
        guard let env = AppEnvironment.shared, let session = env.session else { return }
        switch kind {
        case .music: session.player.playPause()
        case .podcast: env.podcastPlayer.playPause()
        case .audiobook: session.audiobookPlayer.playPause()
        case .radio: session.radio.playPause()
        case .meditation: session.meditationPlayer.playPause()
        case .none: break
        }
    }

    static func forward() {
        guard let env = AppEnvironment.shared, let session = env.session else { return }
        switch kind {
        case .music: session.player.next()
        case .podcast: env.podcastPlayer.skipForward()
        case .audiobook: session.audiobookPlayer.skipForward()
        case .meditation: session.meditationPlayer.skipForward()
        case .radio, .none: break
        }
    }

    static func back() {
        guard let env = AppEnvironment.shared, let session = env.session else { return }
        switch kind {
        case .music: session.player.previous()
        case .podcast: env.podcastPlayer.skipBackward()
        case .audiobook: session.audiobookPlayer.skipBackward()
        case .meditation: session.meditationPlayer.skipBackward()
        case .radio, .none: break
        }
    }
}
#endif
