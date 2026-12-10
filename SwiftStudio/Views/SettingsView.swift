//
//  SettingsView.swift
//  SwiftStudio
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: StudioStore
    @AppStorage("editor.fontSize") private var fontSize = 13.0
    @AppStorage("editor.lineNumbers") private var lineNumbers = true
    @AppStorage("studio.hasSeenWelcome") private var hasSeenWelcome = true

    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    editorSection
                    consoleSection
                    projectDataSection
                    aboutSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
            .background(StudioBackground())
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(
                "Delete every project?",
                isPresented: $confirmDelete,
                titleVisibility: .visible
            ) {
                Button("Delete all projects", role: .destructive) {
                    store.deleteAllProjects()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes all projects, files and previews from this device.")
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Settings")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(StudioTheme.textPrimary)

            Text("Editor, console and project data")
                .font(.system(size: 12))
                .foregroundStyle(StudioTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Editor

    private var editorSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionTitle("Editor")

            HStack(spacing: 10) {
                Text("A")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(StudioTheme.textSecondary)

                Slider(value: $fontSize, in: 10...20, step: 1)
                    .tint(StudioTheme.accent)

                Text("A")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(StudioTheme.textSecondary)
            }

            HStack {
                Text("Font size")
                    .font(.system(size: 14))
                    .foregroundStyle(StudioTheme.textPrimary)

                Spacer()

                Text("\(Int(fontSize)) pt")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)
            }

            Divider()
                .overlay(Color.white.opacity(0.08))

            Toggle(isOn: $lineNumbers) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Line numbers")
                        .font(.system(size: 14))
                        .foregroundStyle(StudioTheme.textPrimary)
                    Text("Show the gutter in the code editor")
                        .font(.system(size: 11))
                        .foregroundStyle(StudioTheme.textTertiary)
                }
            }
            .tint(StudioTheme.accent)
        }
        .studioCard()
    }

    // MARK: Console

    private var consoleSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Console")

            Button {
                store.clearConsole()
            } label: {
                settingRow(
                    icon: "trash",
                    title: "Clear console",
                    detail: "Remove build logs and diagnostics",
                    tint: StudioTheme.warning
                )
            }
            .buttonStyle(.plain)

            Text("\(store.consoleEntries.count) messages")
                .font(.system(size: 11))
                .foregroundStyle(StudioTheme.textTertiary)
        }
        .studioCard()
    }

    // MARK: Project data

    private var projectDataSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Project data")

            HStack {
                Text("\(store.projects.count) projects")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(StudioTheme.textSecondary)

                Spacer()

                Text("\(store.totalFileCount) files")
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)
            }

            Button {
                confirmDelete = true
            } label: {
                settingRow(
                    icon: "trash.fill",
                    title: "Delete all projects",
                    detail: "Cannot be undone",
                    tint: StudioTheme.error
                )
            }
            .buttonStyle(.plain)

            Button {
                hasSeenWelcome = false
            } label: {
                settingRow(
                    icon: "sparkles",
                    title: "Show welcome again",
                    detail: "Shown the next time you open SwiftStudio",
                    tint: StudioTheme.accent
                )
            }
            .buttonStyle(.plain)
        }
        .studioCard()
    }

    // MARK: About

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("About")

            HStack {
                Text("SwiftStudio")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(StudioTheme.textPrimary)

                Spacer()

                Text(version)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(StudioTheme.textTertiary)
            }

            Text("Preview engine: \(SwiftUIViewCatalog.supportedViewCount) view types and \(SwiftUIViewCatalog.modifiers.count) modifiers - iPhone edition.")
                .font(.system(size: 11))
                .foregroundStyle(StudioTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .studioCard()
    }

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
    }

    // MARK: Helpers

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(StudioTheme.textSecondary)
    }

    private func settingRow(icon: String, title: String, detail: String, tint: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(StudioTheme.textPrimary)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(StudioTheme.textTertiary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(StudioTheme.textTertiary)
        }
    }
}
