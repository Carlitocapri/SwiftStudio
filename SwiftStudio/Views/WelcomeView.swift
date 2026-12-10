//
//  WelcomeView.swift
//  SwiftStudio
//

import SwiftUI

struct WelcomeView: View {
    var onStart: () -> Void

    var body: some View {
        ZStack {
            StudioBackground()

            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 24)

                ZStack {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(StudioTheme.accent.opacity(0.16))
                        .frame(width: 92, height: 92)

                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 36, weight: .semibold))
                        .foregroundStyle(StudioTheme.accent)
                }
                .padding(.bottom, 28)

                Text("Welcome to SwiftStudio")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(StudioTheme.textPrimary)

                Text("A SwiftUI workbench that lives on your iPhone. Write Swift, compile your view tree and preview the screen without a Mac.")
                    .font(.system(size: 15))
                    .foregroundStyle(StudioTheme.textSecondary)
                    .padding(.top, 10)
                    .padding(.bottom, 28)

                VStack(alignment: .leading, spacing: 18) {
                    featureRow(
                        icon: "text.alignleft",
                        title: "Write",
                        detail: "A focused editor with syntax highlighting and line numbers."
                    )
                    featureRow(
                        icon: "hammer.fill",
                        title: "Compile",
                        detail: "Parse your view tree and surface errors before you run."
                    )
                    featureRow(
                        icon: "eye",
                        title: "Preview",
                        detail: "See your SwiftUI screen rendered on a simulated iPhone."
                    )
                }
                .studioCard(padding: 20)

                Spacer()

                Button(action: onStart) {
                    Text("Start building")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(StudioTheme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .padding(.top, 24)
            }
            .padding(28)
        }
        .preferredColorScheme(.dark)
    }

    private func featureRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(StudioTheme.accent)
                .frame(width: 34, height: 34)
                .background(StudioTheme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(StudioTheme.textPrimary)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(StudioTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
