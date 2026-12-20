import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The transport across the foot of the iPad / Mac window: what's playing on
/// the left (click it for Now Playing), the controls and the scrubber in the
/// middle, lyrics and Up Next on the right. It belongs to the window, not to
/// a page, so it stays put while pages push and pop. After Aura's
/// `MacPlayerBar` (adrbn/aura, GPL-3.0), in Boop's colours.
struct WidePlayerBar: View {
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var clock: PlaybackClock
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var ratings: RatingsStore
    @EnvironmentObject private var sleepTimer: SleepTimerController
    @Environment(\.dromeAccent) private var accent

    var nowPlayingShown: Bool
    var queueShown: Bool
    var openNowPlaying: () -> Void
    var openLyrics: () -> Void
    var toggleQueue: () -> Void

    /// The scrubber's value while it's being dragged; nil follows the clock.
    @State private var scrubbing: Double?
    /// The phone player's More sheet (Instant Mix, station steering, album /
    /// artist, playlist, download, share, Jam, rotation, autoplay), the
    /// equalizer and the sleep timer, all reachable from the bar.
    @State private var showMore = false
    @State private var showAddToPlaylist = false
    @State private var showEqualizer = false
    @State private var showSleepTimer = false
    @State private var showConnect = false

    /// Tall enough that the play button and scrubber don't crowd the top edge.
    static let height: CGFloat = 96

    private var remote: Bool { session.connect?.isRemote == true }

    private var playing: Bool {
        remote ? session.connect?.remoteSession?.isPlaying == true : player.isPlaying
    }

