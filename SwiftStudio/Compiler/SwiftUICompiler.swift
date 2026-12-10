//
//  SwiftUICompiler.swift
//  SwiftStudio
//
//  A small SwiftUI compiler: it reads Swift source, finds the app and view
//  structs, collects @State values, and builds a tree of views, conditionals
//  and ForEach loops the preview renderer can draw.
//

import Foundation

// MARK: - Tokens

enum TokenKind: Equatable {
    case identifier
    case number
    case string
    case symbol
}

struct Token: Equatable {
    let kind: TokenKind
    let text: String
    let line: Int
}

// MARK: - Compiled tree

struct ViewModifierSpec: Hashable {
    var name: String
    var args: [String]

    func value(for label: String) -> String? {
        for argument in args {
            let trimmed = argument.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix(label + ":") else { continue }
            let raw = String(trimmed.dropFirst(label.count + 1)).trimmingCharacters(in: .whitespaces)
            return raw.isEmpty ? nil : raw
        }
        return nil
    }
}

struct PreviewColorSpec: Hashable {
    var name: String?
    var red: Double?
    var green: Double?
    var blue: Double?
    var white: Double?
    var opacity: Double?
}

struct ViewNode: Identifiable, Hashable {
    enum Container: String, Hashable {
        case vstack = "VStack"
        case hstack = "HStack"
        case zstack = "ZStack"
        case scroll = "ScrollView"
        case list = "List"
        case form = "Form"
        case group = "Group"
        case section = "Section"
        case grid = "Grid"
        case gridRow = "GridRow"
        case lazyVStack = "LazyVStack"
        case lazyHStack = "LazyHStack"
        case navigationStack = "NavigationStack"
        case navigationView = "NavigationView"
        case windowGroup = "WindowGroup"
    }

    enum Leaf: Hashable {
        case text(String)
        case image(String)
        case color(PreviewColorSpec)
        case button(String, [PreviewAction])
        case toggle(String, String?)
        case textField(String, String?)
        case slider(String?, Double, Double)
        case stepper(String, String?, Double, Double)
        case spacer
        case divider
        case shape(String)
        case label(String, String)
        case progress
    }

    enum Kind: Hashable {
        case container(Container, [ViewNode])
        case leaf(Leaf)
        case conditional(PreviewCondition, [ViewNode], [ViewNode])
        case each(PreviewCollection, String, [ViewNode])
        case custom(String, [PreviewBinding])
        case empty
    }

    var id = UUID()
    var kind: Kind
    var modifiers: [ViewModifierSpec] = []

    var isEmpty: Bool {
        if case .empty = kind { return true }
        return false
    }

    var viewCount: Int {
        switch kind {
        case .container(_, let children):
            return 1 + children.reduce(0) { $0 + $1.viewCount }
        case .conditional(_, let thenBranch, let elseBranch):
            return 1 + thenBranch.reduce(0) { $0 + $1.viewCount } + elseBranch.reduce(0) { $0 + $1.viewCount }
        case .each(_, _, let children):
            return 1 + children.reduce(0) { $0 + $1.viewCount }
        case .custom:
            return 1
        case .leaf:
            return 1
        case .empty:
            return 0
        }
    }
}

// MARK: - Catalog of what the preview engine understands

enum SwiftUIViewCatalog {
    static let containers: Set<String> = [
        "VStack", "HStack", "ZStack", "ScrollView", "List", "Form", "Group",
        "Section", "Grid", "GridRow", "LazyVStack", "LazyHStack",
        "NavigationStack", "NavigationView", "WindowGroup"
    ]

    static let leaves: Set<String> = [
        "Text", "Image", "Color", "Button", "Toggle", "TextField", "Slider",
        "Stepper", "Spacer", "Divider", "Label", "Rectangle", "Circle",
        "RoundedRectangle", "Capsule", "Ellipse", "ProgressView"
    ]

    static let modifiers: Set<String> = [
        // Layout
        "padding", "safeAreaPadding", "frame", "fixedSize", "layoutPriority",
        "aspectRatio", "scaledToFit", "scaledToFill", "offset", "position",
        "zIndex", "containerRelativeFrame", "clipped", "clipShape", "cornerRadius",
        "contentShape", "ignoresSafeArea",
        // Paint
        "background", "overlay", "border", "shadow", "opacity", "blur",
        "brightness", "contrast", "saturation", "grayscale", "hueRotation",
        "colorInvert", "colorMultiply", "luminanceToAlpha", "blendMode", "mask",
        "foregroundStyle", "foregroundColor", "backgroundStyle", "tint", "accentColor",
        "symbolRenderingMode", "symbolVariant", "imageScale", "resizable",
        "interpolation", "antialiased", "renderingMode",
        // Transform
        "rotationEffect", "rotation3DEffect", "scaleEffect", "projectionEffect",
        "transformEffect",
        // Text
        "font", "fontWeight", "fontDesign", "bold", "italic", "textCase",
        "underline", "strikethrough",
        "kerning", "tracking", "baselineOffset", "lineSpacing", "lineLimit",
        "multilineTextAlignment", "minimumScaleFactor", "allowsTightening",
        "truncationMode", "monospaced", "monospacedDigit", "textSelection",
        "redacted", "unredacted", "dynamicTypeSize",
        // Controls and containers
        "buttonStyle", "toggleStyle", "labelStyle", "labelsHidden", "controlSize",
        "listStyle", "listRowBackground", "listRowSeparator", "listRowInsets",
        "scrollContentBackground", "headerProminence", "pickerStyle", "textFieldStyle",
        "keyboardType", "submitLabel", "autocorrectionDisabled",
        "textInputAutocapitalization", "scrollDismissesKeyboard", "disabled",
        "allowsHitTesting", "preferredColorScheme", "layoutDirection",
        // Accessibility
        "accessibilityLabel", "accessibilityHint", "accessibilityIdentifier",
        "accessibilityValue", "accessibilityHidden",
        // Runtime-only modifiers, accepted without effect in a static preview
        "navigationTitle", "navigationBarTitleDisplayMode", "navigationBarBackButtonHidden",
        "toolbar", "sheet", "fullScreenCover", "alert", "confirmationDialog", "popover",
        "onAppear", "onDisappear", "onChange", "onReceive", "task", "refreshable",
        "searchable", "draggable", "dropDestination", "focusable", "focusEffectDisabled",
        "onTapGesture", "onLongPressGesture", "gesture", "simultaneousGesture",
        "highPriorityGesture", "onHover", "onSubmit", "animation", "transition",
        "contentTransition", "symbolEffect", "matchedGeometryEffect", "phaseAnimator",
        "keyframeAnimator", "help", "badge", "tabViewStyle", "indexViewStyle",
        "id", "tag", "modifier", "environment", "typesettingLanguage", "hidden",
        "listRowSpacing"
    ]

