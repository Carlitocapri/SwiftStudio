//
//  PreviewView.swift
//  SwiftStudio
//

import SwiftUI

struct PreviewView: View {
    @EnvironmentObject private var store: StudioStore
    @AppStorage("preview.device") private var deviceName = SimulatedDevice.defaultName
    @AppStorage("preview.appearance") private var appearanceRaw = PreviewAppearance.light.rawValue

    @State private var showingDeviceSettings = false

    private var device: SimulatedDevice {
        SimulatedDevice.device(named: deviceName)
    }

    private var appearance: PreviewAppearance {
        PreviewAppearance(rawValue: appearanceRaw) ?? .light
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    header

                    if let node = store.compiledNode {
                        deviceFrame(node: node)
                        footer
                    } else {
                        emptyState
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
            .background(StudioBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.build()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(StudioTheme.accent)
                    }
                    .disabled(store.isBuilding)
                }
            }
            .sheet(isPresented: $showingDeviceSettings) {
                DeviceSettingsView()
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                showingDeviceSettings = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "iphone")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(StudioTheme.accent)

                    Text(device.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(StudioTheme.textPrimary)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(StudioTheme.textTertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(StudioTheme.surface, in: Capsule())
            }
            .buttonStyle(.plain)

            if store.compiledNode != nil {
                interactiveBadge
            }

            Spacer(minLength: 0)

            statusBadge
        }
    }

    private var interactiveBadge: some View {
        HStack(spacing: 5) {
            Image(systemName: "hand.tap.fill")
                .font(.system(size: 9, weight: .bold))
            Text("Interactive")
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(StudioTheme.success)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(StudioTheme.success.opacity(0.12), in: Capsule())
        .overlay {
            Capsule().strokeBorder(StudioTheme.success.opacity(0.30), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if store.isBuilding {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                    .tint(StudioTheme.accent)
                Text("Compiling")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(StudioTheme.textSecondary)
            }
        } else if let build = store.lastBuild {
            HStack(spacing: 6) {
                Circle()
                    .fill(build.succeeded ? StudioTheme.success : StudioTheme.error)
                    .frame(width: 7, height: 7)

                Text(build.succeeded ? "Built in \(Int(build.durationMS)) ms" : "\(build.errors) errors")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(StudioTheme.textSecondary)
            }
        }
    }

    // MARK: Device frame

    private func deviceFrame(node: ViewNode) -> some View {
        let screenWidth = 300.0
        let scale = screenWidth / max(1, device.width)
        let screenHeight = device.height * scale

        return ZStack {
            RoundedRectangle(cornerRadius: 46, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.34), Color(white: 0.13)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: screenWidth + 16, height: screenHeight + 16)

            RoundedRectangle(cornerRadius: 40, style: .continuous)
                .fill(appearance.screenColor)
                .frame(width: screenWidth, height: screenHeight)
                .overlay {
                    PreviewCanvas(node: node, appearance: appearance, runtime: store.runtime)
                        .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
                }
                .overlay(alignment: .top) {
                    Capsule()
                        .fill(Color.black)
                        .frame(width: 80, height: 22)
                        .padding(.top, 10)
                }
        }
        .shadow(color: Color.black.opacity(0.55), radius: 24, x: 0, y: 16)
    }

    private var footer: some View {
        VStack(spacing: 5) {
            if let build = store.lastBuild {
                Text("\(build.fileName) - \(build.date.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(StudioTheme.textTertiary)
            }

            if let node = store.compiledNode {
                Text("\(node.viewCount) views rendered on \(device.name)")
                    .font(.system(size: 11))
                    .foregroundStyle(StudioTheme.textTertiary)
            }
        }
    }

    // MARK: Empty state

    private var emptyState: some View {
        VStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 44, style: .continuous)
                .strokeBorder(
                    StudioTheme.textTertiary.opacity(0.35),
                    style: StrokeStyle(lineWidth: 1.5, dash: [7, 6])
                )
                .frame(width: 240, height: 420)
                .overlay {
                    VStack(spacing: 14) {
                        Image(systemName: "eye.slash")
                            .font(.system(size: 34, weight: .light))
                            .foregroundStyle(StudioTheme.accent)

                        Text("Nothing to preview yet")
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .foregroundStyle(StudioTheme.textPrimary)

                        Text("Open the Editor and tap Build to render your SwiftUI screen.")
                            .font(.system(size: 13))
                            .foregroundStyle(StudioTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 26)

                        Button {
                            store.tab = .editor
                        } label: {
                            Text("Go to Editor")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(StudioTheme.accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
        }
    }
}

// MARK: - Canvas

struct PreviewCanvas: View {
    let node: ViewNode
    let appearance: PreviewAppearance
    @ObservedObject var runtime: PreviewRuntime

    var body: some View {
        let scheme: ColorScheme = appearance == .dark ? .dark : .light

        GeometryReader { proxy in
            ScrollView {
                ViewRenderer.render(node, scope: PreviewScope(runtime: runtime))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, PreviewScreenInsets.horizontal)
                    .padding(.top, PreviewScreenInsets.top)
                    .padding(.bottom, PreviewScreenInsets.bottom)
                    .frame(minHeight: proxy.size.height, alignment: .topLeading)
            }
            .scrollIndicators(.hidden)
            .background(appearance.screenColor)
            .environment(\.colorScheme, scheme)
        }
    }
}

// MARK: - Devices

struct SimulatedDevice: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let width: CGFloat
    let height: CGFloat

    static let all: [SimulatedDevice] = [
        SimulatedDevice(name: "iPhone SE", width: 375, height: 667),
        SimulatedDevice(name: "iPhone 16", width: 393, height: 852),
        SimulatedDevice(name: "iPhone 16 Pro Max", width: 430, height: 932)
    ]

    static let defaultName = "iPhone 16"

    static func device(named name: String) -> SimulatedDevice {
        all.first { $0.name == name } ?? all[1]
    }
}

enum PreviewAppearance: String, CaseIterable, Identifiable {
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        self == .light ? "Light" : "Dark"
    }

    var screenColor: Color {
        self == .dark
            ? Color(red: 0.03, green: 0.03, blue: 0.05)
            : Color(red: 0.96, green: 0.96, blue: 0.98)
    }
}

