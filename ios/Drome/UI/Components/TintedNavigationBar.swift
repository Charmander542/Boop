import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

extension View {
    /// The detail pages' bar (playlist, album, artist, genre, mix, pack…):
    /// clear at rest, where the page's colour wash already fills it, and a
    /// solid gradient in that colour once the list scrolls under it, so rows
    /// never show through. Put it on the page's `List` / `ScrollView`: it
    /// watches that scroll.
    ///
    /// `tint` is the page colour when the page already knows it; otherwise
    /// the colour is read from `coverURL` the way `ArtworkCanvas` reads it
    /// (same `cacheKey`, so it's usually cached already).
    @ViewBuilder
    func dromeTintedNavigationBar(tint: UIColor? = nil, coverURL: URL? = nil, cacheKey: String? = nil) -> some View {
        #if os(tvOS)
        self
        #else
        modifier(TintedNavigationBar(tint: tint, coverURL: coverURL, cacheKey: cacheKey))
        #endif
    }
}

#if !os(tvOS)
private struct TintedNavigationBar: ViewModifier {
    var tint: UIColor?
    var coverURL: URL?
    var cacheKey: String?

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var solid = false
    @State private var loaded: (key: String, color: UIColor)?

    private var key: String { cacheKey ?? coverURL?.absoluteString ?? "" }

    private var color: UIColor? {
        if let tint { return tint }
        guard !key.isEmpty else { return nil }
        if loaded?.key == key { return loaded?.color }
        return PageTint.cached(for: key)
    }

    /// The wash's top colour, deepening a little toward the bar's lower edge.
    private var fill: LinearGradient {
        let tone = color.map { Color(uiColor: PageTint.tone($0)) } ?? DromeTheme.background
        return LinearGradient(
            colors: [tone, tone.mix(with: DromeTheme.background, by: 0.25)],
            startPoint: .top, endPoint: .bottom)
    }

    func body(content: Content) -> some View {
        content
            .toolbarBackground(fill, for: .navigationBar)
            // Large text keeps it solid: titles would run under the back button.
            .toolbarBackground(solid || typeSize.isAccessibilitySize ? .visible : .hidden,
                               for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .onScrollGeometryChange(for: Bool.self) { geo in
                geo.contentOffset.y + geo.contentInsets.top > 8
            } action: { _, isSolid in
                guard solid != isSolid else { return }
                withAnimation(.easeInOut(duration: 0.18)) { solid = isSolid }
            }
            .task(id: key) {
                guard tint == nil, !key.isEmpty, loaded?.key != key else { return }
                if let color = await PageTint.load(url: coverURL, key: key), !Task.isCancelled {
                    loaded = (key, color)
                }
            }
    }
}
#endif
