import SwiftUI

// MARK: - Spotlight chrome

/// Accent ring around a control. Labels are drawn separately so they never
/// resize the control (see `OnboardingCalloutLabel`).
struct OnboardingSpotlightRing<Content: View>: View {
    let isActive: Bool
    let reduceMotion: Bool
    var cornerRadius: CGFloat = 10
    @ViewBuilder var content: () -> Content

    @State private var pulse = false

    var body: some View {
        content()
            .padding(3)
            .background {
                if isActive {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(DromeTheme.accent.opacity(OnboardingTourChrome.highlightFillOpacity))
                }
            }
            .overlay {
                if isActive {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(DromeTheme.accent, lineWidth: OnboardingTourChrome.highlightStroke)
                        .scaleEffect(pulse && !reduceMotion ? 1.04 : 1)
                        .opacity(pulse && !reduceMotion ? 0.55 : 1)
                }
            }
            .onAppear { restartPulse() }
            .onChange(of: isActive) { _, active in
                if active { restartPulse() } else { pulse = false }
            }
            .onChange(of: reduceMotion) { _, _ in restartPulse() }
    }

    private func restartPulse() {
        pulse = false
        guard isActive, !reduceMotion else { return }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            pulse = true
        }
    }
}

/// Fixed-size callout chip — never uses Dynamic Type.
struct OnboardingCalloutLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(DromeTheme.accent, in: Capsule())
            .allowsHitTesting(false)
    }
}

/// Convenience: ring + optional above-layout callout for non-segment controls.
struct OnboardingSpotlight<Content: View>: View {
    let label: String
    let isActive: Bool
    let reduceMotion: Bool
    /// When true, callout sits in a fixed-height slot above the control (no layout jump).
    var overlayCallout: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 4) {
            if overlayCallout {
                ZStack {
                    if isActive {
                        OnboardingCalloutLabel(text: label)
                            .transition(.opacity)
                    }
                }
                .frame(height: 20)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: isActive)
            } else if isActive {
                OnboardingCalloutLabel(text: label)
            }

            OnboardingSpotlightRing(isActive: isActive, reduceMotion: reduceMotion) {
                content()
            }
        }
    }
}

/// Shared tour chrome — keep every page in sync.
enum OnboardingTourChrome {
    // Phone mock canvas
    static let mockWidth: CGFloat = 300
    static let mockHeight: CGFloat = 420
    static let mockCornerRadius: CGFloat = 28
    static let mockBorderOpacity: Double = 0.14
    static let mockBorderWidth: CGFloat = 1
    static let mockShadowRadius: CGFloat = 18
    static let mockShadowY: CGFloat = 10
    static let mockShadowOpacity: Double = 0.45

    // Highlight ring (spotlight)
    static let highlightStroke: CGFloat = 2
    static let highlightFillOpacity: Double = 0.12
    static let highlightCorner: CGFloat = 10

    // Page copy
    static let mockMaxWidth: CGFloat = 320
    static let mockMaxWidthAX: CGFloat = 280
    static let mockMaxHeight: CGFloat = 380
    /// Welcome page uses dead space above the dots for a larger hero.
    static let mockMaxHeightHero: CGFloat = 420
    /// Accent page orb on roomy screens (18 Pro). Short screens clamp lower in OnboardingView.
    static let mockMaxHeightAccent: CGFloat = 220
    static let mockMaxHeightAX: CGFloat = 240
    static let mockHorizontalPadding: CGFloat = 28
    static let mockBottomSpacing: CGFloat = 14
    static let mockBottomSpacingAX: CGFloat = 12
    static let titleBottomSpacing: CGFloat = 8
    static let titleBottomSpacingAX: CGFloat = 6
    static let captionHorizontalPadding: CGFloat = 28

    // Continue CTA
    static let continueCorner: CGFloat = 14
    static let continueVerticalPadding: CGFloat = 16

    // Transitions
    static let pageTransitionX: CGFloat = 18
    // Cover art in player mocks — matches NowPlayingView coverCard radius.
    static let coverCorner: CGFloat = 8
}

enum OnboardingMockDesign {
    /// Intrinsic canvas — mocks always lay out at this size, then scale to fit.
    static let width: CGFloat = OnboardingTourChrome.mockWidth
    static let height: CGFloat = OnboardingTourChrome.mockHeight
}

struct OnboardingPhoneFrame<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        // Cap type inside the mock; sizing/clipping handled by OnboardingScaledPhonePreview.
        content()
            .dynamicTypeSize(...DynamicTypeSize.large)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(DromeTheme.background)
    }
}

