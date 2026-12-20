import SwiftUI

/// Now Playing for iPad and Mac: the cover large on the left over a wash of
/// its colour, lyrics (or Up Next) beside it. The transport stays in the
/// player bar below, so nothing is drawn twice. Narrow windows stack the two.
/// Layout after Aura's `MacNowPlayingView` and its iPad landscape player
/// (adrbn/aura, GPL-3.0), with Boop's lyrics and queue.
struct WideNowPlayingView: View {
    enum Panel: String, CaseIterable, Identifiable {
        case lyrics = "Lyrics"
        case queue = "Up Next"
        var id: String { rawValue }
    }

    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var ratings: RatingsStore
    @Environment(\.dromeAccent) private var accent
    @Binding var panel: Panel
    var close: () -> Void

    @State private var wishAdding = false
    @State private var wishAdded: Set<String> = []
    @State private var wishMessage: String?

    var body: some View {
        GeometryReader { geo in
            let sideBySide = geo.size.width >= 820
            ZStack {
                DromeTheme.background
                if let song = player.current?.song {
                    ArtworkCanvas(
                        coverURL: session.artworkURL(for: song, size: 300),
                        cacheKey: song.albumId ?? song.id,
                        height: geo.size.height)
                        .opacity(0.85)
                    if sideBySide {
                        HStack(alignment: .center, spacing: 44) {
                            artColumn(song, side: min(geo.size.height - 220, geo.size.width * 0.36))
                                .frame(width: geo.size.width * 0.40)
                            panelColumn(song)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .padding(.horizontal, 48)
                        .padding(.top, 72)
                        .padding(.bottom, 20)
                    } else {
                        VStack(spacing: 18) {
                            artColumn(song, side: min(geo.size.width * 0.5, geo.size.height * 0.32))
                            panelColumn(song)
                        }
                        .padding(.horizontal, 28)
                        .padding(.top, 64)
                        .padding(.bottom, 12)
                    }
                } else {
                    Text("Nothing is playing")
                        .font(DromeTheme.sectionFont)
                        .foregroundStyle(DromeTheme.muted)
                }
            }
            .overlay(alignment: .topLeading) { closeButton }
        }
        .accessibilityAddTraits(.isModal)
    }

    private var closeButton: some View {
        WideCloseButton(label: "Close Now Playing", action: close)
    }

    private func artColumn(_ song: Song, side: CGFloat) -> some View {
        let edge = max(side, 160)
        return VStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: DromeTheme.Radius.hero, style: .continuous)
                    .fill(DromeTheme.elevated)
                RemoteImage(url: session.artworkURL(for: song, size: 1000), holdImageWhileLoading: true)
            }
            .frame(width: edge, height: edge)
            .clipShape(RoundedRectangle(cornerRadius: DromeTheme.Radius.hero, style: .continuous))
            .shadow(color: .black.opacity(0.45), radius: 30, y: 14)