    static func isView(_ name: String) -> Bool {
        containers.contains(name) || leaves.contains(name)
    }

    static var supportedViewCount: Int {
        containers.count + leaves.count
    }
}

// MARK: - Result

struct CompileResult {
    var node: ViewNode?
    var views: [String: ViewNode]
    var state: [PreviewStateDeclaration]
    var messages: [BuildMessage]
    var durationMS: Double

    var errors: Int {
        messages.filter { $0.severity == .error }.count
    }

    var warnings: Int {
        messages.filter { $0.severity == .warning }.count
    }
}

// MARK: - Compiler

enum SwiftUICompiler {
    static func compile(source: String) -> CompileResult {
        let started = Date()
        let (tokens, lexMessages) = SwiftLexer.tokenize(source)
        let parser = ViewParser(tokens: tokens)
        let program = parser.parseProgram()
        var messages = lexMessages + parser.messages

        if let root = program.root {
            messages.append(.info("Compiled \(root.viewCount) views"))
            if !program.views.isEmpty {
                let names = program.views.keys.sorted().joined(separator: ", ")
                messages.append(.info("Custom views: \(names)"))
            }
        } else if !messages.contains(where: { $0.severity == .error }) {
            messages.append(.error("No SwiftUI view found. Add a body with Text, VStack or another view."))
        }

        let duration = Date().timeIntervalSince(started) * 1000
        return CompileResult(
            node: program.root,
            views: program.views,
            state: program.state,
            messages: messages,
            durationMS: duration
        )
    }
}

// MARK: - Lexer

enum SwiftLexer {
    static func tokenize(_ source: String) -> ([Token], [BuildMessage]) {
        var tokens: [Token] = []
        var messages: [BuildMessage] = []
        var index = source.startIndex
        var line = 1

        while index < source.endIndex {
            let character = source[index]

            if character == "\n" {
                line += 1
                index = source.index(after: index)
                continue
            }

            if character.isWhitespace {
                index = source.index(after: index)
                continue
            }

            // Comments
            if character == "/" {
                let next = source.index(after: index)
                if next < source.endIndex, source[next] == "/" {
                    while index < source.endIndex, source[index] != "\n" {
                        index = source.index(after: index)
                    }
                    continue
                }
                if next < source.endIndex, source[next] == "*" {
                    let startLine = line
                    index = source.index(after: next)
                    var closed = false
                    while index < source.endIndex {
                        if source[index] == "\n" { line += 1 }
                        if source[index] == "*" {
                            let after = source.index(after: index)
                            if after < source.endIndex, source[after] == "/" {
                                index = source.index(after: after)
                                closed = true
                                break
                            }
                        }
                        index = source.index(after: index)
                    }
                    if !closed {
                        messages.append(.error("Unterminated block comment starting on line \(startLine)."))
                    }
                    continue
                }
            }

            // String literals, keeping \(interpolation) markers
            if character == "\"" {
                let startLine = line
                var text = ""
                index = source.index(after: index)
                var closed = false
                while index < source.endIndex {
                    let current = source[index]
                    if current == "\\" {
                        let next = source.index(after: index)
                        if next < source.endIndex {
                            let escaped = source[next]
                            if escaped == "(" {
                                text.append("\\(")
                                index = source.index(after: next)
                                var depth = 1
                                while index < source.endIndex {
                                    let inner = source[index]
                                    if inner == "(" { depth += 1 }
                                    if inner == ")" {
                                        depth -= 1
                                        if depth == 0 {
                                            text.append(")")
                                            index = source.index(after: index)
                                            break
                                        }
                                    }
                                    if inner == "\n" { line += 1 }
                                    text.append(inner)
                                    index = source.index(after: index)
                                }
                                continue
                            }
                            switch escaped {
                            case "n": text.append("\n")
                            case "t": text.append("\t")
                            default: text.append(escaped)
                            }
                            index = source.index(after: next)
                            continue
                        }
                    }
                    if current == "\"" {
                        index = source.index(after: index)
                        closed = true
                        break
                    }
                    if current == "\n" { line += 1 }
                    text.append(current)
                    index = source.index(after: index)
                }
                if !closed {
                    messages.append(.error("Unterminated string on line \(startLine)."))
                }
                tokens.append(Token(kind: .string, text: text, line: startLine))
                continue
            }

            // Identifiers and property wrappers
            if character.isLetter || character == "_" || character == "@" {
                var text = ""
                while index < source.endIndex {
                    let current = source[index]
                    if current.isLetter || current.isNumber || current == "_" || current == "@" {
                        text.append(current)
                        index = source.index(after: index)
                    } else {
                        break
                    }
                }
                tokens.append(Token(kind: .identifier, text: text, line: line))
                continue
            }

            // Numbers
            if character.isNumber {
                var text = ""
                var seenDot = false
                while index < source.endIndex {
                    let current = source[index]
                    if current.isNumber {
                        text.append(current)
                        index = source.index(after: index)
                    } else if current == ".", !seenDot {
                        let next = source.index(after: index)
                        if next < source.endIndex, source[next].isNumber {
                            seenDot = true
                            text.append(".")
                            index = source.index(after: index)
                        } else {
                            break
                        }
                    } else {
                        break
                    }
                }
                tokens.append(Token(kind: .number, text: text, line: line))
                continue
            }

            // Operators and punctuation
            var symbol = String(character)
            let next = source.index(after: index)
            let nextCharacter: Character? = next < source.endIndex ? source[next] : nil
            switch (character, nextCharacter) {
            case ("=", "="?): symbol = "=="
            case ("!", "="?): symbol = "!="
            case ("<", "="?): symbol = "<="
            case (">", "="?): symbol = ">="
            case ("&", "&"?): symbol = "&&"
            case ("|", "|"?): symbol = "||"
            case ("+", "="?): symbol = "+="
            case ("-", "="?): symbol = "-="
            case ("*", "="?): symbol = "*="
            case ("/", "="?): symbol = "/="
            default: break
            }
            tokens.append(Token(kind: .symbol, text: symbol, line: line))
            index = symbol.count == 2 ? source.index(after: next) : next
        }

        return (tokens, messages)
    }
}

