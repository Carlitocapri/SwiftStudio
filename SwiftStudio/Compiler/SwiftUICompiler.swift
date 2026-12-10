//
//  SwiftUICompiler.swift
//  SwiftStudio
//
//  A small SwiftUI source compiler: it tokenizes Swift, extracts the first
//  view expression it finds, and builds a tree the preview renderer can draw.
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

// MARK: - Compiled view tree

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

struct ViewNode: Identifiable, Hashable {
    enum Container: String, Hashable {
        case vstack = "VStack"
        case hstack = "HStack"
        case zstack = "ZStack"
        case scroll = "ScrollView"
        case list = "List"
        case form = "Form"
        case group = "Group"
        case navigationStack = "NavigationStack"
        case navigationView = "NavigationView"
    }

    enum Leaf: Hashable {
        case text(String)
        case image(String)
        case color(PreviewColorSpec)
        case button(String, [PreviewAction])
        case toggle(String, String?)
        case spacer
        case divider
        case shape(String)
        case label(String, String)
        case progress
    }

    var id = UUID()
    var container: Container?
    var leaf: Leaf?
    var children: [ViewNode] = []
    var modifiers: [ViewModifierSpec] = []

    var viewCount: Int {
        1 + children.reduce(0) { $0 + $1.viewCount }
    }
}

// MARK: - Color literal

struct PreviewColorSpec: Hashable {
    var name: String?
    var red: Double?
    var green: Double?
    var blue: Double?
    var white: Double?
    var opacity: Double?
}

// MARK: - Catalog of what the preview engine understands

enum SwiftUIViewCatalog {
    static let containers: Set<String> = [
        "VStack", "HStack", "ZStack", "ScrollView", "List", "Form", "Group",
        "NavigationStack", "NavigationView"
    ]