/// Renders the phone mock at a fixed design size, then `scaleEffect`s to fit
/// the available frame (aspect-fit) so AX short frames shrink the whole mock
/// — including rings/callouts — instead of clipping highlighted controls.
struct OnboardingScaledPhonePreview<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        Color.clear
            .aspectRatio(
                OnboardingMockDesign.width / OnboardingMockDesign.height,
                contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    let scale = min(
                        geo.size.width / OnboardingMockDesign.width,
                        geo.size.height / OnboardingMockDesign.height)
                    content()
                        .frame(
                            width: OnboardingMockDesign.width,
                            height: OnboardingMockDesign.height)
                        .clipShape(RoundedRectangle(cornerRadius: OnboardingTourChrome.mockCornerRadius, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: OnboardingTourChrome.mockCornerRadius, style: .continuous)
                                .stroke(Color.white.opacity(OnboardingTourChrome.mockBorderOpacity), lineWidth: OnboardingTourChrome.mockBorderWidth)
                        }
                        .scaleEffect(scale)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            }
            .shadow(
                color: .black.opacity(OnboardingTourChrome.mockShadowOpacity),
                radius: OnboardingTourChrome.mockShadowRadius,
                y: OnboardingTourChrome.mockShadowY)
    }
}

struct OnboardingMockTabBar: View {
    var selected: Int
    var dimmed: Bool = false
    var highlightAll: Bool = false
    var reduceMotion: Bool = false

    private let tabs: [(title: String, symbol: String)] = [
        ("Home", "house.fill"),
        ("Search", "magnifyingglass"),
        ("Your Library", "rectangle.stack.fill"),
        ("Podcasts", "headphones"),
    ]