// MARK: - Expression parser

enum ExpressionParser {
    static func parse(_ tokens: [Token]) -> PreviewExpression? {
        guard let first = tokens.first else { return nil }

        if first.kind == .identifier, first.text == "String", tokens.count >= 3,
           tokens[1].kind == .symbol, tokens[1].text == "(" {
            let inner = Array(tokens.dropFirst(2).dropLast())
            if let expression = parse(inner) {
                return .castToString(expression)
            }
        }

        switch first.kind {
        case .string:
            return .string(first.text)
        case .number:
            guard let value = Double(first.text) else { return nil }
            if value == value.rounded() { return .int(Int(value)) }
            return .double(value)
        case .identifier:
            switch first.text {
            case "true": return .bool(true)
            case "false": return .bool(false)
            default: return .reference(first.text)
            }
        case .symbol:
            return nil
        }
    }
}

// MARK: - Condition parser

enum ConditionParser {
    static func parse(_ tokens: [Token]) -> PreviewCondition? {
        var cursor = 0
        return parseOr(tokens, cursor: &cursor)
    }

    private static func parseOr(_ tokens: [Token], cursor: inout Int) -> PreviewCondition? {
        guard var condition = parseAnd(tokens, cursor: &cursor) else { return nil }
        while cursor < tokens.count, tokens[cursor].kind == .symbol, tokens[cursor].text == "||" {
            cursor += 1
            guard let right = parseAnd(tokens, cursor: &cursor) else { return condition }
            condition = .or(condition, right)
        }
        return condition
    }

    private static func parseAnd(_ tokens: [Token], cursor: inout Int) -> PreviewCondition? {
        guard var condition = parseUnary(tokens, cursor: &cursor) else { return nil }
        while cursor < tokens.count, tokens[cursor].kind == .symbol, tokens[cursor].text == "&&" {
            cursor += 1
            guard let right = parseUnary(tokens, cursor: &cursor) else { return condition }
            condition = .and(condition, right)
        }
        return condition
    }

    private static func parseUnary(_ tokens: [Token], cursor: inout Int) -> PreviewCondition? {
        if cursor < tokens.count, tokens[cursor].kind == .symbol, tokens[cursor].text == "!" {
            cursor += 1
            guard let inner = parseUnary(tokens, cursor: &cursor) else { return nil }
            return .negated(inner)
        }
        return parseComparison(tokens, cursor: &cursor)
    }

    private static func parseComparison(_ tokens: [Token], cursor: inout Int) -> PreviewCondition? {
        guard let left = parseExpression(tokens, cursor: &cursor) else { return nil }

        if cursor < tokens.count, tokens[cursor].kind == .symbol,
           let comparison = comparison(for: tokens[cursor].text) {
            cursor += 1
            guard let right = parseExpression(tokens, cursor: &cursor) else { return .reference(left) }
            return .compare(left, comparison, right)
        }

        return .reference(left)
    }

    private static func comparison(for text: String) -> PreviewComparison? {
        switch text {
        case "==": return .equal
        case "!=": return .notEqual
        case "<": return .less
        case ">": return .greater
        case "<=": return .lessOrEqual
        case ">=": return .greaterOrEqual
        default: return nil
        }
    }

    private static func parseExpression(_ tokens: [Token], cursor: inout Int) -> PreviewExpression? {
        guard cursor < tokens.count else { return nil }
        let token = tokens[cursor]

        if token.kind == .identifier, token.text == "String",
           cursor + 1 < tokens.count, tokens[cursor + 1].kind == .symbol, tokens[cursor + 1].text == "(" {
            var depth = 0
            var inner: [Token] = []
            cursor += 2
            while cursor < tokens.count {
                let item = tokens[cursor]
                if item.kind == .symbol, item.text == "(" { depth += 1 }
                if item.kind == .symbol, item.text == ")" {
                    if depth == 0 {
                        cursor += 1
                        break
                    }
                    depth -= 1
                }
                inner.append(item)
                cursor += 1
            }
            if let expression = ExpressionParser.parse(inner) {
                return .castToString(expression)
            }
            return nil
        }

        cursor += 1
        switch token.kind {
        case .string:
            return .string(token.text)
        case .number:
            guard let value = Double(token.text) else { return nil }
            if value == value.rounded() { return .int(Int(value)) }
            return .double(value)
        case .identifier:
            switch token.text {
            case "true": return .bool(true)
            case "false": return .bool(false)
            default: return .reference(token.text)
            }
        case .symbol:
            return nil
        }
    }
}

// MARK: - Collection parser

