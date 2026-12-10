//
//  ConsoleView.swift
//  SwiftStudio
//

import SwiftUI

struct ConsoleView: View {
    @EnvironmentObject private var store: StudioStore
    @State private var mode: ConsoleMode = .logs

    enum ConsoleMode: String, CaseIterable, Identifiable {
        case logs
        case diagnostics

        var id: String { rawValue }

        var title: String {
            self == .logs ? "Logs" : "Diagnostics"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    summaryCard
                    modePicker

                    if mode == .logs {
                        logsSection
                    } else {
                        diagnosticsSection
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
            .background(StudioBackground())
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Console")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(StudioTheme.textPrimary)

                Text("Build logs and output")
                    .font(.system(size: 12))
                    .foregroundStyle(StudioTheme.textSecondary)
            }

            Spacer()

            if !store.consoleEntries.isEmpty {
                Button {
                    store.clearConsole()
                } label: {
                    Text("Clear")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(StudioTheme.surface, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var modePicker: some View {
        HStack(spacing: 6) {
            ForEach(ConsoleMode.allCases) { option in
                Button {
                    mode = option
                } label: {
                    HStack(spacing: 6) {
                        Text(option.title)
                            .font(.system(size: 13, weight: .semibold))

                        if option == .diagnostics, !store.diagnostics.isEmpty {
                            Text("\(store.diagnostics.count)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(StudioTheme.warning.opacity(0.2), in: Capsule())
                                .foregroundStyle(StudioTheme.warning)
                        }
                    }
                    .foregroundStyle(mode == option ? StudioTheme.textPrimary : StudioTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        mode == option ? StudioTheme.surfaceStrong : Color.clear,
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Summary

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: statusIcon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(statusColor)

                Text(statusTitle)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(StudioTheme.textPrimary)

                Spacer()

                if let build = store.lastBuild {
                    Text("\(Int(build.durationMS)) ms")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(StudioTheme.textTertiary)
                }
            }

            Text(statusDetail)
                .font(.system(size: 12))
                .foregroundStyle(StudioTheme.textSecondary)

            if let build = store.lastBuild {
                HStack(spacing: 0) {
                    stat("Errors", "\(build.errors)", color: StudioTheme.error)
                    stat("Warnings", "\(build.warnings)", color: StudioTheme.warning)
                    stat("Views", "\(store.compiledNode?.viewCount ?? 0)", color: StudioTheme.success)
                }
                .padding(.top, 2)
            }
        }
        .studioCard()
    }

    private func stat(_ title: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(StudioTheme.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusIcon: String {
        if store.isBuilding { return "hourglass" }
        guard let build = store.lastBuild else { return "hammer" }
        return build.succeeded ? "checkmark.seal.fill" : "xmark.octagon.fill"
    }

    private var statusColor: Color {
        if store.isBuilding { return StudioTheme.accent }
        guard let build = store.lastBuild else { return StudioTheme.textTertiary }
        return build.succeeded ? StudioTheme.success : StudioTheme.error
    }

    private var statusTitle: String {
        if store.isBuilding { return "Building…" }
        guard let build = store.lastBuild else { return "No build yet" }
        return build.succeeded ? "Build succeeded" : "Build failed"
    }

    private var statusDetail: String {
        if store.isBuilding { return "Parsing your view tree." }
        guard let build = store.lastBuild else { return "Tap Build in the Editor to compile the current file." }
        return "\(build.projectName) / \(build.fileName) - \(build.date.formatted(date: .omitted, time: .standard))"
    }

    // MARK: Logs

    private var logsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if store.consoleEntries.isEmpty {
                emptyLogs
            } else {
                ForEach(store.consoleEntries.reversed()) { message in
                    logRow(message)
                }
            }
        }
    }

    private func logRow(_ message: BuildMessage) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon(for: message.severity))
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(color(for: message.severity))
                .frame(width: 20, height: 20)
                .background(
                    color(for: message.severity).opacity(0.14),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(message.text)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(StudioTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(message.timestamp.formatted(date: .omitted, time: .standard))
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(StudioTheme.textTertiary)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var emptyLogs: some View {
        VStack(spacing: 8) {
            Image(systemName: "terminal")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(StudioTheme.textTertiary)

            Text("No output yet")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(StudioTheme.textSecondary)

            Text("Build a file and its output appears here.")
                .font(.system(size: 12))
                .foregroundStyle(StudioTheme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }

    // MARK: Diagnostics

    private var diagnosticsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if store.diagnostics.isEmpty {
                emptyDiagnostics
            } else {
                ForEach(store.diagnostics) { message in
                    diagnosticRow(message)
                }
            }
        }
    }

    private func diagnosticRow(_ message: BuildMessage) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(message.line.map { "L\($0)" } ?? "–")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(color(for: message.severity))
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(
                    color(for: message.severity).opacity(0.14),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(message.text)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(StudioTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(message.severity == .error ? "Error" : "Warning")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(color(for: message.severity))
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var emptyDiagnostics: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.seal")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(StudioTheme.success)

            Text("No diagnostics")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(StudioTheme.textSecondary)

            Text("Errors and warnings from the last build show up here.")
                .font(.system(size: 12))
                .foregroundStyle(StudioTheme.textTertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }

    // MARK: Helpers

    private func icon(for severity: BuildMessage.Severity) -> String {
        switch severity {
        case .info: return "info"
        case .success: return "checkmark"
        case .warning: return "exclamationmark"
        case .error: return "xmark"
        }
    }

    private func color(for severity: BuildMessage.Severity) -> Color {
        switch severity {
        case .info: return StudioTheme.accent
        case .success: return StudioTheme.success
        case .warning: return StudioTheme.warning
        case .error: return StudioTheme.error
        }
    }
}