    static let leaves: Set<String> = [
        "Text", "Image", "Color", "Button", "Toggle", "Spacer", "Divider", "Label",
        "Rectangle", "Circle", "RoundedRectangle", "Capsule", "ProgressView"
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

// MARK: - Compiler entry point

enum SwiftUICompiler {
    static func compile(source: String) -> CompileResult {
        let started = Date()
        let (tokens, lexMessages) = SwiftLexer.tokenize(source)
        let parser = ViewParser(tokens: tokens)
        let node = parser.parse()
        var messages = lexMessages + parser.messages

        if let node {
            messages.append(.info("Parsed \(node.viewCount) views"))
        } else if !messages.contains(where: { $0.severity == .error }) {
            messages.append(.error("No SwiftUI view found. Start with Text, VStack or another view."))
        }

        let duration = Date().timeIntervalSince(started) * 1000
        return CompileResult(node: node, state: parser.declarations, messages: messages, durationMS: duration)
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

            // String literals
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
                                // Keep \\(expression) intact so the preview can evaluate it live.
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

            tokens.append(Token(kind: .symbol, text: String(character), line: line))
            index = source.index(after: index)
        }

        return (tokens, messages)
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
        while value.hasPrefix(".") {
            value.removeFirst()
        }
        return value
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
    private let tokens: [Token]
    private var index = 0
    private(set) var messages: [BuildMessage] = []
    private(set) var declarations: [PreviewStateDeclaration] = []
    private var stateNames: Set<String> = []

    init(tokens: [Token]) {
        self.tokens = tokens
    }

    func parse() -> ViewNode? {
        declarations = parseStateDeclarations()
        stateNames = Set(declarations.map { $0.name })
        guard let start = findViewStart() else { return nil }
        index = start
        return parseViewExpression()
    }

    // MARK: Locating the first view in the file

    private func findViewStart() -> Int? {
        var firstLeaf: Int?
        for position in tokens.indices where tokens[position].kind == .identifier {
            let name = tokens[position].text
            if SwiftUIViewCatalog.containers.contains(name) {
                return position
            }
            if firstLeaf == nil, SwiftUIViewCatalog.leaves.contains(name) {
                let next = position + 1
                if next < tokens.count, tokens[next].kind == .symbol,
                   tokens[next].text == "(" || tokens[next].text == "{" {
                    firstLeaf = position
                }
            }
        }
        return firstLeaf
    }

    // MARK: Views

    private func parseViewExpression() -> ViewNode? {
        guard index < tokens.count, tokens[index].kind == .identifier else { return nil }
        let name = tokens[index].text
        guard SwiftUIViewCatalog.isView(name) else { return nil }
        let line = tokens[index].line
        index += 1

        var node = ViewNode()

        if let container = ViewNode.Container(rawValue: name) {
            node.container = container
            _ = parseCallArguments()
            guard peekSymbol("{") else {
                messages.append(.error("Missing '{' after \(name) on line \(line).", line: line))
                return nil
            }
            index += 1
            node.children = parseChildren()
        } else {
            node.leaf = parseLeaf(named: name, line: line)
        }

        node.modifiers = parseModifiers()
        return node
    }

    private func parseLeaf(named name: String, line: Int) -> ViewNode.Leaf? {
        switch name {
        case "Text":
            let arguments = parseCallArguments()
            return .text(arguments.firstString ?? arguments.display)
        case "Image":
            let arguments = parseCallArguments()
            let value = arguments.firstString ?? arguments.display
            return .image(value.isEmpty ? "photo" : value)
        case "Color":
            return parseColorLeaf()
        case "Button":
            let arguments = parseCallArguments()
            let inner = parseBraceBlockTokens()
            let title = arguments.firstString ?? arguments.display
            return .button(title.isEmpty ? "Button" : title, parseActions(from: inner))
        case "Toggle":
            let arguments = parseCallArguments()
            let binding = arguments.value(for: "isOn").map(bindingName(from:))
            if peekSymbol("{") {
                skipBalanced("{", "}")
            }
            let title = arguments.strings.first ?? "Toggle"
            return .toggle(title, binding)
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
        case "Rectangle", "Circle", "RoundedRectangle", "Capsule":
            _ = parseCallArguments()
            return .shape(name)
        case "ProgressView":
            _ = parseCallArguments()
            return .progress
        default:
            messages.append(.warning("View \(name) is not supported yet and was skipped.", line: line))
            skipRemainingExpression()
            return nil
        }
    }

    private func parseColorLeaf() -> ViewNode.Leaf {
        var spec = PreviewColorSpec()

        if index < tokens.count, tokens[index].kind == .symbol, tokens[index].text == ".",
           index + 1 < tokens.count, tokens[index + 1].kind == .identifier {
            spec.name = tokens[index + 1].text
            index += 2
        } else if peekSymbol("(") {
            let arguments = parseCallArguments()
            spec.red = arguments.value(for: "red").flatMap(Self.number(in:))
            spec.green = arguments.value(for: "green").flatMap(Self.number(in:))
            spec.blue = arguments.value(for: "blue").flatMap(Self.number(in:))
            spec.white = arguments.value(for: "white").flatMap(Self.number(in:))
            spec.opacity = arguments.value(for: "opacity").flatMap(Self.number(in:))
        }

        return .color(spec)
    }

    private func parseChildren() -> [ViewNode] {
        var children: [ViewNode] = []

        while index < tokens.count {
            if peekSymbol("}") {
                index += 1
                return children
            }

            let token = tokens[index]

            if token.kind == .identifier, token.text == "if" || token.text == "else" {
                var scan = index
                while scan < tokens.count, tokens[scan].kind != .symbol || tokens[scan].text != "{" {
                    scan += 1
                }
                if scan < tokens.count {
                    index = scan + 1
                    children.append(contentsOf: parseChildren())
                } else {
                    index = tokens.count
                }
                continue
            }

            if token.kind == .identifier, SwiftUIViewCatalog.isView(token.text) {
                if let child = parseViewExpression() {
                    children.append(child)
                } else {
                    index += 1
                }
                continue
            }

            if token.kind == .identifier {
                messages.append(.warning("Unsupported view \(token.text) was skipped.", line: token.line))
                skipRemainingExpression()
                continue
            }

            index += 1
        }

        messages.append(.error("Missing closing '}'. Check that every brace has a matching pair."))
        return children
    }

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
                messages.append(.warning("Modifier .\(name) is not supported and was skipped.", line: line))
            }
        }
        return specs
    }

    // MARK: State and actions

    private func bindingName(from value: String) -> String {
        var name = value.trimmingCharacters(in: .whitespaces)
        if name.hasPrefix("$") {
            name = String(name.dropFirst())
        }
        return name
    }

    private func parseStateDeclarations() -> [PreviewStateDeclaration] {
        var declarations: [PreviewStateDeclaration] = []
        var seen: Set<String> = []
        var cursor = 0

        while cursor < tokens.count {
            guard tokens[cursor].kind == .identifier, tokens[cursor].text == "@State" else {
                cursor += 1
                continue
            }

            var scan = cursor + 1
            while scan < tokens.count, !(tokens[scan].kind == .identifier && tokens[scan].text == "var") {
                if tokens[scan].kind == .symbol, tokens[scan].text == "{" { break }
                scan += 1
            }
            guard scan + 1 < tokens.count,
                  tokens[scan].kind == .identifier, tokens[scan].text == "var",
                  tokens[scan + 1].kind == .identifier else {
                cursor += 1
                continue
            }

            let name = tokens[scan + 1].text
            var scan2 = scan + 2
            var annotation: String?
            if scan2 < tokens.count, tokens[scan2].kind == .symbol, tokens[scan2].text == ":" {
                scan2 += 1
                if scan2 < tokens.count, tokens[scan2].kind == .identifier {
                    annotation = tokens[scan2].text
                    scan2 += 1
                }
            }
            while scan2 < tokens.count, !(tokens[scan2].kind == .symbol && tokens[scan2].text == "=") {
                if tokens[scan2].kind == .symbol, tokens[scan2].text == "{" { break }
                scan2 += 1
            }
            guard scan2 + 1 < tokens.count,
                  tokens[scan2].kind == .symbol, tokens[scan2].text == "=" else {
                cursor = scan2
                continue
            }

            let valueToken = tokens[scan2 + 1]
            var value: PreviewStateValue?
            switch valueToken.kind {
            case .number:
                if let number = Double(valueToken.text) {
                    value = .int(Int(number))
                }
            case .string:
                value = .string(valueToken.text)
            case .identifier:
                switch valueToken.text {
                case "true": value = .bool(true)
                case "false": value = .bool(false)
                case "Int": value = .int(0)
                case "Bool": value = .bool(false)
                case "String": value = .string("")
                default:
                    switch annotation {
                    case "Int": value = .int(0)
                    case "Bool": value = .bool(false)
                    case "String": value = .string("")
                    default: break
                    }
                }
            case .symbol:
                break
            }

            if let value, !seen.contains(name) {
                seen.insert(name)
                declarations.append(PreviewStateDeclaration(name: name, value: value))
                messages.append(.info("@State \(name) starts as \(value.display)"))
            }

            cursor = scan2 + 2
        }

        return declarations
    }

    private func parseActions(from block: [Token]) -> [PreviewAction] {
        guard !stateNames.isEmpty, !block.isEmpty else { return [] }
        var actions: [PreviewAction] = []
        var cursor = 0

        while cursor < block.count {
            let token = block[cursor]
            guard token.kind == .identifier, stateNames.contains(token.text) else {
                cursor += 1
                continue
            }
            let name = token.text
            let following = cursor + 1 < block.count ? block[cursor + 1] : nil

            // count += 1 / count -= 1
            if let following, following.kind == .symbol, following.text == "+" || following.text == "-",
               cursor + 3 < block.count,
               block[cursor + 2].kind == .symbol, block[cursor + 2].text == "=",
               block[cursor + 3].kind == .number {
                let amount = Int(Double(block[cursor + 3].text) ?? 1)
                actions.append(.addInt(name, following.text == "+" ? amount : -amount))
                cursor += 4
                continue
            }

            // isOn.toggle()
            if let following, following.kind == .symbol, following.text == ".",
               cursor + 2 < block.count,
               block[cursor + 2].kind == .identifier, block[cursor + 2].text == "toggle" {
                actions.append(.toggleBool(name))
                cursor += 3
                continue
            }

            // count = 1 / count = count + 1 / isOn = !isOn / name = "Swift"
            if let following, following.kind == .symbol, following.text == "=" {
                var rhs: [Token] = []
                var scan = cursor + 2
                while scan < block.count {
                    let candidate = block[scan]
                    if !rhs.isEmpty, candidate.kind == .identifier, stateNames.contains(candidate.text),
                       scan + 1 < block.count, block[scan + 1].kind == .symbol,
                       ["=", "+", "-", "."].contains(block[scan + 1].text) {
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
        if first.kind == .number, let number = Double(first.text) {
            return [.setInt(name, Int(number))]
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
                let amount = Int(Double(rhs[2].text) ?? 1)
                return [.addInt(name, rhs[1].text == "+" ? amount : -amount)]
            }
        }

        return []
    }

    private func parseBraceBlockTokens() -> [Token] {
        guard peekSymbol("{") else { return [] }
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
            if depth >= 1 {
                collected.append(token)
            }
            index += 1
        }

        return collected
    }

    // MARK: Arguments

    private func parseCallArguments() -> CallArguments {
        guard peekSymbol("(") else { return CallArguments() }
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

        messages.append(.error("Missing closing ')' in view arguments."))
        if !current.isEmpty { groups.append(current) }
        return CallArguments(groups: groups)
    }

    // MARK: Token helpers

    private static func number(in text: String) -> Double? {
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

    private func peekSymbol(_ symbol: String) -> Bool {
        guard index < tokens.count else { return false }
        return tokens[index].kind == .symbol && tokens[index].text == symbol
    }

    private func skipBalanced(_ open: String, _ close: String) {
        guard peekSymbol(open) else { return }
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

    private func skipRemainingExpression() {
        if index < tokens.count, tokens[index].kind == .identifier {
            index += 1
        }
        if peekSymbol("(") { skipBalanced("(", ")") }
        if peekSymbol("{") { skipBalanced("{", "}") }
        while peekSymbol("."), index + 1 < tokens.count, tokens[index + 1].kind == .identifier {
            index += 2
            _ = parseCallArguments()
        }
    }
}
