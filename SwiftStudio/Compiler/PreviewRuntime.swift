//
//  PreviewRuntime.swift
//  SwiftStudio
//
//  Live state for the interactive preview: values declared with @State,
//  the actions a Button or Toggle performs, and value interpolation.
//

import Foundation
import SwiftUI
import UIKit

// MARK: - Values

enum PreviewStateValue: Hashable {
    case int(Int)
    case bool(Bool)
    case string(String)

    var display: String {
        switch self {
        case .int(let value): return "\(value)"
        case .bool(let value): return value ? "true" : "false"
        case .string(let value): return value
        }
    }

    var boolean: Bool {
        if case .bool(let value) = self {
            return value
        }
        return false
    }
}

struct PreviewStateDeclaration: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let value: PreviewStateValue
}

// MARK: - Actions

enum PreviewAction: Hashable {
    case addInt(String, Int)
    case setInt(String, Int)
    case toggleBool(String)
    case setBool(String, Bool)
    case setString(String, String)
}

// MARK: - Runtime

final class PreviewRuntime: ObservableObject {
    @Published private(set) var values: [String: PreviewStateValue]
    let images: [String: UIImage]

    var hasValues: Bool { !values.isEmpty }

    init(declarations: [PreviewStateDeclaration] = [], images: [String: UIImage] = [:]) {
        var initial: [String: PreviewStateValue] = [:]
        for declaration in declarations {
            initial[declaration.name] = declaration.value
        }
        values = initial
        self.images = images
    }

    func image(named name: String) -> UIImage? {
        images[name]
    }

    func boolean(for name: String) -> Bool {
        values[name]?.boolean ?? false
    }

    func binding(for name: String) -> Binding<Bool> {
        Binding(
            get: { self.boolean(for: name) },
            set: { self.setBool($0, for: name) }
        )
    }

    func setBool(_ value: Bool, for name: String) {
        guard values.keys.contains(name) else { return }
        values[name] = .bool(value)
    }

    func perform(_ actions: [PreviewAction]) {
        for action in actions {
            switch action {
            case .addInt(let name, let amount):
                let current = integer(for: name)
                values[name] = .int(current + amount)
            case .setInt(let name, let value):
                values[name] = .int(value)
            case .toggleBool(let name):
                values[name] = .bool(!boolean(for: name))
            case .setBool(let name, let value):
                values[name] = .bool(value)
            case .setString(let name, let value):
                values[name] = .string(value)
            }
        }
    }

    private func integer(for name: String) -> Int {
        if case .int(let value) = values[name] {
            return value
        }
        return 0
    }

    func display(expression: String) -> String {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("String("), trimmed.hasSuffix(")") {
            let inner = String(trimmed.dropFirst("String(".count).dropLast())
            return display(expression: inner)
        }
        if let value = values[trimmed] {
            return value.display
        }
        return trimmed
    }
}

// MARK: - Interpolated copy

enum PreviewText {
    static func render(_ template: String, runtime: PreviewRuntime) -> String {
        guard template.contains("\\(") else { return template }

        var remaining = Substring(template)
        var output = ""

        while let start = remaining.range(of: "\\(") {
            output.append(contentsOf: remaining[..<start.lowerBound])

            let content = remaining[start.upperBound...]
            var depth = 1
            var cursor = content.startIndex
            var closing: Substring.Index?

            while cursor < content.endIndex {
                let character = content[cursor]
                if character == "(" {
                    depth += 1
                }
                if character == ")" {
                    depth -= 1
                    if depth == 0 {
                        closing = cursor
                        break
                    }
                }
                cursor = content.index(after: cursor)
            }

            guard let close = closing else {
                output.append(contentsOf: remaining[start.lowerBound...])
                return output
            }

            let expression = String(content[..<close])
            output.append(runtime.display(expression: expression))
            remaining = content[content.index(after: close)...]
        }

        output.append(contentsOf: remaining)
        return output
    }
}