    var body: some View {
        HStack(spacing: 16) {
            nowPlaying
                .frame(minWidth: 150, idealWidth: 260, maxWidth: 320, alignment: .leading)
                .layoutPriority(1)
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                transport
                scrubber
            }
            .padding(.top, 4)
            .frame(minWidth: 260, idealWidth: 480, maxWidth: 560)
            .layoutPriority(2)
            Spacer(minLength: 0)
            trailing
                .frame(minWidth: 200, idealWidth: 300, maxWidth: 360, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .frame(height: Self.height)
        .background(DromeTheme.elevated.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(DromeTheme.divider).frame(height: 1)
        }
        .sheet(isPresented: $showMore) {
            if let song = player.current?.song {
                NowPlayingMoreSheet(song: song, isPresented: $showMore) {
                    showAddToPlaylist = true
                }
                .dromeSession(session)
                .macSheetSize(width: 420, height: 640)
            }
        }
        .sheet(isPresented: $showAddToPlaylist) {
            if let song = player.current?.song {
                NavigationStack {
                    AddToPlaylistView(song: song)
                        .dromeSession(session)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                DromeSheetCloseButton { showAddToPlaylist = false }
                            }
                        }
                        .tint(.white)
                }
                .preferredColorScheme(.dark)
                .macSheetSize()
            }
        }
        .sheet(isPresented: $showEqualizer) {
            NavigationStack {
                EqualizerSheet(detent: .constant(.large))
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            DromeSheetCloseButton { showEqualizer = false }
                        }
                    }
            }
            .preferredColorScheme(.dark)
            .macSheetSize(width: 560, height: 680)
        }
        .sheet(isPresented: $showConnect) {
            AudioOutputSheet()
                .environmentObject(session)
        }
        .sheet(isPresented: $showSleepTimer) {
            SleepTimerSheet(onSet: { _ in }, onCleared: {})
                .environmentObject(sleepTimer)
                #if os(macOS)
                .macSheetSize(width: 440, height: 620)
                #else
                .sleepSheetPresentation()
                #endif
        }
    }

    // MARK: - What's playing

    @ViewBuilder
    private var nowPlaying: some View {
        if let song = player.current?.song {
            HStack(spacing: 12) {
                Button(action: openNowPlaying) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(DromeTheme.elevated2)
                        RemoteImage(url: session.artworkURL(for: song, size: 160), holdImageWhileLoading: true)
                    }
                    .frame(width: 54, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Show Now Playing")
                .accessibilityLabel("\(song.title), \(song.displayArtist)")
                .accessibilityHint("Opens Now Playing")
                .accessibilityIdentifier("boop.bar.open")
                VStack(alignment: .leading, spacing: 1) {
                    Button(action: openNowPlaying) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(song.title.isEmpty ? "Unknown Title" : song.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(DromeTheme.ink)
                                    .lineLimit(1)
                                ratingBadge(for: song)
                            }
                            Text(song.displayArtist)
                                .font(.caption)
                                .foregroundStyle(DromeTheme.muted)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Show Now Playing")
                    .accessibilityHidden(true)
                    // Stars sit outside the Now Playing buttons so a click
                    // rates the song instead of opening the player.
                    StarRatingControl(rating: ratings.rating(for: song), size: 11, spacing: 1) {
                        ratings.setRating($0, for: song)
                    }
                    .padding(.leading, -5)
                    .help("Rate this song")
                }
                Spacer(minLength: 0)
            }
        } else {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(DromeTheme.elevated2)
                    .frame(width: 54, height: 54)
                    .overlay {
                        BoopMark().fill(DromeTheme.muted.opacity(0.5)).padding(14)
                    }
                Text("Not playing")
                    .font(.subheadline)
                    .foregroundStyle(DromeTheme.muted)
            }
        }
    }

    /// The song's rating as a small "★ 4" beside its title, tinted like the
    /// stars; nothing when it's unrated.
    @ViewBuilder
    private func ratingBadge(for song: Song) -> some View {
        let rating = min(5, max(0, ratings.rating(for: song)))
        if rating > 0 {
            HStack(spacing: 2) {
                Image(systemName: "star.fill")
                    .font(.system(size: 9, weight: .bold))
                Text("\(rating)")
                    .font(.caption.weight(.bold).monospacedDigit())
            }
            .foregroundStyle(RatingStyle.color(for: rating))
            .fixedSize()
            .accessibilityLabel("\(rating) of 5 stars")
        }
    }

    // MARK: - Transport

    private var transport: some View {
        HStack(spacing: 22) {
            Button {
                player.shuffleMode = player.shuffleMode == .off ? .smart : .off
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(player.shuffleMode == .off ? DromeTheme.muted : accent)
            }
            .help(player.shuffleMode == .off ? "Shuffle" : "Shuffle is on")
            .accessibilityLabel("Shuffle")
            .accessibilityValue(player.shuffleMode == .off ? "Off" : "On")

            Button {
                if remote {
                    Task { await session.connect?.sendRemote(ConnectCommandType.previous) }
                } else {
                    player.previous()
                }
            } label: {
                Image(systemName: "backward.fill").font(.system(size: 18, weight: .semibold))
            }
            .help("Previous")
            .accessibilityLabel("Previous")

            Button {
                if remote {
                    Task {
                        await session.connect?.sendRemote(playing ? ConnectCommandType.pause : ConnectCommandType.play)
                    }
                } else {
                    player.playPause()
                }
            } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 38, height: 38)
                    .background(DromeTheme.ink, in: Circle())
            }
            .help(playing ? "Pause" : "Play")
            .accessibilityLabel(playing ? "Pause" : "Play")
            .accessibilityIdentifier("boop.bar.play")

            Button {
                if remote {
                    Task { await session.connect?.sendRemote(ConnectCommandType.next) }
                } else {
                    player.next()
                }
            } label: {
                Image(systemName: "forward.fill").font(.system(size: 18, weight: .semibold))
            }
            .help("Next")
            .accessibilityLabel("Next")

            Button {
                player.cycleRepeatMode()
            } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(player.repeatMode == .off ? DromeTheme.muted : accent)
            }
            .help("Repeat")
            .accessibilityLabel("Repeat")
            .accessibilityValue(repeatDescription)
        }
        .buttonStyle(.plain)
        .foregroundStyle(DromeTheme.ink)
        .disabled(player.current == nil)
    }

    private var repeatDescription: String {
        switch player.repeatMode {
        case .off: return "Off"
        case .all: return "All"
        case .one: return "One"
        }
    }

    // MARK: - Scrubber

    private var scrubber: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let duration = max(clock.duration, 0)
            let elapsed = min(scrubbing ?? clock.displayElapsed(at: context.date), max(duration, 0))
            HStack(spacing: 8) {
                Text(Self.time(elapsed))
                    .frame(width: 44, alignment: .trailing)
                Slider(
                    value: Binding(
                        get: { elapsed },
                        set: { scrubbing = $0 }
                    ),
                    in: 0...max(duration, 1),
                    onEditingChanged: { editing in
                        guard !editing, let target = scrubbing else { return }
                        player.seek(to: target)
                        scrubbing = nil
                    }
                )
                .controlSize(.small)
                .tint(DromeTheme.ink)
                .disabled(player.current == nil || duration <= 0)
                .accessibilityLabel("Position")
                Text(Self.time(duration))
                    .frame(width: 44, alignment: .leading)
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(DromeTheme.muted)
        }
    }

    static func time(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    // MARK: - Lyrics, queue, output

    private var trailing: some View {
        HStack(spacing: 16) {
            songPanels
            playerTools
            // Speakers, headphones and AirPlay: the system's own picker, live
            // with nothing playing too.
            if session.connect != nil {
                // Boop Connect (play on your other devices) plus AirPlay.
                Button { showConnect = true } label: {
                    Image(systemName: remote ? "hifispeaker.and.appletv.fill" : "hifispeaker.and.appletv")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(remote ? accent : DromeTheme.ink)
                }
                .buttonStyle(.plain)
                .help(remote ? "Playing on another device" : "Play on another device or AirPlay")
                .accessibilityLabel("Devices and audio output")
                .accessibilityIdentifier("boop.bar.connect")
            } else {
                AirPlayRoutePicker(tintColor: UIColor(DromeTheme.ink), activeTintColor: UIColor(accent))
                    .frame(width: 26, height: 26)
                    .help("AirPlay and audio output")
                    .accessibilityLabel("Audio output")
            }
        }
    }

    /// Sleep timer, equalizer and More: the phone player's extras.
    private var playerTools: some View {
        HStack(spacing: 16) {
            Button { showSleepTimer = true } label: {
                Image(systemName: sleepTimer.isActive ? "moon.fill" : "moon.zzz")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(sleepTimer.isActive ? accent : DromeTheme.ink)
            }
            .help(sleepTimer.isActive ? "Sleep timer is on" : "Sleep timer")
            .accessibilityLabel(sleepTimer.isActive ? "Sleep timer active" : "Sleep timer")
            .accessibilityIdentifier("boop.bar.sleep")

            Button { showEqualizer = true } label: {
                Image(systemName: "slider.vertical.3")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DromeTheme.ink)
            }
            .help("Equalizer")
            .accessibilityLabel("Equalizer")
            .accessibilityIdentifier("boop.bar.equalizer")

            Button { showMore = true } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(DromeTheme.ink)
            }
            .help("More: Instant Mix, add to playlist, download, share…")
            .accessibilityLabel("More")
            .accessibilityIdentifier("boop.bar.more")
            .disabled(player.current == nil)
        }
        .buttonStyle(.plain)
    }

    private var songPanels: some View {
        HStack(spacing: 16) {
            Button(action: openLyrics) {
                Image(systemName: "quote.bubble")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(nowPlayingShown ? accent : DromeTheme.ink)
            }
            .help("Lyrics")
            .accessibilityLabel("Lyrics")

            Button(action: toggleQueue) {
                Image(systemName: "list.bullet")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(queueShown ? accent : DromeTheme.ink)
            }
            .help(queueShown ? "Hide Up Next" : "Up Next")
            .accessibilityLabel("Up Next")
            .accessibilityValue(queueShown ? "Shown" : "Hidden")
        }
        .buttonStyle(.plain)
        .disabled(player.current == nil)
    }
}
