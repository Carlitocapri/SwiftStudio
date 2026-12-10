//
//  StudioStore.swift
//  SwiftStudio
//

import Foundation
import SwiftUI
import UIKit

enum StudioTab: Hashable {
    case projects
    case editor
    case preview
    case console
    case settings
}

@MainActor
final class StudioStore: ObservableObject {
    @Published var projects: [StudioProject] = [] {
        didSet { schedulePersist() }
    }
    @Published var selectedProjectID: UUID?
    @Published var selectedFileID: UUID?
    @Published var consoleEntries: [BuildMessage] = []
    @Published var diagnostics: [BuildMessage] = []
    @Published var compiledNode: ViewNode?
    @Published var compiledFileID: UUID?
    @Published var compiledState: [PreviewStateDeclaration] = []
    @Published var runtime = PreviewRuntime()
    @Published var lastBuild: BuildSummary?
    @Published var isBuilding = false
    @Published var tab: StudioTab = .projects

    private var persistTask: Task<Void, Never>?

    // MARK: - Lifecycle

    init() {
        if let snapshot = Self.load(), !snapshot.projects.isEmpty {
            projects = snapshot.projects
            selectedProjectID = snapshot.selectedProjectID
            selectedFileID = snapshot.selectedFileID
        }
        if projects.isEmpty {
            projects = Self.starterProjects()
        }
        if selectedProject == nil {
            selectedProjectID = projects.first?.id
        }
        if selectedFile == nil {
            selectedFileID = selectedProject?.files.first?.id
        }
        migrateLegacyTemplates()
    }

    // MARK: - Selection

    var selectedProject: StudioProject? {
        guard let selectedProjectID else { return nil }
        return projects.first { $0.id == selectedProjectID }
    }

    var selectedFile: StudioFile? {
        guard let selectedFileID else { return nil }
        return selectedProject?.files.first { $0.id == selectedFileID }
    }

    var recentProjects: [StudioProject] {
        Array(projects.sorted { $0.updatedAt > $1.updatedAt }.prefix(3))
    }

    var totalFileCount: Int {
        projects.reduce(0) { $0 + $1.files.count }
    }

    func open(_ project: StudioProject) {
        selectedProjectID = project.id
        selectedFileID = project.files.first?.id
        tab = .editor
        persistNow()
    }

    func selectProject(_ projectID: UUID) {
        selectedProjectID = projectID
        if let project = projects.first(where: { $0.id == projectID }) {
            if !project.files.contains(where: { $0.id == selectedFileID }) {
                selectedFileID = project.files.first?.id
            }
        }
        persistNow()
    }

    func selectFile(_ fileID: UUID) {
        selectedFileID = fileID
        persistNow()
    }

    // MARK: - Editing

    func sourceBinding(for fileID: UUID) -> Binding<String> {
        Binding(
            get: { self.file(with: fileID)?.source ?? "" },
            set: { self.updateSource($0, fileID: fileID) }
        )
    }

    private func file(with fileID: UUID) -> StudioFile? {
        for project in projects {
            if let file = project.files.first(where: { $0.id == fileID }) {
                return file
            }
        }
        return nil
    }

    func updateSource(_ source: String, fileID: UUID) {
        for projectIndex in projects.indices {
            guard let fileIndex = projects[projectIndex].files.firstIndex(where: { $0.id == fileID }) else { continue }
            if projects[projectIndex].files[fileIndex].source != source {
                projects[projectIndex].files[fileIndex].source = source
                projects[projectIndex].updatedAt = Date()
            }
            return
        }
    }

    // MARK: - Projects

