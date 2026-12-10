//
//  SyntaxHighlighter.swift
//  SwiftStudio
//

import UIKit

// MARK: - Editor palette

enum CodeTheme {
    static let keyword = UIColor(red: 0.99, green: 0.44, blue: 0.78, alpha: 1)
    static let string = UIColor(red: 0.99, green: 0.42, blue: 0.44, alpha: 1)
    static let comment = UIColor(red: 0.52, green: 0.53, blue: 0.62, alpha: 1)
    static let type = UIColor(red: 0.44, green: 0.76, blue: 0.99, alpha: 1)
    static let number = UIColor(red: 0.96, green: 0.78, blue: 0.40, alpha: 1)
    static let attribute = UIColor(red: 0.72, green: 0.60, blue: 1.00, alpha: 1)
    static let plain = UIColor(red: 0.90, green: 0.90, blue: 0.94, alpha: 1)
}

// MARK: - Highlighter

enum SyntaxHighlighter {
    static func baseAttributes(fontSize: CGFloat) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        paragraph.paragraphSpacing = 0
        return [
            .font: UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular),
            .foregroundColor: CodeTheme.plain,
            .paragraphStyle: paragraph
        ]
    }

    static func attributedString(_ source: String, fontSize: CGFloat) -> NSAttributedString {
        let result = NSMutableAttributedString(string: source, attributes: baseAttributes(fontSize: fontSize))
        let fullRange = NSRange(location: 0, length: (source as NSString).length)
        guard fullRange.length > 0 else { return result }

        for match in pattern.matches(in: source, range: fullRange) {
            let range = match.range
            guard range.location != NSNotFound else { continue }
            var color: UIColor?
            if match.range(at: 1).location != NSNotFound {
                color = CodeTheme.comment
            } else if match.range(at: 2).location != NSNotFound {
                color = CodeTheme.comment
            } else if match.range(at: 3).location != NSNotFound {
                color = CodeTheme.string
            } else if match.range(at: 4).location != NSNotFound {
                color = CodeTheme.attribute
            } else if match.range(at: 5).location != NSNotFound {
                color = CodeTheme.type
            } else if match.range(at: 6).location != NSNotFound {
                color = CodeTheme.keyword
            } else if match.range(at: 7).location != NSNotFound {
                color = CodeTheme.number
            }
            if let color {
                result.addAttribute(.foregroundColor, value: color, range: range)
            }
        }
        return result
    }

    private static let pattern: NSRegularExpression = {
        let keywords = [
            "struct", "class", "protocol", "enum", "extension", "import", "func",
            "var", "let", "if", "else", "for", "in", "while", "repeat", "return",
            "switch", "case", "default", "public", "private", "internal", "final",
            "static", "init", "self", "true", "false", "nil", "some", "any",
            "async", "await", "guard", "where", "try", "throws", "break",
            "continue", "defer", "inout", "typealias", "operator", "super"
        ].joined(separator: "|")

        let source = #"(\/\/[^\n]*)|(\/\*[\s\S]*?\*\/)|("(?:\\.|[^"\\])*")|(@[A-Za-z_][A-Za-z0-9_]*)|(\b[A-Z][A-Za-z0-9_]*\b)|(\b(?:"# + keywords + #")\b)|(\b\d+(?:\.\d+)?\b)"#
        return try! NSRegularExpression(pattern: source)
    }()
}
