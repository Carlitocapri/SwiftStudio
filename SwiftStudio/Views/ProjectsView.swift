//
//  ProjectsView.swift
//  SwiftStudio
//

import SwiftUI

struct ProjectsView: View {
    @EnvironmentObject private var store: StudioStore
    @State private var showingNewProject = false
    @State private var query = ""

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    private var filteredProjects: [StudioProject] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return store.projects }
        let needle = trimmed.lowercased()
        return store.projects.filter { project in
            project.name.lowercased().contains(needle) ||
            project.files.contains { file in
                file.name.lowercased().contains(needle) ||
                file.source.lowercased().contains(needle)
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    brandHeader
                    searchBar

                    if query.isEmpty, store.recentProjects.count > 1 {
                        recentSection
                    }

                    sectionHeader

                    if filteredProjects.isEmpty {
                        emptyResults
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(filteredProjects) { project in
                                projectCard(project)
                            }
                        }
                    }

                    templateBanner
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
                        showingNewProject = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(StudioTheme.accent)
                    }
                }
            }
            .sheet(isPresented: $showingNewProject) {
                NewProjectView()
                    .environmentObject(store)
            }
        }
    }

    // MARK: Header

    private var brandHeader: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(StudioTheme.accent)

                Text("SwiftStudio")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(StudioTheme.textPrimary)
            }

            Spacer()

            Text("iPhone edition")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(StudioTheme.success)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(StudioTheme.success.opacity(0.12), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(StudioTheme.success.opacity(0.30), lineWidth: 1)
                }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(StudioTheme.textTertiary)

            TextField("Search projects or files", text: $query)
                .font(.system(size: 14))
                .foregroundStyle(StudioTheme.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(StudioTheme.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Recent")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(StudioTheme.textPrimary)
                Text("Last edited")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(StudioTheme.textTertiary)
                Spacer()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(store.recentProjects) { project in
                        Button {
                            store.open(project)
                        } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                Image(systemName: project.symbol)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(StudioTheme.accent)
                                    .frame(width: 32, height: 32)
                                    .background(StudioTheme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                                Text(project.name)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(StudioTheme.textPrimary)
                                    .lineLimit(1)

                                Text(project.updatedAt.formatted(.relative(presentation: .named)))
                                    .font(.system(size: 11))
                                    .foregroundStyle(StudioTheme.textTertiary)
                            }
                            .frame(width: 142, alignment: .leading)
                            .studioCard(padding: 14)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
        }
    }

    private var sectionHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("All projects")
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(StudioTheme.textPrimary)

            Spacer()

            Text("\(filteredProjects.count) of \(store.projects.count)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(StudioTheme.textTertiary)
        }
    }

    private func projectCard(_ project: StudioProject) -> some View {
        Button {
            store.open(project)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    Image(systemName: project.symbol)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(StudioTheme.accent)
                        .frame(width: 38, height: 38)
                        .background(StudioTheme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Spacer(minLength: 0)

                    Text("\(project.files.count)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textTertiary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(StudioTheme.surfaceStrong, in: Capsule())
                }

                Text(project.name)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(StudioTheme.textPrimary)
                    .lineLimit(1)

                Text(project.updatedAt.formatted(.relative(presentation: .named)))
                    .font(.system(size: 11))
                    .foregroundStyle(StudioTheme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .studioCard()
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                store.duplicate(project)
            } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }

            Button(role: .destructive) {
                store.delete(project)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private var emptyResults: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 22))
                .foregroundStyle(StudioTheme.textTertiary)

            Text("No matches for \"\(query)\"")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(StudioTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }

    private var templateBanner: some View {
        Button {
            showingNewProject = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "square.stack.3d.up.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(StudioTheme.accent)
                    .frame(width: 40, height: 40)
                    .background(StudioTheme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text("New project")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(StudioTheme.textPrimary)
                    Text("Start from a SwiftUI template")
                        .font(.system(size: 12))
                        .foregroundStyle(StudioTheme.textSecondary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(StudioTheme.textTertiary)
            }
            .studioCard()
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }
}
