//
//  StudioModels.swift
//  SwiftStudio
//

import Foundation

// MARK: - Files

struct StudioFile: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var source: String

    init(id: UUID = UUID(), name: String, source: String) {
        self.id = id
        self.name = name
        self.source = source
    }
}

// MARK: - Photos

struct StudioAsset: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var fileName: String

    init(id: UUID = UUID(), name: String, fileName: String) {
        self.id = id
        self.name = name
        self.fileName = fileName
    }
}

// MARK: - Projects

struct StudioProject: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var symbol: String
    var templateName: String
    var createdAt: Date
    var updatedAt: Date
    var files: [StudioFile]
    var assets: [StudioAsset]

    init(
        id: UUID = UUID(),
        name: String,
        symbol: String,
        templateName: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        files: [StudioFile],
        assets: [StudioAsset] = []
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.templateName = templateName
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.files = files
        self.assets = assets
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        symbol = try container.decode(String.self, forKey: .symbol)
        templateName = try container.decode(String.self, forKey: .templateName)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        files = try container.decode([StudioFile].self, forKey: .files)
        assets = try container.decodeIfPresent([StudioAsset].self, forKey: .assets) ?? []
    }
}

// MARK: - Persisted snapshot

struct StudioSnapshot: Codable {
    var projects: [StudioProject]
    var selectedProjectID: UUID?
    var selectedFileID: UUID?
}

// MARK: - Build output

struct BuildMessage: Identifiable, Hashable {
    enum Severity: String, Hashable {
        case info
        case success
        case warning
        case error
    }

    var id: UUID
    var severity: Severity
    var text: String
    var line: Int?
    var timestamp: Date

    init(severity: Severity, text: String, line: Int? = nil) {
        self.id = UUID()
        self.severity = severity
        self.text = text
        self.line = line
        self.timestamp = Date()
    }

    static func info(_ text: String) -> BuildMessage {
        BuildMessage(severity: .info, text: text)
    }

    static func success(_ text: String) -> BuildMessage {
        BuildMessage(severity: .success, text: text)
    }

    static func warning(_ text: String, line: Int? = nil) -> BuildMessage {
        BuildMessage(severity: .warning, text: text, line: line)
    }

    static func error(_ text: String, line: Int? = nil) -> BuildMessage {
        BuildMessage(severity: .error, text: text, line: line)
    }
}

struct BuildSummary: Hashable {
    var projectName: String
    var fileName: String
    var date: Date
    var durationMS: Double
    var errors: Int
    var warnings: Int
    var succeeded: Bool
}

// MARK: - Templates

struct StudioTemplate: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let tagline: String
    let symbol: String
    let source: String
}

extension StudioTemplate {
    static let helloSource = """
    VStack(spacing: 18) {
        Image(systemName: "swift")
            .font(.system(size: 52, weight: .bold))
            .foregroundStyle(.orange)
        Text("Hello, SwiftUI")
            .font(.largeTitle)
            .bold()
        Text("This screen is compiled from your code, right on your iPhone.")
            .font(.body)
            .foregroundStyle(.secondary)
            .lineLimit(3)
        Button("Say hello")
    }
    .padding(28)
    .background(.white)
    .cornerRadius(28)
    .shadow(color: .black, radius: 18)
    """

    static let counterSource = """
    @State private var count = 0

    VStack(spacing: 22) {
        Text("Counter")
            .font(.title2)
            .foregroundStyle(.secondary)
        Text("\\(count)")
            .font(.system(size: 72, weight: .bold))
            .foregroundStyle(.blue)
        HStack(spacing: 12) {
            Button("- 1") {
                count -= 1
            }
            Button("+ 1") {
                count += 1
            }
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

    static let profileSource = """
    VStack(spacing: 14) {
        Image(systemName: "person.crop.circle.fill")
            .font(.system(size: 76))
            .foregroundStyle(.blue)
        Text("Ada Lovelace")
            .font(.title)
            .bold()
        Text("Swift developer - London")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        Divider()
        HStack(spacing: 28) {
            VStack(spacing: 4) {
                Text("12")
                    .font(.headline)
                    .bold()
                Text("Projects")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 4) {
                Text("248")
                    .font(.headline)
                    .bold()
                Text("Commits")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 4) {
                Text("9")
                    .font(.headline)
                    .bold()
                Text("Badges")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        Button("Follow")
    }
    .padding(28)
    .background(.white)
    .cornerRadius(28)
    .shadow(color: .black, radius: 20)
    """

    static let tasksSource = """
    VStack(spacing: 0) {
        HStack(spacing: 10) {
            Text("Today")
                .font(.title2)
                .bold()
            Spacer()
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(.blue)
        }
        .padding(16)
        Divider()
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text("Write the SwiftUI parser")
            Spacer()
        }
        .padding(16)
        HStack(spacing: 12) {
            Image(systemName: "circle")
                .foregroundStyle(.secondary)
            Text("Ship the editor")
            Spacer()
        }
        .padding(16)
        HStack(spacing: 12) {
            Image(systemName: "circle")
                .foregroundStyle(.secondary)
            Text("Design the preview device")
            Spacer()
        }
        .padding(16)
    }
    .background(.white)
    .cornerRadius(24)
    .shadow(color: .black, radius: 16)
    """

    static let blankSource = """
    VStack(spacing: 16) {
        Text("Start building")
            .font(.title)
            .bold()
        Text("Edit this file, then tap Build to compile and preview your screen.")
            .font(.body)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }
    .padding(24)
    """

    static let hello = StudioTemplate(
        name: "Hello, SwiftUI",
        tagline: "A card with a logo, a title and a button.",
        symbol: "swift",
        source: helloSource
    )

    static let counter = StudioTemplate(
        name: "Counter",
        tagline: "A number, two buttons and a caption.",
        symbol: "number.circle",
        source: counterSource
    )

    static let profile = StudioTemplate(
        name: "Profile Card",
        tagline: "Avatar, name and a row of stats.",
        symbol: "person.crop.circle",
        source: profileSource
    )

    static let tasks = StudioTemplate(
        name: "Task List",
        tagline: "A header and three tappable rows.",
        symbol: "checklist",
        source: tasksSource
    )

    static let blank = StudioTemplate(
        name: "Blank",
        tagline: "An empty stack to start from scratch.",
        symbol: "plus.square",
        source: blankSource
    )

    static let all: [StudioTemplate] = [hello, counter, profile, tasks, blank]
}
