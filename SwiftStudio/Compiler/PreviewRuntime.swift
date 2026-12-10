//
//  PreviewRuntime.swift
//  SwiftStudio
//
//  The values a compiled SwiftUI file declares and changes while the preview
//  runs: @State variables and constants, the expressions that read them, the
//  conditions that branch on them and the actions Buttons perform.
//

import Foundation
import SwiftUI

#if canImport(UIKit)
import UIKit
typealias PreviewImage = UIImage
#else
struct PreviewImage {}
#endif

// MARK: - Values

enum PreviewValue: Hashable {
    case int(Int)
    case double(Double)
    case bool(Bool)
    case string(String)
    case intArray([Int])
    case doubleArray([Double])
    case stringArray([String])

    var display: String {
        switch self {
        case .int(let value): return "\(value)"
        case .double(let value): return format(value)
        case .bool(let value): return value ? "true" : "false"
        case .string(let value): return value
        case .intArray(let values): return values.map { "\($0)" }.joined(separator: ", ")
        case .doubleArray(let values): return values.map { format($0) }.joined(separator: ", ")
        case .stringArray(let values): return values.joined(separator: ", ")
        }
    }

    var boolean: Bool {
        if case .bool(let value) = self { return value }
        return false
    }

    var number: Double? {
        switch self {
        case .int(let value): return Double(value)
        case .double(let value): return value
        default: return nil
        }
    }

    var integer: Int? {
        switch self {
        case .int(let value): return value
        case .double(let value): return Int(value)
        default: return nil
        }
    }

    var text: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var elements: [PreviewValue] {
        switch self {
        case .intArray(let values): return values.map { .int($0) }
        case .doubleArray(let values): return values.map { .double($0) }
        case .stringArray(let values): return values.map { .string($0) }
        default: return []
        }
    }
}

private func format(_ value: Double) -> String {
    if value == value.rounded() {
        return "\(Int(value))"
    }
    return "\(value)"
}

// MARK: - Declarations

struct PreviewStateDeclaration: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let value: PreviewValue
}

struct PreviewBinding: Hashable {
    var name: String
    var expression: PreviewExpression
}

// MARK: - Expressions

indirect enum PreviewExpression: Hashable {
    case int(Int)
    case double(Double)
    case string(String)
    case bool(Bool)
    case reference(String)
    case castToString(PreviewExpression)
}

enum PreviewComparison: Hashable {
    case equal
    case notEqual
    case less
    case greater
    case lessOrEqual
    case greaterOrEqual
}

indirect enum PreviewCondition: Hashable {
    case reference(PreviewExpression)
    case negated(PreviewCondition)
    case compare(PreviewExpression, PreviewComparison, PreviewExpression)
    case and(PreviewCondition, PreviewCondition)
    case or(PreviewCondition, PreviewCondition)
}

enum PreviewCollection: Hashable {
    case state(String)
    case ints([Int])
    case doubles([Double])
    case strings([String])
}

// MARK: - Actions

enum PreviewAction: Hashable {
    case addInt(String, Int)
    case setInt(String, Int)
    case setDouble(String, Double)
    case toggleBool(String)
    case setBool(String, Bool)
    case setString(String, String)
}

// MARK: - Runtime

final class PreviewRuntime: ObservableObject {
    @Published private(set) var values: [String: PreviewValue]
    let images: [String: PreviewImage]
    let views: [String: ViewNode]

    var hasValues: Bool { !values.isEmpty }

    init(
        declarations: [PreviewStateDeclaration] = [],
        images: [String: PreviewImage] = [:],
        views: [String: ViewNode] = [:]
    ) {
        var initial: [String: PreviewValue] = [:]
        for declaration in declarations {
            initial[declaration.name] = declaration.value
        }
        values = initial
        self.images = images
        self.views = views
    }

    func value(for name: String) -> PreviewValue? {
        values[name]
    }

    func setValue(_ value: PreviewValue, for name: String) {
        guard values.keys.contains(name) else { return }
        values[name] = value
    }

    func image(named name: String) -> PreviewImage? {
        images[name]
    }

    // MARK: Bindings

    func boolean(for name: String) -> Bool {
        values[name]?.boolean ?? false
    }

    func boolBinding(for name: String) -> Binding<Bool> {
        Binding(
            get: { self.boolean(for: name) },
            set: { self.values[name] = .bool($0) }
        )
    }

    func stringBinding(for name: String) -> Binding<String> {
        Binding(
            get: { self.values[name]?.text ?? self.values[name]?.display ?? "" },
            set: { self.values[name] = .string($0) }
        )
    }

    func intBinding(for name: String) -> Binding<Int> {
        Binding(
            get: { self.values[name]?.integer ?? 0 },
            set: { self.values[name] = .int($0) }
        )
    }