            VStack(spacing: 4) {
                // Title and album open the album, the artist opens the
                // artist, as on the phone's Now Playing.
                Button { openAlbum(song) } label: {
                    Text(song.title.isEmpty ? "Unknown Title" : song.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(DromeTheme.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
                .buttonStyle(.plain)
                .disabled(SongNavigation.albumRoute(for: song) == nil)
                .help("Go to Album")
                Button { openArtist(song) } label: {
                    Text(song.displayArtist)
                        .font(.headline)
                        .foregroundStyle(DromeTheme.muted)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .help("Go to Artist")
                if let album = song.album, !album.isEmpty {
                    Button { openAlbum(song) } label: {
                        Text(album)
                            .font(.subheadline)
                            .foregroundStyle(DromeTheme.muted.opacity(0.8))
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .disabled(SongNavigation.albumRoute(for: song) == nil)
                    .help("Go to Album")
                }
                HStack(spacing: 10) {
                    StarRatingControl(rating: ratings.rating(for: song), size: 20) {
                        ratings.setRating($0, for: song)
                    }
                    .help("Rate this song")
                    if song.isPreview, session.wishlist != nil {
                        wishlistButton(song)
                    }
                }
                .padding(.top, 6)
                if let message = wishMessage {
                    Text(message)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DromeTheme.muted)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: edge + 40)
        }
    }


    // MARK: - Album, artist, wishlist

    private func openAlbum(_ song: Song) {
        guard let route = SongNavigation.albumRoute(for: song) else { return }
        LibraryRouteBridge.open(.album(route))
    }

    private func openArtist(_ song: Song) {
        guard let route = SongNavigation.artistRoutes(for: song).first ?? SongNavigation.artistRoute(for: song)
        else { return }
        LibraryRouteBridge.open(.artist(route))
    }

    /// A thirty-second preview isn't in the library: + wishes for it.
    private func wishlistButton(_ song: Song) -> some View {
        let added = wishAdded.contains(song.id)
        return Button {
            Task { await addToWishlist(song) }
        } label: {
            Group {
                if wishAdding {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: added ? "checkmark.circle.fill" : "plus.circle")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(added ? accent : DromeTheme.ink)
                }
            }
            .frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
        .disabled(wishAdding || added || song.wishlistSpotifyURL == nil)
        .help(added ? "On your wishlist" : "Add to Wishlist")
        .accessibilityLabel(added ? "Added to Wishlist" : "Add to Wishlist")
    }

    private func addToWishlist(_ song: Song) async {
        guard let link = song.wishlistSpotifyURL, let wishlist = session.wishlist else { return }
        wishAdding = true
        defer { wishAdding = false }
        do {
            _ = try await wishlist.add(spotifyLink: link)
            wishAdded.insert(song.id)
            showWishMessage("Added to Wishlist")
        } catch {
            showWishMessage(CompanionNetworkError.shortReason(for: error))
        }
    }

    private func showWishMessage(_ text: String) {
        withAnimation { wishMessage = text }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if wishMessage == text { withAnimation { wishMessage = nil } }
        }
    }

    private func panelColumn(_ song: Song) -> some View {
        VStack(spacing: 12) {
            Picker("Show", selection: $panel) {
                ForEach(Panel.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 260)
            // Karaoke (vocals removed) sits beside the picker on Lyrics, as
            // on the phone; it was missing here, so iPad and Mac had no way
            // to start it.
            .frame(maxWidth: .infinity)
            .overlay(alignment: .trailing) {
                if panel == .lyrics {
                    SingAlongToggle(controller: session.singAlong)
                        .help("Karaoke: play this song with the vocals removed")
                }
            }

            Group {
                switch panel {
                case .lyrics:
                    LyricsView(song: song)
                        .environment(\.lyricsVisible, true)
                        .id(song.id)
                        .overlay(alignment: .top) {
                            VStack(spacing: 6) {
                                SingAlongStatusBanner(controller: session.singAlong)
                                SingAlongVocalControl(controller: session.singAlong)
                            }
                        }
                case .queue:
                    QueueView(embedded: true, transparent: true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: DromeTheme.Radius.lg, style: .continuous))
        }
    }
}

/// Up Next as a pane on the right of the window, as the sidebar is on the
/// left: it slides in from the queue button and the page narrows beside it.
struct WideQueuePanel: View {
    var close: () -> Void

    var body: some View {
        QueueView(embedded: true, paneTitle: "Up Next", closePane: close)
            .background(DromeTheme.background)
            .overlay(alignment: .leading) {
                Rectangle().fill(DromeTheme.divider).frame(width: 1)
            }
    }
}

/// The chevron that closes a full player or player sheet in the sidebar
/// layout, on Esc too. Phones swipe these away; a window needs a button.
struct WideCloseButton: View {
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.down")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(DromeTheme.ink)
                .frame(width: 36, height: 36)
                .background(DromeTheme.elevated2.opacity(0.85), in: Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .help(label)
        .accessibilityLabel(label)
        .padding(.leading, 20)
        .padding(.top, 18)
    }
}