enum CollectionParser {
    static func parse(_ tokens: [Token]) -> PreviewCollection? {
        guard let first = tokens.first else { return nil }

        if first.kind == .symbol, first.text == "[" {
            var depth = 0
            var items: [[Token]] = []
            var current: [Token] = []

            for token in tokens.dropFirst() {
                if token.kind == .symbol {
                    if ["[", "{", "("].contains(token.text) { depth += 1 }
                    if token.text == "]" {
                        if depth == 0 {
                            if !current.isEmpty { items.append(current) }
                            break
                        }
                        depth -= 1
                    }
                    if ["}", ")"].contains(token.text) { depth -= 1 }
                    if token.text == ",", depth == 0 {
                        items.append(current)
                        current = []
                        continue
                    }
                }
                current.append(token)
            }

            let strings = items.compactMap { item in item.first(where: { $0.kind == .string })?.text }
            if !strings.isEmpty, strings.count == items.count {
                return .strings(strings)
            }

            let numbers = items.compactMap { item in
                item.first(where: { $0.kind == .number }).flatMap { Double($0.text) }
            }
            if !numbers.isEmpty, numbers.count == items.count {
                if numbers.allSatisfy({ $0 == $0.rounded() }) {
                    return .ints(numbers.map { Int($0) })
                }
                return .doubles(numbers)
            }

            return .strings([])
        }

        if first.kind == .identifier {
            return .state(first.text)
        }

        return nil
    }
}

// MARK: - Call arguments

private struct CallArguments {
    var groups: [[Token]] = []

    var values: [String] {
        groups.map { TokenText.normalize($0) }
    }

    var firstString: String? {
        for group in groups {
            if let token = group.first(where: { $0.kind == .string }) {
                return token.text
            }
        }
        return nil
    }

    var strings: [String] {
        groups.compactMap { group in group.first(where: { $0.kind == .string })?.text }
    }

    var display: String {
        guard var value = values.first, !value.isEmpty else { return "" }
        while value.hasPrefix(".") { value.removeFirst() }
        return value
    }

    var firstGroup: [Token] {
        groups.first ?? []
    }

    var collection: PreviewCollection? {
        CollectionParser.parse(firstGroup)
    }

    var range: (Double, Double) {
        let raw = value(for: "in") ?? ""
        let parts = raw.components(separatedBy: "...")
        if parts.count == 2,
           let lower = CallArguments.number(in: parts[0]),
           let upper = CallArguments.number(in: parts[1]) {
            return (lower, upper)
        }
        if let single = CallArguments.number(in: raw) {
            return (0, single)
        }
        return (0, 1)
    }

    func value(for label: String) -> String? {
        for argument in values {
            let trimmed = argument.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix(label + ":") else { continue }
            let raw = String(trimmed.dropFirst(label.count + 1)).trimmingCharacters(in: .whitespaces)
            return raw.isEmpty ? nil : raw
        }
        return nil
    }

    func bindingName(for label: String) -> String? {
        guard let raw = value(for: label) else { return nil }
        var name = raw.trimmingCharacters(in: .whitespaces)
        if name.hasPrefix("$") { name = String(name.dropFirst()) }
        guard !name.isEmpty else { return nil }
        return name
    }

    func bindings() -> [PreviewBinding] {
        var result: [PreviewBinding] = []
        for group in groups {
            guard group.count >= 3,
                  group[0].kind == .identifier,
                  group[1].kind == .symbol, group[1].text == ":" else { continue }
            if let expression = ExpressionParser.parse(Array(group.dropFirst(2))) {
                result.append(PreviewBinding(name: group[0].text, expression: expression))
            }
        }
        return result
    }

    func positionalExpressions() -> [PreviewExpression] {
        groups.compactMap { group in
            if group.count >= 2, group[0].kind == .identifier, group[1].kind == .symbol, group[1].text == ":" {
                return nil
            }
            return ExpressionParser.parse(group)
        }
    }

    static func number(in text: String) -> Double? {
        var digits = ""
        var seenDot = false
        for character in text {
            if character.isNumber {
                digits.append(character)
            } else if character == ".", !digits.isEmpty, !seenDot {
                seenDot = true
                digits.append(character)
            } else if !digits.isEmpty {
                break
            }
        }
        return Double(digits)
    }
}

private enum TokenText {
    static func normalize(_ tokens: [Token]) -> String {
        var result = ""
        var previousWasWord = false
        for token in tokens {
            let isWord = token.kind == .identifier || token.kind == .number
            if isWord && previousWasWord {
                result.append(" ")
            }
            result.append(token.text)
            previousWasWord = isWord
        }
        return result
    }
}

// MARK: - Parser

final class ViewParser {
    final class Context {
        var messages: [BuildMessage] = []
        var declarations: [PreviewStateDeclaration] = []
        var customNames: Set<String> = []
        var views: [String: ViewNode] = [:]
        var mutableNames: Set<String> = []
        var structs: [String: StructDeclaration] = [:]
        var structOrder: [String] = []
    }

    struct StructDeclaration {
        var name: String
        var bodyTokens: [Token]
        var properties: [String]
        var isApp: Bool
    }

    private let tokens: [Token]
    private let context: Context
    private var index = 0

    var messages: [BuildMessage] {
        context.messages
    }

    init(tokens: [Token], context: Context = Context()) {
        self.tokens = tokens
        self.context = context
    }

    // MARK: Program

    func parseProgram() -> (root: ViewNode?, views: [String: ViewNode], state: [PreviewStateDeclaration]) {
        scanTopLevel()

        for name in context.structOrder {
            guard let declaration = context.structs[name], !declaration.isApp, !declaration.bodyTokens.isEmpty else { continue }
            let parser = ViewParser(tokens: declaration.bodyTokens, context: context)
            if let node = parser.parseBody() {
                context.views[name] = node
            }
        }

        var root: ViewNode?
        for name in context.structOrder {
            guard let declaration = context.structs[name], declaration.isApp, !declaration.bodyTokens.isEmpty else { continue }
            let parser = ViewParser(tokens: declaration.bodyTokens, context: context)
            root = parser.parseBody()
            if root != nil { break }
        }
        if root == nil {
            for name in context.structOrder {
                if let node = context.views[name] {
                    root = node
                    break
                }
            }
        }
        if root == nil {
            let parser = ViewParser(tokens: tokens, context: context)
            root = parser.parseLooseRoot()
        }

        return (root, context.views, context.declarations)
    }

