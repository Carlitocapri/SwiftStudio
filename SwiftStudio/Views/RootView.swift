//
//  RootView.swift
//  SwiftStudio
//

import SwiftUI
import UIKit

struct RootView: View {
    @StateObject private var store = StudioStore()
    @AppStorage("studio.hasSeenWelcome") private var hasSeenWelcome = false
    @State private var isLaunching = true
    @State private var showingWelcome = false

    var body: some View {
        ZStack {
            MainTabView()
                .environmentObject(store)
                .opacity(isLaunching ? 0 : 1)

            if isLaunching {
                SplashView()
                    .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.15) {
                withAnimation(.easeInOut(duration: 0.35)) {
                    isLaunching = false
                }
                if !hasSeenWelcome {
                    showingWelcome = true
                }
            }
        }
        .fullScreenCover(isPresented: $showingWelcome) {
            WelcomeView {
                hasSeenWelcome = true
                showingWelcome = false
            }
        }
    }
}

// MARK: - Splash

struct SplashView: View {
    @State private var glow = false

    var body: some View {
        ZStack {
            StudioBackground()

            VStack(spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(StudioTheme.accent.opacity(0.22))
                        .frame(width: 108, height: 108)
                        .blur(radius: glow ? 18 : 4)

                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(StudioTheme.surface)
                        .frame(width: 104, height: 104)
                        .overlay {
                            RoundedRectangle(cornerRadius: 30, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                        }

                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 42, weight: .semibold))
                        .foregroundStyle(StudioTheme.accent)
                }

                VStack(spacing: 6) {
                    Text("SwiftStudio")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(StudioTheme.textPrimary)

                    Text("iPhone edition")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(StudioTheme.surface, in: Capsule())
                }
            }

            VStack {
                Spacer()
                ProgressView()
                    .tint(StudioTheme.accent)
                    .padding(.bottom, 48)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                glow = true
            }
        }
    }
}

// MARK: - Main navigation

struct MainTabView: View {
    @EnvironmentObject private var store: StudioStore

    var body: some View {
        TabView(selection: $store.tab) {
            ProjectsView()
                .tabItem { Label("Projects", systemImage: "folder") }
                .tag(StudioTab.projects)

            EditorView()
                .tabItem { Label("Editor", systemImage: "chevron.left.forwardslash.chevron.right") }
                .tag(StudioTab.editor)

            PreviewView()
                .tabItem { Label("Preview", systemImage: "eye") }
                .tag(StudioTab.preview)

            ConsoleView()
                .tabItem { Label("Console", systemImage: "terminal") }
                .tag(StudioTab.console)

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(StudioTab.settings)
        }
        .tint(StudioTheme.accent)
        .onChange(of: store.tab) { _, _ in
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
    }
}
