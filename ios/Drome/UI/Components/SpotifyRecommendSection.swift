import SwiftUI

/// Button that reveals popular Spotify tracks matching an artist/album query,
/// filtered to ones that don't already look like they're in the local library.
struct SpotifyMissingTracksSection: View {
    /// Shown on the disclosure button.
    var buttonTitle: String = "Find popular songs you don't have"
    /// Spotify search query (e.g. `artist:"Radiohead"` or `album:"OK Computer" artist:Radiohead`).
    let query: String
    /// Local tracks used to filter out songs already owned.
    let ownedSongs: [Song]
    /// When set, the artist's most-played tracks on Deezer lead the list and
    /// the Spotify search fills in after them.
    var deezerArtist: String? = nil

    @EnvironmentObject private var session: AppSession
    @Environment(\.dromeAccent) private var dromeAccent

    @State private var hits: [SpotifySearchHit] = []
    @State private var added = Set<String>()
    @State private var adding = Set<String>()
    @State private var isLoading = false
    @State private var didLoad = false
    @State private var error: String?
    /// Per-row add failures — never wipe the whole recommend list.
    @State private var addError: String?
    @State private var isExpanded = false

    var body: some View {
        Group {
            if session.wishlist == nil {
                EmptyView()
            } else {
                Section {
                    if !isExpanded {
                        Button {
                            isExpanded = true
                            Task { await loadIfNeeded() }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "sparkles")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(dromeAccent)
                                    .frame(width: 28, alignment: .center)
                                Text(buttonTitle)
                                    .font(DromeTheme.rowTitle)
                                    .foregroundStyle(.white)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.white.opacity(0.45))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 13)
                            .background(
                                dromeAccent.opacity(0.14),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets(
                            top: 10,
                            leading: DromeTheme.Space.screen,
                            bottom: 10,
                            trailing: DromeTheme.Space.screen))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    } else if isLoading {
                        HStack(spacing: 12) {
                            ProgressView()
                                .tint(dromeAccent)
                            Text(deezerArtist == nil ? "Checking Spotify…" : "Checking Deezer and Spotify…")
                                .foregroundStyle(DromeTheme.muted)
                        }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    } else if let error {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(error)
                                .font(.subheadline)
                                .foregroundStyle(.red)
                            Button("Try Again") {
                                didLoad = false
                                Task { await loadIfNeeded() }
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(dromeAccent)
                            .buttonStyle(.borderless)
                        }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    } else if hits.isEmpty {
                        Text("Nothing missing — top matches look like tracks you already have.")
                            .font(.subheadline)
                            .foregroundStyle(DromeTheme.muted)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    } else {
                        if let addError {
                            Text(addError)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        }
                        ForEach(hits) { hit in
                            hitRow(hit)
                                .listRowInsets(EdgeInsets(
                                    top: 6,
                                    leading: DromeTheme.Space.screen,
                                    bottom: 6,
                                    trailing: DromeTheme.Space.screen))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        }
                    }
                }
                .listSectionSeparator(.hidden)
            }
        }
    }

    private func hitRow(_ hit: SpotifySearchHit) -> some View {
        HStack(spacing: 12) {
            AsyncImage(url: URL(string: hit.coverUrl)) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                default:
                    Color(white: 0.16)
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            Text(hit.title)
                .font(DromeTheme.rowTitle)
                .foregroundStyle(.white)
                .lineLimit(1)

            Spacer(minLength: 0)
            Button {
                Task { await add(hit) }
            } label: {
                Group {
                    if adding.contains(hit.id) {
                        ProgressView()
                            .tint(dromeAccent)
                    } else if added.contains(hit.id) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(dromeAccent)
                    } else {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(dromeAccent)
                    }
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            // `.plain` often swallows taps inside List rows; Wishlist uses borderless.
            .buttonStyle(.borderless)
            .disabled(adding.contains(hit.id) || added.contains(hit.id))
            .accessibilityLabel(added.contains(hit.id) ? "Added to Wishlist" : "Add to Wishlist")
        }
        .contentShape(Rectangle())
        .onTapGesture {
            Task { await playPreview(hit) }
        }
    }

    private func playPreview(_ hit: SpotifySearchHit) async {
        let fromDeezer = hit.spotifyId.hasPrefix("deezer-")
        let link: String? = !hit.spotifyUrl.isEmpty ? hit.spotifyUrl
            : (fromDeezer ? nil : "https://open.spotify.com/track/\(hit.spotifyId)")
        guard let song = await DeezerCatalog.previewSong(
            title: hit.title,
            artist: hit.artist,
            album: hit.album,
            coverURL: hit.coverUrl.isEmpty ? nil : hit.coverUrl,
            spotifyURL: link,
            spotifyId: fromDeezer ? nil : hit.spotifyId)
        else { return }
        session.player.play(
            [song], startAt: 0,
            context: PlaybackContext(label: "Preview", kind: .search))
        NowPlayingPresenter.open()
    }

    private func loadIfNeeded() async {
        guard !didLoad, let wishlist = session.wishlist else { return }
        didLoad = true
        isLoading = true
        error = nil
        addError = nil
        defer { isLoading = false }

        let owned = Self.ownedKeys(from: ownedSongs)
        async let top = deezerTopHits()
        async let spotify = spotifySearch(wishlist)
        let deezerHits = await top
        let spotifyResult = await spotify

        var spotifyHits: [SpotifySearchHit] = []
        switch spotifyResult {
        case .success(let raw):
            spotifyHits = raw.filter { $0.kind == "track" || $0.kind.isEmpty }
            // An artist search also returns songs the artist only features on.
            if let name = deezerArtist {
                let wanted = LibraryMatcher.normalize(name)
                spotifyHits = spotifyHits.filter { LibraryMatcher.normalize($0.artist).contains(wanted) }
            }
        case .failure(let failure):
            // Deezer alone is still worth showing.
            if deezerHits.isEmpty {
                self.error = CompanionNetworkError.shortReason(for: failure)
                return
            }
        }

        // Deezer's popularity order first, then Spotify's extras; one row per song.
        var seen = Set<String>()
        hits = (deezerHits + spotifyHits).filter { hit in
            guard !Self.looksOwned(hit, owned: owned) else { return false }
            return seen.insert(LibraryMatcher.normalize(hit.title)).inserted
        }
        .prefix(deezerArtist == nil ? 10 : 25)
        .map { $0 }
    }

    private func spotifySearch(_ wishlist: DromeWishlistClient) async -> Result<[SpotifySearchHit], Error> {
        do {
            return .success(try await wishlist.searchSpotify(
                query: query, limit: 10))
        } catch {
            return .failure(error)
        }
    }

    /// Deezer top tracks as hits. Their `spotifyId` is "deezer-<id>" until a
    /// tap finds the Spotify track to wish for.
    private func deezerTopHits() async -> [SpotifySearchHit] {
        guard let name = deezerArtist else { return [] }
        return await DeezerCatalog.artistTopTracks(name: name).map { track in
            SpotifySearchHit(
                kind: "track", spotifyId: "deezer-\(track.id)", spotifyUrl: "",
                title: track.title, artist: track.artist, album: track.album,
                coverUrl: track.coverURL)
        }
    }

    /// The Spotify link for a hit, looking a Deezer one up by ISRC (then by
    /// title and artist) first.
    private func spotifyLink(for hit: SpotifySearchHit, wishlist: DromeWishlistClient) async throws -> String? {
        let url = hit.spotifyUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !url.isEmpty { return url }
        guard hit.spotifyId.hasPrefix("deezer-") else {
            return hit.spotifyId.isEmpty ? nil : "https://open.spotify.com/track/\(hit.spotifyId)"
        }
        let wantedTitle = LibraryMatcher.normalize(hit.title)
        func link(_ found: SpotifySearchHit) -> String {
            found.spotifyUrl.isEmpty ? "https://open.spotify.com/track/\(found.spotifyId)" : found.spotifyUrl
        }
        if let deezerID = Int(hit.spotifyId.dropFirst("deezer-".count)),
           let isrc = await DeezerCatalog.isrc(trackID: deezerID),
           let found = try await wishlist.searchSpotify(query: "isrc:\(isrc)", limit: 3)
               .first(where: { !$0.spotifyId.isEmpty }) {
            return link(found)
        }
        let byName = try await wishlist.searchSpotify(
            query: "track:\"\(hit.title)\" artist:\"\(hit.artist)\"", limit: 5)
        return byName.first { LibraryMatcher.normalize($0.title) == wantedTitle && !$0.spotifyId.isEmpty }
            .map(link)
    }

    private func add(_ hit: SpotifySearchHit) async {
        guard let wishlist = session.wishlist else {
            addError = "Connect the wishlist companion to add tracks."
            return
        }
        guard !adding.contains(hit.id), !added.contains(hit.id) else { return }

        adding.insert(hit.id)
        addError = nil
        defer { adding.remove(hit.id) }

        do {
            guard let link = try await spotifyLink(for: hit, wishlist: wishlist) else {
                addError = "Couldn't find “\(hit.title)” on Spotify."
                return
            }
            _ = try await wishlist.add(spotifyLink: link)
            added.insert(hit.id)
        } catch {
            addError = CompanionNetworkError.shortReason(for: error)
        }
    }

    // MARK: - Ownership matching

    private static func ownedKeys(from songs: [Song]) -> Set<String> {
        LibraryMatcher.ownedKeys(from: songs)
    }

    private static func looksOwned(_ hit: SpotifySearchHit, owned: Set<String>) -> Bool {
        LibraryMatcher.looksOwned(hit, owned: owned)
    }
}


/// Back-compat alias for older call sites.
typealias SpotifyRecommendSection = SpotifyMissingTracksSection