    // MARK: Top-level scan

    private func scanTopLevel() {
        var cursor = 0
        while cursor < tokens.count {
            let token = tokens[cursor]

            if token.kind == .identifier, token.text == "struct" {
                cursor = scanStruct(at: cursor)
                continue
            }

            if token.kind == .identifier, token.text == "@State" {
                let (declaration, next) = readDeclaration(in: tokens, at: cursor)
                if let declaration {
                    context.declarations.append(declaration)
                    context.mutableNames.insert(declaration.name)
                }
                cursor = max(next, cursor + 1)
                continue
            }

            if token.kind == .identifier, token.text == "let" {
                let (declaration, next) = readDeclaration(in: tokens, at: cursor)
                if let declaration {
                    context.declarations.append(declaration)
                }
                cursor = max(next, cursor + 1)
                continue
            }

            cursor += 1
        }
    }

    private func readDeclaration(in list: [Token], at position: Int) -> (PreviewStateDeclaration?, Int) {
        var cursor = position + 1

        while cursor < list.count {
            let token = list[cursor]
            if token.kind == .symbol, ["{", "}"].contains(token.text) {
                return (nil, position + 1)
            }
            if token.kind == .identifier, token.text == "var" || token.text == "let" {
                break
            }
            cursor += 1
        }

        guard cursor + 1 < list.count, list[cursor + 1].kind == .identifier else {
            return (nil, position + 1)
        }
        let name = list[cursor + 1].text
        cursor += 2

        var depth = 0
        while cursor < list.count {
            let token = list[cursor]
            if token.kind == .symbol, token.text == "{" { return (nil, cursor) }
            if token.kind == .symbol, ["(", "["].contains(token.text) { depth += 1 }
            if token.kind == .symbol, [")", "]"].contains(token.text) { depth -= 1 }
            if token.kind == .symbol, token.text == "=", depth == 0 { break }
            cursor += 1
        }
        guard cursor < list.count, list[cursor].text == "=" else { return (nil, cursor) }
        cursor += 1

        guard let value = readValue(from: list, at: &cursor) else {
            return (nil, cursor)
        }

        return (PreviewStateDeclaration(name: name, value: value), cursor)
    }

    private func readValue(from list: [Token], at cursor: inout Int) -> PreviewValue? {
        guard cursor < list.count else { return nil }
        let token = list[cursor]

        if token.kind == .symbol, token.text == "[" {
            var depth = 0
            var items: [[Token]] = []
            var current: [Token] = []
            cursor += 1
            while cursor < list.count {
                let item = list[cursor]
                if item.kind == .symbol {
                    if ["[", "{", "("].contains(item.text) { depth += 1 }
                    if item.text == "]", depth <= 0 {
                        if !current.isEmpty { items.append(current) }
                        cursor += 1
                        break
                    }
                    if ["]", "}", ")"].contains(item.text) { depth -= 1 }
                    if item.text == ",", depth == 0 {
                        items.append(current)
                        current = []
                        cursor += 1
                        continue
                    }
                }
                current.append(item)
                cursor += 1
            }

            let strings = items.compactMap { item in item.first(where: { $0.kind == .string })?.text }
            if !strings.isEmpty, strings.count == items.count {
                return .stringArray(strings)
            }
            let numbers = items.compactMap { item in
                item.first(where: { $0.kind == .number }).flatMap { Double($0.text) }
            }
            if !numbers.isEmpty, numbers.count == items.count {
                if numbers.allSatisfy({ $0 == $0.rounded() }) {
                    return .intArray(numbers.map { Int($0) })
                }
                return .doubleArray(numbers)
            }
            return .stringArray([])
        }

        if token.kind == .number, let number = Double(token.text) {
            cursor += 1
            if number == number.rounded() { return .int(Int(number)) }
            return .double(number)
        }
        if token.kind == .string {
            cursor += 1
            return .string(token.text)
        }
        if token.kind == .identifier {
            cursor += 1
            switch token.text {
            case "true": return .bool(true)
            case "false": return .bool(false)
            case "Int": return .int(0)
            case "Double": return .double(0)
            case "Bool": return .bool(false)
            case "String": return .string("")
            default: return .string(token.text)
            }
        }

        cursor += 1
        return nil
    }

