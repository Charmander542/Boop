import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct RootView: View {
    @EnvironmentObject private var env: AppEnvironment
    @ObservedObject private var accentStore = AccentStore.shared
    #if os(iOS) || os(macOS)
    @State private var showOnboarding = false
    #endif
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// The sidebar layout on an iPad with room for it (full screen or a wide
    /// split). Narrow iPad splits and iPhones keep the tabs.
    private var usesWideLayout: Bool {
        UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass == .regular
    }
    #endif

    var body: some View {
        Group {
            if let session = env.session {
                signedIn
                    .dromeSession(session)
                    .environmentObject(env.podcastManager)
                    .environmentObject(env.podcastPlayer)
                    .environmentObject(env.podcastDownloads)
                    .environmentObject(env.sleepTimer)
                    .id(session.id)
                    #if os(iOS)
                    .fullScreenCover(isPresented: $showOnboarding) {
                        // The sidebar layout gets its own tour: the phone's
                        // mocks show a tab bar it doesn't have.
                        Group {
                            if usesWideLayout {
                                WideOnboardingView(userKey: session.account.userKey) {
                                    showOnboarding = false
                                }
                            } else {
                                OnboardingView(userKey: session.account.userKey) {
                                    showOnboarding = false
                                }
                            }
                        }
                        // Tune Your Taste (the last step) reads the session.
                        .dromeSession(session)
                        .environmentObject(env)
                    }
                    #elseif os(macOS)
                    .sheet(isPresented: $showOnboarding) {
                        WideOnboardingView(userKey: session.account.userKey) {
                            showOnboarding = false
                        }
                        .dromeSession(session)
                        .environmentObject(env)
                        .frame(minWidth: 860, idealWidth: 960, minHeight: 560, idealHeight: 620)
                        .interactiveDismissDisabled()
                    }
                    #endif
                    #if os(iOS) || os(macOS)
                    .onAppear { evaluateOnboarding(for: session) }
                    .onChange(of: session.id) { _, _ in
                        evaluateOnboarding(for: session)
                    }
                    #endif
            } else {
                LoginView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: env.session?.id)
        // Live tint only — never remount the signed-in tree for accent changes
        // (that wiped Home/tabs and looked like a full server reload). Account
        // switches still remount via `.id(session.id)` above.
        .tint(accentStore.color)
        .environment(\.dromeAccent, accentStore.color)
        .dromeScreen()
        .task { SharePlayRuntime.shared.startListening() }
        #if os(iOS) || os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: .dromeReplayOnboarding)) { _ in
            guard let session = env.session else { return }
            OnboardingPreference.reset(userKey: session.account.userKey)
            showOnboarding = true
        }
        #endif
    }

    /// The Mac always has the sidebar layout; the phone tour is iPhone / iPad only.
    @ViewBuilder
    private var signedIn: some View {
        #if os(macOS)
        WideRootView()
        #else
        if usesWideLayout {
            WideRootView()
        } else {
            MainTabView()
        }
        #endif
    }

    #if os(iOS) || os(macOS)
    private func evaluateOnboarding(for session: AppSession) {
        // Force the tour for UI tests regardless of build config, saved
        // account, or per-account completion flag.
        if ProcessInfo.processInfo.arguments.contains("-UITestShowOnboarding") {
            OnboardingPreference.reset(userKey: session.account.userKey)
            showOnboarding = true
            return
        }
        // CI screenshots of the signed-in layout.
        if ProcessInfo.processInfo.arguments.contains("-UITestSkipOnboarding") {
            showOnboarding = false
            return
        }
        showOnboarding = !OnboardingPreference.hasCompleted(userKey: session.account.userKey)
    }
    #endif
}