    func doubleBinding(for name: String) -> Binding<Double> {
        Binding(
            get: { self.values[name]?.number ?? 0 },
            set: { self.values[name] = .double($0) }
        )
    }

    // MARK: Actions

    func perform(_ actions: [PreviewAction]) {
        for action in actions {
            switch action {
            case .addInt(let name, let amount):
                let current = values[name]?.integer ?? 0
                values[name] = .int(current + amount)
            case .setInt(let name, let value):
                values[name] = .int(value)
            case .setDouble(let name, let value):
                values[name] = .double(value)
            case .toggleBool(let name):
                let current = values[name]?.boolean ?? false
                values[name] = .bool(!current)
            case .setBool(let name, let value):
                values[name] = .bool(value)
            case .setString(let name, let value):
                values[name] = .string(value)
            }
        }
    }

    // MARK: Evaluation

    func elements(of collection: PreviewCollection) -> [PreviewValue] {
        switch collection {
        case .state(let name):
            return values[name]?.elements ?? []
        case .ints(let values):
            return values.map { .int($0) }
        case .doubles(let values):
            return values.map { .double($0) }
        case .strings(let values):
            return values.map { .string($0) }
        }
    }

    func evaluate(_ expression: PreviewExpression, locals: [String: PreviewValue]) -> PreviewValue {
        switch expression {
        case .int(let value):
            return .int(value)
        case .double(let value):
            return .double(value)
        case .string(let value):
            return .string(value)
        case .bool(let value):
            return .bool(value)
        case .reference(let name):
            return locals[name] ?? values[name] ?? .string(name)
        case .castToString(let inner):
            return .string(evaluate(inner, locals: locals).display)
        }
    }

    func isTrue(_ condition: PreviewCondition, locals: [String: PreviewValue]) -> Bool {
        switch condition {
        case .reference(let expression):
            return evaluate(expression, locals: locals).boolean
        case .negated(let inner):
            return !isTrue(inner, locals: locals)
        case .compare(let left, let comparison, let right):
            let leftValue = evaluate(left, locals: locals)
            let rightValue = evaluate(right, locals: locals)
            switch comparison {
            case .equal:
                return leftValue.display == rightValue.display
            case .notEqual:
                return leftValue.display != rightValue.display
            case .less, .greater, .lessOrEqual, .greaterOrEqual:
                guard let leftNumber = leftValue.number, let rightNumber = rightValue.number else {
                    return false
                }
                switch comparison {
                case .less: return leftNumber < rightNumber
                case .greater: return leftNumber > rightNumber
                case .lessOrEqual: return leftNumber <= rightNumber
                case .greaterOrEqual: return leftNumber >= rightNumber
                default: return false
                }
            }
        case .and(let left, let right):
            return isTrue(left, locals: locals) && isTrue(right, locals: locals)
        case .or(let left, let right):
            return isTrue(left, locals: locals) || isTrue(right, locals: locals)
        }
    }

    func lookup(_ text: String, locals: [String: PreviewValue]) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.hasPrefix("String("), trimmed.hasSuffix(")") {
            let inner = String(trimmed.dropFirst("String(".count).dropLast())
            return lookup(inner, locals: locals)
        }

        if let value = locals[trimmed] ?? values[trimmed] {
            return value.display
        }

        // A sum such as "count + 1".
        let terms = trimmed.split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        if terms.count == 2,
           let left = number(named: terms[0], locals: locals),
           let right = number(named: terms[1], locals: locals) {
            return format(left + right)
        }

        return trimmed
    }

    private func number(named text: String, locals: [String: PreviewValue]) -> Double? {
        if let value = Double(text) { return value }
        if let value = locals[text] ?? values[text] { return value.number }
        return nil
    }
}

// MARK: - Scope

struct PreviewScope {
    let runtime: PreviewRuntime
    var locals: [String: PreviewValue] = [:]

    func value(for name: String) -> PreviewValue? {
        locals[name] ?? runtime.value(for: name)
    }

    func scoped(_ extra: [String: PreviewValue]) -> PreviewScope {
        PreviewScope(runtime: runtime, locals: locals.merging(extra) { $1 })
    }

    func display(expression text: String) -> String {
        PreviewText.render(text, scope: self)
    }

    func lookup(_ text: String) -> String {
        runtime.lookup(text, locals: locals)
    }
}

// MARK: - Interpolated copy

enum PreviewText {
    static func render(_ template: String, scope: PreviewScope) -> String {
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
            output.append(scope.lookup(expression))
            remaining = content[content.index(after: close)...]
        }

        output.append(contentsOf: remaining)
        return output
    }
}