    private func scanStruct(at position: Int) -> Int {
        var cursor = position + 1
        guard cursor < tokens.count, tokens[cursor].kind == .identifier else { return position + 1 }
        let name = tokens[cursor].text
        cursor += 1

        var isApp = false
        while cursor < tokens.count, !(tokens[cursor].kind == .symbol && tokens[cursor].text == "{") {
            if tokens[cursor].kind == .identifier, tokens[cursor].text == "App" {
                isApp = true
            }
            cursor += 1
        }
        guard cursor < tokens.count else { return position + 1 }

        var depth = 0
        var end = cursor
        while end < tokens.count {
            if tokens[end].kind == .symbol {
                if tokens[end].text == "{" { depth += 1 }
                if tokens[end].text == "}" {
                    depth -= 1
                    if depth == 0 { break }
                }
            }
            end += 1
        }

        let memberTokens = Array(tokens[(cursor + 1)..<min(end, tokens.count)])
        var bodyTokens: [Token] = []
        var properties: [String] = []
        var memberIndex = 0
        var level = 0

        while memberIndex < memberTokens.count {
            let token = memberTokens[memberIndex]

            if token.kind == .symbol, token.text == "{" { level += 1; memberIndex += 1; continue }
            if token.kind == .symbol, token.text == "}" { level -= 1; memberIndex += 1; continue }

            if level == 0, token.kind == .identifier, token.text == "@State" {
                let (declaration, next) = readDeclaration(in: memberTokens, at: memberIndex)
                if let declaration {
                    context.declarations.append(declaration)
                    context.mutableNames.insert(declaration.name)
                }
                memberIndex = max(next, memberIndex + 1)
                continue
            }

            if level == 0, token.kind == .identifier, token.text == "var" || token.text == "let",
               memberIndex + 1 < memberTokens.count, memberTokens[memberIndex + 1].kind == .identifier {
                let memberName = memberTokens[memberIndex + 1].text

                if memberName == "body" {
                    var scan = memberIndex + 2
                    while scan < memberTokens.count, !(memberTokens[scan].kind == .symbol && memberTokens[scan].text == "{") {
                        scan += 1
                    }
                    var innerDepth = 0
                    var innerEnd = scan
                    while innerEnd < memberTokens.count {
                        if memberTokens[innerEnd].kind == .symbol {
                            if memberTokens[innerEnd].text == "{" { innerDepth += 1 }
                            if memberTokens[innerEnd].text == "}" {
                                innerDepth -= 1
                                if innerDepth == 0 { break }
                            }
                        }
                        innerEnd += 1
                    }
                    bodyTokens = Array(memberTokens[(scan + 1)..<min(innerEnd, memberTokens.count)])
                    memberIndex = min(innerEnd + 1, memberTokens.count)
                    continue
                }

                properties.append(memberName)
                var scan = memberIndex + 2
                var skipDepth = 0
                while scan < memberTokens.count {
                    let item = memberTokens[scan]
                    if item.kind == .symbol, item.text == "{" { skipDepth += 1 }
                    if item.kind == .symbol, item.text == "}" {
                        if skipDepth == 0 { break }
                        skipDepth -= 1
                    }
                    if skipDepth == 0, item.kind == .identifier,
                       ["var", "let", "@State", "func", "init"].contains(item.text) {
                        break
                    }
                    scan += 1
                }
                memberIndex = max(scan, memberIndex + 2)
                continue
            }

            memberIndex += 1
        }

        context.structs[name] = StructDeclaration(name: name, bodyTokens: bodyTokens, properties: properties, isApp: isApp)
        context.structOrder.append(name)
        if !isApp, !bodyTokens.isEmpty {
            context.customNames.insert(name)
        }

        return min(end + 1, tokens.count)
    }

    // MARK: Body

    func parseBody() -> ViewNode? {
        skipToFirstContent()
        guard index < tokens.count else { return nil }

        let token = tokens[index]
        if token.kind == .identifier, token.text == "if" || token.text == "ForEach" {
            var children: [ViewNode] = []
            while index < tokens.count {
                let before = index
                if let node = parseContent() {
                    children.append(node)
                }
                if index == before { index += 1 }
            }
            return ViewNode(kind: .container(.vstack, children))
        }

        return parseViewExpression()
    }

    func parseLooseRoot() -> ViewNode? {
        index = 0
        skipToFirstContent()
        guard index < tokens.count else { return nil }
        return parseViewExpression()
    }

    private func skipToFirstContent() {
        while index < tokens.count {
            let token = tokens[index]
            if token.kind == .identifier {
                if token.text == "if" || token.text == "ForEach" { return }
                if SwiftUIViewCatalog.isView(token.text) || context.customNames.contains(token.text) { return }
            }
            index += 1
        }
    }

    // MARK: Content

    private func parseChildren() -> [ViewNode] {
        var children: [ViewNode] = []

        while index < tokens.count {
            if peek("}") {
                index += 1
                return children
            }

            let before = index
            if let node = parseContent() {
                children.append(node)
            }
            if index == before { index += 1 }
        }

        context.messages.append(.error("Missing closing '}'. Check that every brace has a matching pair."))
        return children
    }

    private func parseContent() -> ViewNode? {
        guard index < tokens.count else { return nil }
        let token = tokens[index]

        if token.kind == .identifier {
            switch token.text {
            case "if":
                return parseConditional()
            case "ForEach":
                return parseForEach()
            default:
                break
            }

            if SwiftUIViewCatalog.isView(token.text) || context.customNames.contains(token.text) {
                return parseViewExpression()
            }

            context.messages.append(.warning("Unsupported view \(token.text) was skipped.", line: token.line))
            skipExpression()
            return nil
        }

        index += 1
        return nil
    }

    private func parseConditional() -> ViewNode? {
        guard index < tokens.count, tokens[index].text == "if" else { return nil }
        index += 1

        var conditionTokens: [Token] = []
        while index < tokens.count, !(tokens[index].kind == .symbol && tokens[index].text == "{") {
            conditionTokens.append(tokens[index])
            index += 1
        }
        guard peek("{") else {
            context.messages.append(.error("Missing '{' after if."))
            return nil
        }
        index += 1
        let thenChildren = parseChildren()

        var otherwise: [ViewNode] = []
        if index < tokens.count, tokens[index].kind == .identifier, tokens[index].text == "else" {
            index += 1
            if index < tokens.count, tokens[index].kind == .identifier, tokens[index].text == "if" {
                if let nested = parseConditional() {
                    otherwise = [nested]
                }
            } else if peek("{") {
                index += 1
                otherwise = parseChildren()
            }
        }

        let condition = ConditionParser.parse(conditionTokens) ?? .reference(.bool(true))
        return ViewNode(kind: .conditional(condition, thenChildren, otherwise))
    }

    private func parseForEach() -> ViewNode? {
        guard index < tokens.count, tokens[index].text == "ForEach" else { return nil }
        let line = tokens[index].line
        index += 1

        let arguments = parseCallArguments()
        guard peek("{") else {
            context.messages.append(.error("Missing '{' after ForEach on line \(line).", line: line))
            return nil
        }
        index += 1

        var itemName = "item"
        if index + 1 < tokens.count,
           tokens[index].kind == .identifier, tokens[index + 1].kind == .identifier,
           tokens[index + 1].text == "in" {
            itemName = tokens[index].text
            index += 2
        } else if index < tokens.count, tokens[index].kind == .identifier, tokens[index].text == "in" {
            index += 1
        }

        let children = parseChildren()
        let collection = arguments.collection ?? .strings([])
        return ViewNode(kind: .each(collection, itemName, children))
    }

