#if os(iOS) || os(macOS)
import SwiftUI

/// First-run walkthrough for the sidebar layout (iPad in a regular-width
/// window, and the Mac). The phone tour's mocks show a tab bar, which these
/// don't have, so this one draws a small window instead: the sidebar, the
/// page, Up Next and the player bar, with the part being explained lit up.
/// Three steps, then Tune Your Taste, the same as the phone.
struct WideOnboardingView: View {
    let userKey: String
    var onFinished: () -> Void

    @ObservedObject private var accentStore = AccentStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Step = .sidebar
    @State private var showTaste = false

    enum Step: Int, CaseIterable {
        case sidebar, player, accent
    }

    private var accent: Color { accentStore.color }

    var body: some View {
        if showTaste {
            NavigationStack {
                TuneTasteView(presentedAsSheet: true, onFinished: finish)
            }
            .preferredColorScheme(.dark)
            .transition(.opacity)
        } else {
            tour
        }
    }

    private var tour: some View {
        GeometryReader { geo in
            let sideBySide = geo.size.width >= 760
            ZStack(alignment: .topTrailing) {
                Group {
                    if sideBySide {
                        HStack(spacing: 40) {
                            WideOnboardingWindowMock(step: step, accent: accent)
                                .frame(maxWidth: .infinity)
                            copyColumn
                                .frame(width: min(380, geo.size.width * 0.38))
                        }
                        .padding(.horizontal, 48)
                        .frame(maxHeight: .infinity)
                    } else {
                        ScrollView {
                            VStack(spacing: 28) {
                                WideOnboardingWindowMock(step: step, accent: accent)
                                    .frame(maxWidth: 560)
                                copyColumn
                                    .frame(maxWidth: 520)
                            }
                            .padding(.horizontal, 28)
                            .padding(.top, 64)
                            .padding(.bottom, 32)
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
                skipButton
                    .padding(.top, 16)
                    .padding(.trailing, 20)
            }
        }
        .background { aurora }
        .preferredColorScheme(.dark)
        .tint(accent)
        .environment(\.dromeAccent, accent)
        .animation(reduceMotion ? .easeInOut(duration: 0.15) : .snappy(duration: 0.35), value: step)
        .accessibilityIdentifier("drome.onboarding.screen")
    }

    // MARK: Copy

    private var copyColumn: some View {
        VStack(alignment: .leading, spacing: 18) {
            BoopWordmark(size: 22)
            Text("Step \(step.rawValue + 1) of \(Step.allCases.count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(DromeTheme.muted)
            Text(title)
                .font(.system(.largeTitle, weight: .bold))
                .foregroundStyle(DromeTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .id("title-\(step.rawValue)")
                .transition(.opacity)
            Text(caption)
                .font(.body)
                .foregroundStyle(DromeTheme.ink.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)
                .id("caption-\(step.rawValue)")
                .transition(.opacity)

            if step == .accent {
                AccentColourPicker()
                    .padding(14)
                    .background(DromeTheme.elevated.opacity(0.85),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                shortcutList
            }

            controls
                .padding(.top, 6)
        }
    }

    private var title: String {
        switch step {
        case .sidebar: return "Everything's in the sidebar"
        case .player: return "Playing stays in reach"
        case .accent: return "Make it yours"
        }
    }

    private var caption: String {
        switch step {
        case .sidebar:
            return "Home and Search at the top, then your library and everything to listen to: podcasts, books, radio and more. Home's Daily Mixes and Vibe Tuner learn what you love."
        case .player:
            return "The player bar runs along the bottom of the window. Open Up Next beside the page you're on, or Now Playing for the big view with lyrics."
        case .accent:
            return "Pick a theme color. Buttons, highlights and vibes follow it, and you can change it anytime in Settings."
        }
    }

    private struct Shortcut: Hashable {
        var keys: String
        var label: String
    }

    private var shortcuts: [Shortcut] {
        switch step {
        case .sidebar:
            return [Shortcut(keys: "⌘1 – ⌘9", label: "Jump to a sidebar row")]
        case .player:
            return [Shortcut(keys: "⌥⌘U", label: "Up Next"),
                    Shortcut(keys: "⌘L", label: "Now Playing"),
                    Shortcut(keys: "⌘← ⌘→", label: "Previous and next song")]
        case .accent:
            return []
        }
    }

    private var shortcutList: some View {
        VStack(alignment: .leading, spacing: 8) {
            #if os(iOS)
            Text("With a keyboard")
                .font(.caption.weight(.semibold))
                .foregroundStyle(DromeTheme.muted)
            #endif
            ForEach(shortcuts, id: \.self) { shortcut in
                HStack(spacing: 10) {
                    Text(shortcut.keys)
                        .font(.callout.monospaced().weight(.semibold))
                        .foregroundStyle(DromeTheme.ink)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(DromeTheme.elevated2,
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Text(shortcut.label)
                        .font(.callout)
                        .foregroundStyle(DromeTheme.ink.opacity(0.78))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            if step != .sidebar {
                Button("Back") { move(by: -1) }
                    .buttonStyle(.plain)
                    .font(.headline)
                    .foregroundStyle(DromeTheme.ink.opacity(0.8))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(DromeTheme.elevated2, in: Capsule())
            }
            Button {
                move(by: 1)
            } label: {
                Text("Continue")
                    .font(.headline)
                    .foregroundStyle(DromeTheme.contrastingInk(on: accent))
                    .padding(.horizontal, 28)
                    .padding(.vertical, 12)
                    .background(accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("onboarding-continue")
        }
    }

    private var skipButton: some View {
        Button("Skip") { finish() }
            .buttonStyle(.plain)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(DromeTheme.ink.opacity(0.85))
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityIdentifier("drome.onboarding.skip")
            .accessibilityLabel("Skip onboarding")
    }

    private var aurora: some View {
        ZStack {
            DromeTheme.background
            RadialGradient(colors: [accent.opacity(0.35), .clear], center: .topLeading,
                           startRadius: 0, endRadius: 620)
            RadialGradient(colors: [accent.opacity(0.18), .clear], center: .bottomTrailing,
                           startRadius: 0, endRadius: 520)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func move(by delta: Int) {
        let next = step.rawValue + delta
        if let target = Step(rawValue: next) {
            step = target
        } else if next >= Step.allCases.count {
            withAnimation(.easeInOut(duration: 0.25)) { showTaste = true }
        }
    }

    private func finish() {
        OnboardingPreference.markCompleted(userKey: userKey)
        onFinished()
    }
}

/// A small drawing of Boop's window: sidebar, Home, Up Next and the player
/// bar. The part the current step talks about stays bright and outlined in
/// the accent; the rest dims.
struct WideOnboardingWindowMock: View {
    var step: WideOnboardingView.Step
    var accent: Color

    private enum Region { case sidebar, page, queue, player }

    private func lit(_ region: Region) -> Bool {
        switch step {
        case .sidebar: return region == .sidebar || region == .page
        case .player: return region == .player || region == .queue
        case .accent: return true
        }
    }

    private var showsQueue: Bool { step != .sidebar }

    var body: some View {
        VStack(spacing: 0) {
            #if os(macOS)
            titleBar
            #endif
            HStack(spacing: 0) {
                sidebar
                    .frame(width: 118)
                    .modifier(Spotlight(on: lit(.sidebar), accent: accent, outline: step == .sidebar))
                page
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .modifier(Spotlight(on: lit(.page), accent: accent, outline: false))
                if showsQueue {
                    queue
                        .frame(width: 104)
                        .modifier(Spotlight(on: lit(.queue), accent: accent, outline: step == .player))
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            playerBar
                .modifier(Spotlight(on: lit(.player), accent: accent, outline: step == .player))
        }
        .background(DromeTheme.background)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
        .aspectRatio(16.0 / 10.5, contentMode: .fit)
        .environment(\.dromeAccent, accent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        switch step {
        case .sidebar:
            return "Boop's window, with the sidebar highlighted: Home, Search, the Library rows and the Listen rows, next to the Home page."
        case .player:
            return "Boop's window, with the player bar along the bottom and the Up Next pane on the right highlighted."
        case .accent:
            return "Boop's window in the theme color you pick."
        }
    }

    private var titleBar: some View {
        HStack(spacing: 6) {
            ForEach([Color.red, Color.yellow, Color.green], id: \.self) { color in
                Circle().fill(color.opacity(0.8)).frame(width: 8, height: 8)
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .frame(height: 20)
        .background(DromeTheme.elevated)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 3) {
            BoopWordmark(size: 11)
                .padding(.bottom, 6)
            row(.home, selected: true)
            row(.search)
            header("Library")
            ForEach([WideSection.playlists, .artists, .albums, .songs], id: \.self) { row($0) }
            header("Listen")
            ForEach([WideSection.podcasts, .books, .radio], id: \.self) { row($0) }
            Spacer(minLength: 0)
            row(.settings)
        }
        .padding(8)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(DromeTheme.background)
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 7, weight: .semibold))
            .foregroundStyle(DromeTheme.muted)
            .padding(.top, 5)
    }

    private func row(_ section: WideSection, selected: Bool = false) -> some View {
        HStack(spacing: 5) {
            Image(systemName: section.symbol)
                .font(.system(size: 7, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 10)
            Text(section.title)
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(DromeTheme.ink.opacity(selected ? 1 : 0.8))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2.5)
        .background(selected ? accent.opacity(0.22) : .clear,
                    in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Good evening")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(DromeTheme.ink)
            HStack(spacing: 4) {
                ForEach(["Chill", "Focus", "Upbeat", "Late night"], id: \.self) { vibe in
                    Text(vibe)
                        .font(.system(size: 7, weight: .semibold))
                        .foregroundStyle(vibe == "Chill" ? DromeTheme.contrastingInk(on: accent) : DromeTheme.ink)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(vibe == "Chill" ? accent : DromeTheme.elevated2, in: Capsule())
                }
            }
            shelf("Daily Mixes", count: 4, hueShift: 0)
            shelf("Recently played", count: 5, hueShift: 0.12)
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DromeTheme.elevated.opacity(0.55))
    }

    private func shelf(_ title: String, count: Int, hueShift: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(DromeTheme.ink)
            HStack(spacing: 6) {
                ForEach(0..<count, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(LinearGradient(
                            colors: [accent.opacity(0.95 - Double(index) * 0.12 - hueShift),
                                     accent.opacity(0.35)],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                        .aspectRatio(1, contentMode: .fit)
                }
            }
        }
    }

    private var queue: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Up Next")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(DromeTheme.ink)
            ForEach(0..<6, id: \.self) { index in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(accent.opacity(0.75 - Double(index) * 0.08))
                        .frame(width: 12, height: 12)
                    VStack(alignment: .leading, spacing: 2) {
                        Capsule().fill(DromeTheme.ink.opacity(0.7)).frame(width: 46, height: 3)
                        Capsule().fill(DromeTheme.muted.opacity(0.6)).frame(width: 30, height: 3)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(DromeTheme.background)
    }

    private var playerBar: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 3)
                .fill(accent)
                .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 3) {
                Capsule().fill(DromeTheme.ink.opacity(0.85)).frame(width: 54, height: 3.5)
                Capsule().fill(DromeTheme.muted.opacity(0.7)).frame(width: 36, height: 3)
            }
            Spacer(minLength: 0)
            VStack(spacing: 4) {
                HStack(spacing: 12) {
                    Image(systemName: "backward.fill")
                    Image(systemName: "play.circle.fill").font(.system(size: 15))
                    Image(systemName: "forward.fill")
                }
                .font(.system(size: 8))
                .foregroundStyle(DromeTheme.ink)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(DromeTheme.elevated2)
                        Capsule().fill(accent).frame(width: geo.size.width * 0.4)
                    }
                }
                .frame(width: 120, height: 2.5)
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Image(systemName: "quote.bubble")
                Image(systemName: "list.bullet")
                    .foregroundStyle(showsQueue ? accent : DromeTheme.ink)
                Image(systemName: "speaker.wave.2.fill")
            }
            .font(.system(size: 8))
            .foregroundStyle(DromeTheme.ink)
        }
        .padding(.horizontal, 10)
        .frame(height: 36)
        .background(DromeTheme.elevated)
    }

    /// Dims a region that isn't part of the current step; outlines the one it
    /// points at.
    private struct Spotlight: ViewModifier {
        var on: Bool
        var accent: Color
        var outline: Bool

        func body(content: Content) -> some View {
            content
                .opacity(on ? 1 : 0.32)
                .overlay {
                    if outline {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(accent, lineWidth: 2)
                            .shadow(color: accent.opacity(0.6), radius: 6)
                            .padding(2)
                            .allowsHitTesting(false)
                    }
                }
        }
    }
}
#endif