// MARK: - Device settings

struct DeviceSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("preview.device") private var deviceName = SimulatedDevice.defaultName
    @AppStorage("preview.appearance") private var appearanceRaw = PreviewAppearance.light.rawValue

    private var appearance: PreviewAppearance {
        PreviewAppearance(rawValue: appearanceRaw) ?? .light
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    sectionTitle("Preview device")

                    VStack(spacing: 8) {
                        ForEach(SimulatedDevice.all) { device in
                            deviceRow(device)
                        }
                    }

                    sectionTitle("Appearance")

                    HStack(spacing: 10) {
                        ForEach(PreviewAppearance.allCases) { option in
                            appearanceButton(option)
                        }
                    }

                    Text("The device is scaled to fit your screen. Only the list of supported views is rendered.")
                        .font(.system(size: 11))
                        .foregroundStyle(StudioTheme.textTertiary)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .background(StudioTheme.background.ignoresSafeArea())
            .navigationTitle("Device Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .foregroundStyle(StudioTheme.accent)
                }
            }
            .preferredColorScheme(.dark)
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(StudioTheme.textSecondary)
    }

    private func deviceRow(_ device: SimulatedDevice) -> some View {
        let isSelected = device.name == deviceName
        return Button {
            deviceName = device.name
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "iphone")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(isSelected ? StudioTheme.accent : StudioTheme.textSecondary)
                    .frame(width: 40, height: 40)
                    .background(
                        (isSelected ? StudioTheme.accent.opacity(0.16) : StudioTheme.surface),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(device.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(StudioTheme.textPrimary)
                    Text("\(Int(device.width)) x \(Int(device.height)) pt")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(StudioTheme.textTertiary)
                }

                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(isSelected ? StudioTheme.accent : StudioTheme.textTertiary)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? StudioTheme.accent.opacity(0.10) : StudioTheme.surface)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isSelected ? StudioTheme.accent.opacity(0.40) : Color.white.opacity(0.06), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    private func appearanceButton(_ option: PreviewAppearance) -> some View {
        let isSelected = option == appearance
        return Button {
            appearanceRaw = option.rawValue
        } label: {
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(option.screenColor)
                    .frame(height: 44)
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                    }

                Text(option.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isSelected ? StudioTheme.textPrimary : StudioTheme.textSecondary)
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? StudioTheme.accent.opacity(0.12) : StudioTheme.surface)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? StudioTheme.accent.opacity(0.45) : Color.clear, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}