    func createProject(name: String, template: StudioTemplate) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let project = StudioProject(
            name: trimmed.isEmpty ? template.name : trimmed,
            symbol: template.symbol,
            templateName: template.name,
            files: [StudioFile(name: "Main.swift", source: template.source)]
        )
        projects.insert(project, at: 0)
        selectedProjectID = project.id
        selectedFileID = project.files.first?.id
        consoleEntries.append(.success("Created \(project.name) from the \(template.name) template."))
        persistNow()
    }

    func rename(_ projectID: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = projects.firstIndex(where: { $0.id == projectID }),
              projects[index].name != trimmed else { return }
        projects[index].name = trimmed
        projects[index].updatedAt = Date()
        persistNow()
    }

    func updateSymbol(_ projectID: UUID, symbol: String) {
        guard let index = projects.firstIndex(where: { $0.id == projectID }) else { return }
        projects[index].symbol = symbol
        projects[index].updatedAt = Date()
        persistNow()
    }

    func duplicate(_ project: StudioProject) {
        let copy = StudioProject(
            name: project.name + " copy",
            symbol: project.symbol,
            templateName: project.templateName,
            files: project.files.map { StudioFile(name: $0.name, source: $0.source) }
        )

        var copiedAssets: [StudioAsset] = []
        for asset in project.assets {
            guard let source = Self.assetURL(projectID: project.id, fileName: asset.fileName),
                  let data = try? Data(contentsOf: source) else { continue }
            let fileExtension = (asset.fileName as NSString).pathExtension
            let fileName = "\(UUID().uuidString).\(fileExtension)"
            guard let destination = Self.assetURL(projectID: copy.id, fileName: fileName) else { continue }
            do {
                try data.write(to: destination, options: .atomic)
            } catch {
                continue
            }
            copiedAssets.append(StudioAsset(name: asset.name, fileName: fileName))
        }

        var duplicated = copy
        duplicated.assets = copiedAssets
        projects.insert(duplicated, at: 0)
        persistNow()
    }

    func delete(_ project: StudioProject) {
        projects.removeAll { $0.id == project.id }
        if let folder = Self.assetFolder(projectID: project.id) {
            try? FileManager.default.removeItem(at: folder)
        }
        if selectedProjectID == project.id {
            selectedProjectID = projects.first?.id
            selectedFileID = selectedProject?.files.first?.id
        }
        if compiledFileID != nil {
            compiledNode = nil
            compiledFileID = nil
            compiledState = []
            runtime = PreviewRuntime()
            lastBuild = nil
        }
        persistNow()
    }

    func deleteAllProjects() {
        projects.removeAll()
        if let base = Self.assetsBaseFolder() {
            try? FileManager.default.removeItem(at: base)
        }
        selectedProjectID = nil
        selectedFileID = nil
        compiledNode = nil
        compiledFileID = nil
        compiledState = []
        runtime = PreviewRuntime()
        lastBuild = nil
        diagnostics = []
        consoleEntries.append(.info("Deleted every project."))
        persistNow()
    }

    // MARK: - Files

    func addFile(to projectID: UUID) {
        guard let projectIndex = projects.firstIndex(where: { $0.id == projectID }) else { return }
        let name = nextFileName(in: projects[projectIndex])
        let file = StudioFile(name: name, source: StudioTemplate.blankSource)
        projects[projectIndex].files.append(file)
        projects[projectIndex].updatedAt = Date()
        selectedFileID = file.id
        persistNow()
    }

    private func nextFileName(in project: StudioProject) -> String {
        var index = project.files.count + 1
        var name = "View\(index).swift"
        while project.files.contains(where: { $0.name == name }) {
            index += 1
            name = "View\(index).swift"
        }
        return name
    }

    func renameFile(_ fileID: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        for projectIndex in projects.indices {
            guard let fileIndex = projects[projectIndex].files.firstIndex(where: { $0.id == fileID }) else { continue }
            projects[projectIndex].files[fileIndex].name = trimmed
            projects[projectIndex].updatedAt = Date()
            persistNow()
            return
        }
    }

    func deleteFile(_ fileID: UUID) {
        for projectIndex in projects.indices {
            guard let fileIndex = projects[projectIndex].files.firstIndex(where: { $0.id == fileID }) else { continue }
            projects[projectIndex].files.remove(at: fileIndex)
            projects[projectIndex].updatedAt = Date()
            if selectedFileID == fileID {
                selectedFileID = projects[projectIndex].files.first?.id
            }
            persistNow()
            return
        }
    }

    // MARK: - Photos

    func importImage(data: Data, fileExtension: String, into projectID: UUID) -> String? {
        guard let projectIndex = projects.firstIndex(where: { $0.id == projectID }) else { return nil }
        let name = nextAssetName(in: projects[projectIndex])
        let pathExtension = fileExtension.isEmpty ? "png" : fileExtension
        let fileName = "\(UUID().uuidString).\(pathExtension)"
        guard let url = Self.assetURL(projectID: projectID, fileName: fileName) else { return nil }

        do {
            try data.write(to: url, options: .atomic)
        } catch {
            return nil
        }

        projects[projectIndex].assets.append(StudioAsset(name: name, fileName: fileName))
        projects[projectIndex].updatedAt = Date()
        persistNow()
        return name
    }

    private func nextAssetName(in project: StudioProject) -> String {
        var index = project.assets.count + 1
        var name = "Photo \(index)"
        while project.assets.contains(where: { $0.name == name }) {
            index += 1
            name = "Photo \(index)"
        }
        return name
    }

    func image(for asset: StudioAsset, in projectID: UUID) -> UIImage? {
        guard let url = Self.assetURL(projectID: projectID, fileName: asset.fileName) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    func deleteAsset(_ assetID: UUID, from projectID: UUID) {
        guard let projectIndex = projects.firstIndex(where: { $0.id == projectID }) else { return }
        guard let assetIndex = projects[projectIndex].assets.firstIndex(where: { $0.id == assetID }) else { return }

        let asset = projects[projectIndex].assets.remove(at: assetIndex)
        if let url = Self.assetURL(projectID: projectID, fileName: asset.fileName) {
            try? FileManager.default.removeItem(at: url)
        }
        projects[projectIndex].updatedAt = Date()
        persistNow()
    }

    private static func assetsBaseFolder() -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return base.appendingPathComponent("ProjectAssets", isDirectory: true)
    }

    private static func assetFolder(projectID: UUID) -> URL? {
        assetsBaseFolder()?.appendingPathComponent(projectID.uuidString, isDirectory: true)
    }

    static func assetURL(projectID: UUID, fileName: String) -> URL? {
        guard let base = assetsBaseFolder() else { return nil }
        let folder = base.appendingPathComponent(projectID.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(fileName)
    }

    private static func images(for assets: [StudioAsset], projectID: UUID) -> [String: UIImage] {
        var images: [String: UIImage] = [:]
        for asset in assets {
            guard let url = assetURL(projectID: projectID, fileName: asset.fileName),
                  let image = UIImage(contentsOfFile: url.path) else { continue }
            images[asset.name] = image
        }
        return images
    }

    // MARK: - Build

    func build() {
        guard !isBuilding, let project = selectedProject, let file = selectedFile else { return }
        isBuilding = true
        consoleEntries.append(.info("Build started - \(project.name) > \(file.name)"))
        let source = file.source
        let fileID = file.id
        let fileName = file.name
        let projectName = project.name
        let projectID = project.id
        let assets = project.assets

        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 280_000_000)
            guard let self else { return }
            let images = Self.images(for: assets, projectID: projectID)
            let result = SwiftUICompiler.compile(source: source)
            self.consoleEntries.append(contentsOf: result.messages)
            self.diagnostics = result.messages.filter { $0.severity == .error || $0.severity == .warning }
            self.compiledNode = result.node
            self.compiledFileID = fileID
            self.compiledState = result.state
            self.runtime = PreviewRuntime(declarations: result.state, images: images, views: result.views)
            if !result.state.isEmpty {
                let names = result.state.map { $0.name }.joined(separator: ", ")
                self.consoleEntries.append(
                    .info("Interactive preview: \(result.state.count) state value\(result.state.count == 1 ? "" : "s") - \(names)")
                )
            }
            let succeeded = result.node != nil && result.errors == 0
            let summary = BuildSummary(
                projectName: projectName,
                fileName: fileName,
                date: Date(),
                durationMS: result.durationMS,
                errors: result.errors,
                warnings: result.warnings,
                succeeded: succeeded
            )
            self.lastBuild = summary
            if succeeded {
                self.consoleEntries.append(.success("Build succeeded in \(Int(result.durationMS)) ms - \(result.node?.viewCount ?? 0) views"))
            } else {
                self.consoleEntries.append(.error("Build failed with \(result.errors) error\(result.errors == 1 ? "" : "s"). Check Diagnostics."))
                self.tab = .console
            }
            self.isBuilding = false
            self.persistNow()
        }
    }

    func clearConsole() {
        consoleEntries.removeAll()
        diagnostics.removeAll()
    }

    // MARK: - Persistence

    func persistNow() {
        let snapshot = StudioSnapshot(
            projects: projects,
            selectedProjectID: selectedProjectID,
            selectedFileID: selectedFileID
        )
        Self.write(snapshot)
    }

    private func schedulePersist() {
        persistTask?.cancel()
        let snapshot = StudioSnapshot(
            projects: projects,
            selectedProjectID: selectedProjectID,
            selectedFileID: selectedFileID
        )
        persistTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            Self.write(snapshot)
        }
    }

    private static var storageURL: URL {
        let manager = FileManager.default
        let base = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? manager.temporaryDirectory
        if !manager.fileExists(atPath: base.path) {
            try? manager.createDirectory(at: base, withIntermediateDirectories: true)
        }
        return base.appendingPathComponent("SwiftStudio.json")
    }

    private static func write(_ snapshot: StudioSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: storageURL, options: .atomic)
    }

    private static func load() -> StudioSnapshot? {
        guard let data = try? Data(contentsOf: storageURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(StudioSnapshot.self, from: data)
    }

    // MARK: - Template migration

    private func migrateLegacyTemplates() {
        var changed = false
        for projectIndex in projects.indices {
            for fileIndex in projects[projectIndex].files.indices {
                if projects[projectIndex].files[fileIndex].source == Self.legacyCounterSource {
                    projects[projectIndex].files[fileIndex].source = StudioTemplate.counterSource
                    changed = true
                }
            }
        }
        if changed {
            persistNow()
        }
    }

    private static let legacyCounterSource = """
    VStack(spacing: 22) {
        Text("Counter")
            .font(.title2)
            .foregroundStyle(.secondary)
        Text("3")
            .font(.system(size: 72, weight: .bold))
            .foregroundStyle(.blue)
        HStack(spacing: 12) {
            Button("- 1")
            Button("+ 1")
        }
        Text("Tap a button to change the value.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
    .padding(28)
    .background(.white)
    .cornerRadius(28)
    .shadow(color: .black, radius: 16)
    """

    // MARK: - Seed data

    private static func starterProjects() -> [StudioProject] {
        let now = Date()
        return [
            StudioProject(
                name: "MyFirstApp",
                symbol: "swift",
                templateName: "Hello, SwiftUI",
                createdAt: now.addingTimeInterval(-86_400 * 6),
                updatedAt: now.addingTimeInterval(-3600 * 2),
                files: [StudioFile(name: "Main.swift", source: StudioTemplate.hello.source)]
            ),
            StudioProject(
                name: "Counter",
                symbol: "number.circle",
                templateName: "Counter",
                createdAt: now.addingTimeInterval(-86_400 * 4),
                updatedAt: now.addingTimeInterval(-86_400),
                files: [StudioFile(name: "CounterView.swift", source: StudioTemplate.counter.source)]
            ),
            StudioProject(
                name: "TaskFlow",
                symbol: "checklist",
                templateName: "Task List",
                createdAt: now.addingTimeInterval(-86_400 * 12),
                updatedAt: now.addingTimeInterval(-86_400 * 3),
                files: [StudioFile(name: "TasksView.swift", source: StudioTemplate.tasks.source)]
            ),
            StudioProject(
                name: "Portfolio",
                symbol: "person.crop.circle",
                templateName: "Profile Card",
                createdAt: now.addingTimeInterval(-86_400 * 20),
                updatedAt: now.addingTimeInterval(-86_400 * 9),
                files: [StudioFile(name: "ProfileView.swift", source: StudioTemplate.profile.source)]
            )
        ]
    }
}