    // MARK: Views

    private func parseViewExpression() -> ViewNode? {
        guard index < tokens.count, tokens[index].kind == .identifier else { return nil }
        let name = tokens[index].text
        let line = tokens[index].line
        index += 1

        var node: ViewNode

        if context.customNames.contains(name) {
            let arguments = parseCallArguments()
            var bindings = arguments.bindings()

            let positional = arguments.positionalExpressions()
            let properties = context.structs[name]?.properties ?? []
            for (offset, expression) in positional.enumerated() where offset < properties.count {
                bindings.append(PreviewBinding(name: properties[offset], expression: expression))
            }

            if peek("{") {
                skipBalanced("{", "}")
            }

            node = ViewNode(kind: .custom(name, bindings))
        } else if let container = ViewNode.Container(rawValue: name) {
            _ = parseCallArguments()
            guard peek("{") else {
                context.messages.append(.error("Missing '{' after \(name) on line \(line).", line: line))
                return nil
            }
            index += 1
            var children = parseChildren()

            if container == .section {
                if hasLabel("header") {
                    children.insert(contentsOf: parseChildren(), at: 0)
                }
                if hasLabel("footer") {
                    children.append(contentsOf: parseChildren())
                }
            }

            node = ViewNode(kind: .container(container, children))
        } else if SwiftUIViewCatalog.leaves.contains(name) {
            guard let leaf = parseLeaf(named: name, line: line) else { return nil }
            node = ViewNode(kind: .leaf(leaf))
        } else {
            context.messages.append(.warning("View \(name) is not supported and was skipped.", line: line))
            skipExpression()
            return nil
        }

        node.modifiers = parseModifiers()
        return node
    }

    private func parseLeaf(named name: String, line: Int) -> ViewNode.Leaf? {
        switch name {
        case "Color":
            if index < tokens.count, tokens[index].kind == .symbol, tokens[index].text == ".",
               index + 1 < tokens.count, tokens[index + 1].kind == .identifier {
                let color = PreviewColorSpec(name: tokens[index + 1].text)
                index += 2
                return .color(color)
            }
            let arguments = parseCallArguments()
            var spec = PreviewColorSpec()
            spec.red = arguments.value(for: "red").flatMap(CallArguments.number(in:))
            spec.green = arguments.value(for: "green").flatMap(CallArguments.number(in:))
            spec.blue = arguments.value(for: "blue").flatMap(CallArguments.number(in:))
            spec.white = arguments.value(for: "white").flatMap(CallArguments.number(in:))
            spec.opacity = arguments.value(for: "opacity").flatMap(CallArguments.number(in:))
            return .color(spec)
        case "Text":
            let arguments = parseCallArguments()
            return .text(arguments.firstString ?? arguments.display)
        case "Image":
            let arguments = parseCallArguments()
            let value = arguments.firstString ?? arguments.display
            return .image(value.isEmpty ? "photo" : value)
        case "Button":
            let arguments = parseCallArguments()
            let title = arguments.firstString ?? arguments.display
            let inner = parseBraceBlockTokens()
            return .button(title.isEmpty ? "Button" : title, parseActions(from: inner))
        case "Toggle":
            let arguments = parseCallArguments()
            let title = arguments.firstString ?? "Toggle"
            let binding = arguments.bindingName(for: "isOn") ?? arguments.bindingName(for: "")
            if peek("{") { skipBalanced("{", "}") }
            return .toggle(title, binding)
        case "TextField":
            let arguments = parseCallArguments()
            let prompt = arguments.firstString ?? "Text"
            let binding = arguments.bindingName(for: "text") ?? arguments.bindingName(for: "")
            return .textField(prompt, binding)
        case "Slider":
            let arguments = parseCallArguments()
            let binding = arguments.bindingName(for: "value")
            let range = arguments.range
            return .slider(binding, range.0, range.1)
        case "Stepper":
            let arguments = parseCallArguments()
            let title = arguments.firstString ?? "Stepper"
            let binding = arguments.bindingName(for: "value")
            let range = arguments.range
            return .stepper(title, binding, range.0, range.1)
        case "Spacer":
            _ = parseCallArguments()
            return .spacer
        case "Divider":
            _ = parseCallArguments()
            return .divider
        case "Label":
            let arguments = parseCallArguments()
            let title = arguments.strings.first ?? ""
            let symbol = arguments.strings.count > 1 ? arguments.strings[1] : ""
            return .label(title, symbol)
        case "Rectangle", "Circle", "RoundedRectangle", "Capsule", "Ellipse":
            _ = parseCallArguments()
            return .shape(name)
        case "ProgressView":
            _ = parseCallArguments()
            return .progress
        default:
            context.messages.append(.warning("View \(name) is not supported yet and was skipped.", line: line))
            skipExpression()
            return nil
        }
    }

    // MARK: Modifiers

    private func parseModifiers() -> [ViewModifierSpec] {
        var specs: [ViewModifierSpec] = []
        while index + 1 < tokens.count,
              tokens[index].kind == .symbol, tokens[index].text == ".",
              tokens[index + 1].kind == .identifier {
            let name = tokens[index + 1].text
            let line = tokens[index].line
            index += 2
            let arguments = parseCallArguments()
            if SwiftUIViewCatalog.modifiers.contains(name) {
                specs.append(ViewModifierSpec(name: name, args: arguments.values))
            } else {
                context.messages.append(.warning("Modifier .\(name) is not supported and was skipped.", line: line))
            }
        }
        return specs
    }

    // MARK: Actions

