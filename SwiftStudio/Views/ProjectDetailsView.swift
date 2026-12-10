//
//  ProjectDetailsView.swift
//  SwiftStudio
//

import SwiftUI

struct ProjectDetailsView: View {
    @EnvironmentObject private var store: StudioStore
    @Environment(\.dismiss) private var dismiss

    let projectID: UUID

    @State private var name = ""
    @State private var renameTarget: StudioFile?
    @State private var renameText = ""
    @State private var confirmDeleteProject = false

    private let symbols = [
        "swift", "folder.fill", "chevron.left.forwardslash.chevron.right", "hammer.fill",
        "eye", "terminal", "gearshape.fill", "square.stack.3d.up.fill",
        "number.circle", "checklist", "person.crop.circle", "paintpalette.fill"
    ]

    private var project: StudioProject? {
        store.projects.first { $0.id == projectID }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let project {
                        nameSection(project: project)
                        symbolSection(project: project)
                        filesSection(project: project)
                        photosSection(project: project)
                        deleteSection
                    } else {
                        Text("This project no longer exists.")
                            .font(.system(size: 14))
                            .foregroundStyle(StudioTheme.textSecondary)
                            .padding(.top, 20)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(StudioTheme.background.ignoresSafeArea())
            .navigationTitle("Project Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .foregroundStyle(StudioTheme.accent)
                }
            }
            .onAppear {
                if name.isEmpty {
                    name = project?.name ?? ""
                }
            }
            .alert("Rename file", isPresented: Binding(
                get: { renameTarget != nil },
                set: { if !$0 { renameTarget = nil } }
            )) {
                TextField("File name", text: $renameText)
                Button("Cancel", role: .cancel) { renameTarget = nil }
                Button("Rename") {
                    if let file = renameTarget {
                        store.renameFile(file.id, to: renameText)
                    }
                    renameTarget = nil
                }
            }
            .confirmationDialog("Delete this project?", isPresented: $confirmDeleteProject, titleVisibility: .visible) {
                Button("Delete project", role: .destructive) {
                    if let project {
                        store.delete(project)
                    }
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Its files and code are removed from this device.")
            }
            .preferredColorScheme(.dark)
        }
    }

    // MARK: Sections

    private func nameSection(project: StudioProject) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Name")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(StudioTheme.textSecondary)

            TextField("Project name", text: $name)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(StudioTheme.textPrimary)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .onChange(of: name) { _, newValue in
                    store.rename(project.id, to: newValue)
                }

            Text("\(project.templateName) template")
                .font(.system(size: 11))
                .foregroundStyle(StudioTheme.textTertiary)
        }
    }

    private func symbolSection(project: StudioProject) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Symbol")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(StudioTheme.textSecondary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                ForEach(symbols, id: \.self) { symbol in
                    Button {
                        store.updateSymbol(project.id, symbol: symbol)
                    } label: {
                        Image(systemName: symbol)
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(project.symbol == symbol ? StudioTheme.accent : StudioTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(
                                project.symbol == symbol ? StudioTheme.accent.opacity(0.16) : StudioTheme.surface,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func filesSection(project: StudioProject) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Files")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(StudioTheme.textSecondary)

                Spacer()

                Button {
                    store.addFile(to: project.id)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                        Text("Add file")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(StudioTheme.accent)
                }
                .buttonStyle(.plain)
            }

            if project.files.isEmpty {
                Text("No files yet. Add one to start writing.")
                    .font(.system(size: 12))
                    .foregroundStyle(StudioTheme.textTertiary)
                    .padding(.vertical, 12)
            } else {
                VStack(spacing: 8) {
                    ForEach(project.files) { file in
                        fileRow(file, isActive: file.id == store.selectedFileID)
                    }
                }
            }
        }
    }

    private func fileRow(_ file: StudioFile, isActive: Bool) -> some View {
        HStack(spacing: 12) {
            Button {
                store.selectFile(file.id)
                dismiss()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "swift")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(isActive ? StudioTheme.accent : StudioTheme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(
                            (isActive ? StudioTheme.accent.opacity(0.16) : StudioTheme.surface),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(file.name)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(StudioTheme.textPrimary)
                            .lineLimit(1)

                        Text("\(file.source.components(separatedBy: "\n").count) lines")
                            .font(.system(size: 11))
                            .foregroundStyle(StudioTheme.textTertiary)
                    }

                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)

            Menu {
                Button {
                    renameText = file.name
                    renameTarget = file
                } label: {
                    Label("Rename", systemImage: "pencil")
                }

                Button(role: .destructive) {
                    store.deleteFile(file.id)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(StudioTheme.textTertiary)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
        }
        .padding(10)
        .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Photos

    private func photosSection(project: StudioProject) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Photos")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(StudioTheme.textSecondary)

                Spacer()

                Text("\(project.assets.count)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textTertiary)
            }

            if project.assets.isEmpty {
                Text("Import a photo from the Editor with the photo button, then write Image(\"Photo 1\") in your code.")
                    .font(.system(size: 11))
                    .foregroundStyle(StudioTheme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
                    spacing: 10
                ) {
                    ForEach(project.assets) { asset in
                        photoTile(asset, projectID: project.id)
                    }
                }
            }
        }
    }

    private func photoTile(_ asset: StudioAsset, projectID: UUID) -> some View {
        VStack(spacing: 6) {
            Group {
                if let image = store.image(for: asset, in: projectID) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(StudioTheme.surfaceStrong)
                        .overlay {
                            Image(systemName: "photo")
                                .foregroundStyle(StudioTheme.textTertiary)
                        }
                }
            }
            .frame(height: 74)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(alignment: .topTrailing) {
                Button {
                    store.deleteAsset(asset.id, from: projectID)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white, StudioTheme.error)
                }
                .buttonStyle(.plain)
                .padding(4)
                .accessibilityLabel("Delete \(asset.name)")
            }

            Text(asset.name)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(StudioTheme.textSecondary)
                .lineLimit(1)
        }
    }

    private var deleteSection: some View {
        Button {
            confirmDeleteProject = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "trash.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(StudioTheme.error)
                    .frame(width: 34, height: 34)
                    .background(StudioTheme.error.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Delete project")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(StudioTheme.textPrimary)
                    Text("Cannot be undone")
                        .font(.system(size: 11))
                        .foregroundStyle(StudioTheme.textTertiary)
                }

                Spacer()
            }
            .padding(10)
            .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }
}
