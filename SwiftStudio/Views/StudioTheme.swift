//
//  StudioTheme.swift
//  SwiftStudio
//

import SwiftUI

enum StudioTheme {
    static let background = Color(red: 0.043, green: 0.043, blue: 0.059)
    static let surface = Color.white.opacity(0.06)
    static let surfaceStrong = Color.white.opacity(0.10)
    static let accent = Color(red: 0.31, green: 0.56, blue: 0.99)
    static let secondaryAccent = Color(red: 0.62, green: 0.42, blue: 0.98)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.62)
    static let textTertiary = Color.white.opacity(0.40)
    static let success = Color(red: 0.35, green: 0.85, blue: 0.55)
    static let warning = Color(red: 0.98, green: 0.72, blue: 0.30)
    static let error = Color(red: 0.98, green: 0.36, blue: 0.42)
}

// MARK: - Background

struct StudioBackground: View {
    var body: some View {
        ZStack {
            StudioTheme.background
            RadialGradient(
                colors: [StudioTheme.accent.opacity(0.20), .clear],
                center: .topLeading,
                startRadius: 10,
                endRadius: 460
            )
            RadialGradient(
                colors: [StudioTheme.secondaryAccent.opacity(0.14), .clear],
                center: .bottomTrailing,
                startRadius: 10,
                endRadius: 420
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Simulated screen safe area

enum PreviewScreenInsets {
    static let horizontal: CGFloat = 22
    static let top: CGFloat = 52
    static let bottom: CGFloat = 24
}

// MARK: - Card

struct StudioCard: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
            }
    }
}

extension View {
    func studioCard(padding: CGFloat = 16) -> some View {
        modifier(StudioCard(padding: padding))
    }
}