    private func parseActions(from block: [Token]) -> [PreviewAction] {
        guard !block.isEmpty, !context.mutableNames.isEmpty else { return [] }
        var actions: [PreviewAction] = []
        var cursor = 0

        while cursor < block.count {
            let token = block[cursor]
            guard token.kind == .identifier, context.mutableNames.contains(token.text) else {
                cursor += 1
                continue
            }
            let name = token.text
            let following = cursor + 1 < block.count ? block[cursor + 1] : nil

            // count += 1 / count -= 1
            if let following, following.kind == .symbol, following.text == "+=" || following.text == "-=" {
                if cursor + 2 < block.count, block[cursor + 2].kind == .number {
                    let value = Int(Double(block[cursor + 2].text) ?? 1)
                    actions.append(.addInt(name, following.text == "+=" ? value : -value))
                    cursor += 3
                    continue
                }
            }

            // isOn.toggle()
            if let following, following.kind == .symbol, following.text == ".",
               cursor + 2 < block.count, block[cursor + 2].kind == .identifier, block[cursor + 2].text == "toggle" {
                actions.append(.toggleBool(name))
                cursor += 3
                if cursor < block.count, block[cursor].text == "(" { cursor += 1 }
                if cursor < block.count, block[cursor].text == ")" { cursor += 1 }
                continue
            }

            // count = 0 / isOn = !isOn / name = "Swift"
            if let following, following.kind == .symbol, following.text == "=" {
                var rhs: [Token] = []
                var scan = cursor + 2
                while scan < block.count {
                    let candidate = block[scan]
                    if !rhs.isEmpty, candidate.kind == .identifier, context.mutableNames.contains(candidate.text),
                       scan + 1 < block.count, block[scan + 1].kind == .symbol,
                       ["=", "+=", "-=", ".", "+", "-"].contains(block[scan + 1].text) {
                        break
                    }
                    rhs.append(candidate)
                    scan += 1
                }
                actions.append(contentsOf: assignmentActions(to: name, rhs: rhs))
                cursor = max(scan, cursor + 2)
                continue
            }

            cursor += 1
        }

        return actions
    }

    private func assignmentActions(to name: String, rhs: [Token]) -> [PreviewAction] {
        guard let first = rhs.first else { return [] }

        if first.kind == .symbol, first.text == "!" {
            return [.toggleBool(name)]
        }
        if first.kind == .number, let value = Double(first.text) {
            if value == value.rounded() {
                return [.setInt(name, Int(value))]
            }
            return [.setDouble(name, value)]
        }
        if first.kind == .string {
            return [.setString(name, first.text)]
        }
        if first.kind == .identifier {
            if first.text == "true" { return [.setBool(name, true)] }
            if first.text == "false" { return [.setBool(name, false)] }
            if first.text == name, rhs.count >= 3,
               rhs[1].kind == .symbol, rhs[1].text == "+" || rhs[1].text == "-",
               rhs[2].kind == .number {
                let value = Int(Double(rhs[2].text) ?? 1)
                return [.addInt(name, rhs[1].text == "+" ? value : -value)]
            }
        }

        return []
    }

    // MARK: Token helpers

    private func peek(_ symbol: String) -> Bool {
        guard index < tokens.count else { return false }
        return tokens[index].kind == .symbol && tokens[index].text == symbol
    }

    /// Consumes `label: { ... }` and leaves the block's tokens to parse.
    private func hasLabel(_ label: String) -> Bool {
        guard index + 2 < tokens.count,
              tokens[index].kind == .identifier, tokens[index].text == label,
              tokens[index + 1].kind == .symbol, tokens[index + 1].text == ":",
              tokens[index + 2].kind == .symbol, tokens[index + 2].text == "{" else {
            return false
        }
        index += 3
        return true
    }

    private func parseCallArguments() -> CallArguments {
        guard peek("(") else { return CallArguments() }
        index += 1

        var groups: [[Token]] = []
        var current: [Token] = []
        var depth = 0

        while index < tokens.count {
            let token = tokens[index]
            if token.kind == .symbol {
                switch token.text {
                case "(", "[", "{":
                    depth += 1
                    current.append(token)
                case ")", "]", "}":
                    if depth == 0 {
                        index += 1
                        if !current.isEmpty { groups.append(current) }
                        return CallArguments(groups: groups)
                    }
                    depth -= 1
                    current.append(token)
                case "," where depth == 0:
                    groups.append(current)
                    current = []
                default:
                    current.append(token)
                }
            } else {
                current.append(token)
            }
            index += 1
        }

        context.messages.append(.error("Missing closing ')' in view arguments."))
        if !current.isEmpty { groups.append(current) }
        return CallArguments(groups: groups)
    }

    private func parseBraceBlockTokens() -> [Token] {
        guard peek("{") else { return [] }
        var depth = 0
        var collected: [Token] = []

        while index < tokens.count {
            let token = tokens[index]
            if token.kind == .symbol {
                if token.text == "{" {
                    depth += 1
                    if depth == 1 {
                        index += 1
                        continue
                    }
                }
                if token.text == "}" {
                    depth -= 1
                    if depth == 0 {
                        index += 1
                        return collected
                    }
                }
            }
            if depth >= 1 { collected.append(token) }
            index += 1
        }

        return collected
    }

    private func skipBalanced(_ open: String, _ close: String) {
        guard peek(open) else { return }
        var depth = 0
        while index < tokens.count {
            let token = tokens[index]
            if token.kind == .symbol {
                if token.text == open { depth += 1 }
                if token.text == close {
                    depth -= 1
                    if depth == 0 {
                        index += 1
                        return
                    }
                }
            }
            index += 1
        }
    }

    private func skipExpression() {
        if index < tokens.count, tokens[index].kind == .identifier {
            index += 1
        }
        if peek("(") { skipBalanced("(", ")") }
        if peek("{") { skipBalanced("{", "}") }
        while peek("."), index + 1 < tokens.count, tokens[index + 1].kind == .identifier {
            index += 2
            if peek("(") { skipBalanced("(", ")") }
            if peek("{") { skipBalanced("{", "}") }
        }
    }
}