    var body: some View {
        let bar = HStack(spacing: 0) {
            ForEach(Array(tabs.enumerated()), id: \.offset) { index, tab in
                VStack(spacing: 2) {
                    Image(systemName: tab.symbol)
                        .font(.system(size: 12, weight: .semibold))
                    Text(tab.title)
                        .font(.system(size: 6, weight: .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                .foregroundStyle(index == selected ? DromeTheme.accent : DromeTheme.muted)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.top, 5)
        .padding(.bottom, 4)
        .background(DromeTheme.elevated)
        .overlay(alignment: .top) {
            Rectangle().fill(DromeTheme.divider).frame(height: 0.5)
        }
        .opacity(dimmed && !highlightAll ? 0.4 : 1)

        if highlightAll {
            // Inset so the spotlight ring isn't clipped by the phone-frame corners.
            OnboardingSpotlight(
                label: "Tabs",
                isActive: true,
                reduceMotion: reduceMotion,
                overlayCallout: true
            ) {
                bar
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 6)
        } else {
            bar
        }
    }
}

/// Deterministic, copyright-free cover art — vivid gradients + abstract shapes.
/// Never uses a music-note glyph.
struct MockArtTile: View {
    var index: Int = 0
    var corner: CGFloat = 8
    /// Legacy two-stop override (search placeholders, etc.).
    var colors: [Color]? = nil

    private var palette: [Color] {
        if let colors, !colors.isEmpty { return colors }
        return Self.palette(for: index)
    }

    var body: some View {
        let hues = palette
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .fill(
                LinearGradient(
                    colors: hues,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing))
            .overlay {
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    let seed = index & 7
                    ZStack {
                        // Soft mesh blobs — abstract, not a ♪.
                        Circle()
                            .fill(Color.white.opacity(0.22))
                            .frame(width: w * 0.62, height: w * 0.62)
                            .blur(radius: 0.5)
                            .offset(
                                x: seed % 2 == 0 ? w * 0.28 : -w * 0.22,
                                y: seed < 4 ? -h * 0.24 : h * 0.18)
                        RoundedRectangle(cornerRadius: max(corner * 0.8, 4), style: .continuous)
                            .fill(hues.last?.opacity(0.55) ?? Color.white.opacity(0.15))
                            .frame(width: w * 0.48, height: h * 0.34)
                            .rotationEffect(.degrees(Double(seed) * 14 - 22))
                            .offset(x: -w * 0.14, y: h * 0.2)
                        Ellipse()
                            .fill(Color.white.opacity(0.16))
                            .frame(width: w * 0.4, height: h * 0.18)
                            .rotationEffect(.degrees(Double(12 - seed * 5)))
                            .offset(x: w * 0.18, y: h * 0.08)
                    }
                    .frame(width: w, height: h)
                }
                .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            }
            .overlay {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
            }
    }

    static func palette(for index: Int) -> [Color] {
        let palettes: [[Color]] = [
            [Color(hex: "#FF6B35"), Color(hex: "#F7C59F"), Color(hex: "#2EC4B6")],
            [Color(hex: "#7B2CBF"), Color(hex: "#E0AAFF"), Color(hex: "#3C096C")],
            [Color(hex: "#0077B6"), Color(hex: "#00B4D8"), Color(hex: "#90E0EF")],
            [Color(hex: "#E63946"), Color(hex: "#F4A261"), Color(hex: "#1D3557")],
            [Color(hex: "#2A9D8F"), Color(hex: "#E9C46A"), Color(hex: "#264653")],
            [Color(hex: "#FF8FAB"), Color(hex: "#FB6F92"), Color(hex: "#FFC2D1")],
            [Color(hex: "#80ED99"), Color(hex: "#57CC99"), Color(hex: "#22577A")],
            [Color(hex: "#F72585"), Color(hex: "#7209B7"), Color(hex: "#3A0CA3")],
            [Color(hex: "#FFB703"), Color(hex: "#FB8500"), Color(hex: "#023047")],
            [Color(hex: "#4CC9F0"), Color(hex: "#4361EE"), Color(hex: "#3A0CA3")],
        ]
        return palettes[abs(index) % palettes.count]
    }
}

// MARK: - Page mocks

struct OnboardingHomeMock: View {
    var reduceMotion: Bool
    var highlightVibe: Bool = true

    var body: some View {
        VStack(spacing: 0) {
            // Match real Home: just the gear Settings above the Vibe Tuner (no wordmark).
            HStack(alignment: .center, spacing: 8) {
                Spacer(minLength: 4)
                Image(systemName: "gearshape.circle.fill")
                    .font(.system(size: 18, weight: .regular))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(DromeTheme.accent, DromeTheme.elevated.opacity(0.94))
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 6)

            VStack(alignment: .leading, spacing: 10) {
                OnboardingSpotlight(
                    label: "Vibe Tuner",
                    isActive: highlightVibe,
                    reduceMotion: reduceMotion,
                    overlayCallout: true
                ) {
                    vibeCard
                }
                .padding(.horizontal, 10)

                dailyMixes
                    .opacity(highlightVibe ? 0.42 : 1)
                    .padding(.horizontal, 10)
            }

            Spacer(minLength: 0)

            OnboardingMockTabBar(selected: 0, dimmed: highlightVibe)
        }
        .background(DromeTheme.background)
    }

    private var vibeCard: some View {
        // Match real Vibe Tuner: orange Hype wash, dice + Play, 5-station dial.
        let vibe = MoodVibe.hype
        return VStack(alignment: .leading, spacing: 8) {
            Text("VIBE TUNER")
                .font(.system(size: 8, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(vibe.ink.opacity(0.75))
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(vibe.title)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                    Text(vibe.blurb)
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(2)
                }
                Spacer(minLength: 6)
                Image(systemName: "dice.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Color.white.opacity(0.12), in: Circle())
                Text("Play")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(vibe.ink, in: Capsule())
            }
            HStack(spacing: 0) {
                ForEach(MoodVibe.tunerStations, id: \.id) { item in
                    VStack(spacing: 3) {
                        Circle()
                            .fill(item == vibe ? vibe.ink : Color.white.opacity(0.22))
                            .frame(width: item == vibe ? 12 : 7, height: item == vibe ? 12 : 7)
                        Text(item.shortLabel)
                            .font(.system(size: 6, weight: .medium))
                            .foregroundStyle(item == vibe ? .white : Color.white.opacity(0.45))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(vibe.wash.opacity(0.95))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(vibe.ink.opacity(0.22), lineWidth: 1)
                }
        }
    }

    private var dailyMixes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Daily Mixes")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 3) {
                        MockArtTile(index: index + 1, corner: 6)
                            .frame(width: 56, height: 56)
                        Text("Daily Mix \(index + 1)")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

enum OnboardingSearchFocus: Int, CaseIterable {
    case library
    case spotify
    case playlists

    var callout: String {
        switch self {
        case .library: return "Library"
        case .spotify: return "Spotify"
        case .playlists: return "Playlists"
        }
    }
}

struct OnboardingSearchMock: View {
    var focus: OnboardingSearchFocus
    var reduceMotion: Bool
    var showAllCallouts: Bool = false

    private var selectedSource: OnboardingSearchFocus {
        switch focus {
        case .playlists: return .library
        default: return focus
        }
    }

    private let filterChips = ["All", "Songs", "Albums", "Artists", "Playlists"]

    var body: some View {
        VStack(spacing: 0) {
            Text("Search")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .padding(.bottom, 6)

            searchField
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
                .opacity(0.55)

            sourceSegments
                .padding(.horizontal, 10)
                .padding(.bottom, 6)

            if selectedSource == .library {
                filterChipRow
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
            }

            resultsPlaceholder
                .opacity(0.4)
                .padding(.horizontal, 12)

            Spacer(minLength: 0)

            OnboardingMockTabBar(selected: 1, dimmed: true)
        }
        .background(DromeTheme.background)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(DromeTheme.muted)
            Text(prompt)
                .font(.system(size: 11))
                .foregroundStyle(DromeTheme.muted)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(DromeTheme.elevated2, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private var prompt: String {
        switch selectedSource {
        case .library, .playlists: return "Artists, songs, albums, playlists…"
        case .spotify: return "Search Spotify tracks, albums…"
        }
    }

    private var sourceSegments: some View {
        Group {
            if showAllCallouts {
                VStack(spacing: 4) {
                    OnboardingCalloutLabel(text: "Library · Spotify")
                        .frame(height: 20)
                    segmentsRow(ringMode: nil)
                }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ForEach([OnboardingSearchFocus.library, .spotify], id: \.rawValue) { mode in
                        segmentColumn(mode)
                    }
                }
                .padding(2)
                .background(DromeTheme.elevated2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }

    private func segmentsRow(ringMode: OnboardingSearchFocus?) -> some View {
        HStack(spacing: 0) {
            ForEach([OnboardingSearchFocus.library, .spotify], id: \.rawValue) { mode in
                segmentChip(mode, ringActive: ringMode == mode)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(2)
        .background(DromeTheme.elevated2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .frame(height: 32)
    }

    private func segmentColumn(_ mode: OnboardingSearchFocus) -> some View {
        let title = mode.callout
        let showCallout = focus == mode
        return VStack(spacing: 4) {
            ZStack {
                if showCallout {
                    OnboardingCalloutLabel(text: title)
                        .transition(.opacity)
                }
            }
            .frame(height: 20)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: showCallout)

            segmentChip(mode, ringActive: focus == mode)
                .frame(height: 32)
                .transaction { $0.animation = nil }
        }
        .frame(maxWidth: .infinity)
    }

    private func segmentChip(_ mode: OnboardingSearchFocus, ringActive: Bool) -> some View {
        let selected = selectedSource == mode
        return OnboardingSpotlightRing(
            isActive: ringActive,
            reduceMotion: reduceMotion,
            cornerRadius: 6
        ) {
            Text(mode.callout)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(selected ? .white : DromeTheme.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(DromeTheme.elevated)
                    }
                }
        }
    }

    /// Library-mode result filters — Playlists replaces the old Lyrics chip.
    private var filterChipRow: some View {
        Group {
            if showAllCallouts {
                VStack(spacing: 4) {
                    OnboardingCalloutLabel(text: "All · Songs · Albums · Artists · Playlists")
                        .frame(height: 20)
                    chips(highlightPlaylists: false)
                }
            } else {
                VStack(spacing: 4) {
                    ZStack {
                        if focus == .playlists {
                            OnboardingCalloutLabel(text: "Playlists")
                                .transition(.opacity)
                        }
                    }
                    .frame(height: 20)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: focus == .playlists)

                    chips(highlightPlaylists: focus == .playlists)
                        .transaction { $0.animation = nil }
                }
            }
        }
    }

    private func chips(highlightPlaylists: Bool) -> some View {
        HStack(spacing: 5) {
            ForEach(filterChips, id: \.self) { title in
                let isPlaylists = title == "Playlists"
                let selected = isPlaylists
                    ? (focus == .playlists || showAllCallouts)
                    : (title == "All" && focus != .playlists && !showAllCallouts)
                let ring = isPlaylists && highlightPlaylists
                OnboardingSpotlightRing(
                    isActive: ring,
                    reduceMotion: reduceMotion,
                    cornerRadius: 10
                ) {
                    Text(title)
                        .font(.system(size: 9, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? Color.black : Color.white.opacity(0.85))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            selected ? DromeTheme.accent : DromeTheme.elevated2,
                            in: Capsule())
                }
            }
        }
    }

    private var resultsPlaceholder: some View {
        let rows: [(title: String, subtitle: String, art: Int, round: Bool)] = [
            ("Neon Harbor", "Artist", 2, true),
            ("Midnight Drive", "Song · Glass Roads", 0, false),
            ("Coastline Mix", "Playlist · 42 songs", 5, false),
        ]
        return VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) {
                    MockArtTile(
                        index: row.art,
                        corner: row.round ? 14 : 5)
                        .frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.title)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(row.subtitle)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(DromeTheme.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}
