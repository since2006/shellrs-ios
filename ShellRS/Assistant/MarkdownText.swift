import SwiftUI
import UIKit

/// A model's answer in Markdown, as the desktop shows answers: paragraphs,
/// headings, lists, quotes and code blocks, the inline marks within them.
/// No image is loaded; a link goes through the environment's `openURL`,
/// which the panel has ask first; code can be copied, or put on the
/// terminal's line with `insert`. While more of it is `streaming` in, a
/// cursor blinks at its end.
struct MarkdownText: View {
    let text: String
    var streaming = false
    let insert: (String) -> Void
    @Environment(\.typeScale) private var scale

    var body: some View {
        let blocks = MarkdownBlock.parse(text)
        VStack(alignment: .leading, spacing: Space.x8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                if streaming, index == blocks.count - 1 {
                    Blinking { view(block, end: $0) }
                } else {
                    view(block)
                }
            }
        }
        .tint(Palette.accent)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// `end` after its last word.
    @ViewBuilder
    private func view(_ block: MarkdownBlock, end: Text? = nil) -> some View {
        switch block {
        case .paragraph(let text):
            words(text, end)
                .type(.prose)
                .textSelection(.enabled)
        case .heading(let level, let text):
            words(text, end)
                .type(level <= 1 ? .panelTitle : level == 2 ? .itemStrong : .button)
                .textSelection(.enabled)
                .padding(.top, Space.x4)
                .accessibilityAddTraits(.isHeader)
        case .item(let marker, let text, let depth):
            HStack(alignment: .firstTextBaseline, spacing: Space.x6) {
                Text(verbatim: marker)
                    .type(.prose, Palette.textMuted)
                words(text, end)
                    .type(.prose)
                    .textSelection(.enabled)
            }
            .padding(.leading, CGFloat(depth) * 16)
        case .quote(let text):
            words(text, end)
                .type(.prose, Palette.textSoft)
                .textSelection(.enabled)
                .padding(.leading, Space.x12)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(Palette.line)
                        .frame(width: 3)
                }
        case .code(let code):
            CodeBlock(code: code, insert: insert)
        case .rule:
            CardLine()
        }
    }

    private func words(_ text: String, _ end: Text?) -> Text {
        let words = Self.inline(text, code: TypeStyle.code.font(scale: scale))
        return end.map { words + $0 } ?? words
    }

    /// Bold, italics, code, links and strikethrough within a block, its
    /// line breaks kept: models break lines where they mean to.
    static func inline(_ text: String, code: Font) -> Text {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible)
        guard var parsed = try? AttributedString(markdown: text, options: options) else {
            return Text(verbatim: text)
        }
        for run in parsed.runs {
            // Only web links: anything else a model writes stays text.
            if let link = run.link, !["http", "https"].contains(link.scheme?.lowercased()) {
                parsed[run.range].link = nil
            }
            if run.inlinePresentationIntent?.contains(.code) == true {
                parsed[run.range].font = code
                parsed[run.range].backgroundColor = Palette.selected
            }
        }
        return Text(parsed)
    }
}

/// A cursor at the end of what is being written, on and off as a terminal's:
/// still where the system is told to reduce motion.
private struct Blinking<Content: View>: View {
    @ViewBuilder let content: (Text) -> Content
    @Environment(\.accessibilityReduceMotion) private var still

    /// The app's `Cursor`, as text goes with it.
    private static var mark: UIImage {
        let size = CGSize(width: Dimens.cursor + 3, height: 15)
        return UIGraphicsImageRenderer(size: size).image { _ in
            UIBezierPath(
                roundedRect: CGRect(x: 3, y: 0, width: Dimens.cursor, height: size.height),
                cornerRadius: Dimens.cursor / 2
            ).fill()
        }.withRenderingMode(.alwaysTemplate)
    }

    var body: some View {
        let mark = Text(Image(uiImage: Self.mark)).baselineOffset(-2)
        if still {
            content(mark.foregroundStyle(Palette.accent))
        } else {
            TimelineView(.periodic(from: .now, by: 0.5)) { time in
                let on = Int(time.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
                content(mark.foregroundStyle(on ? Palette.accent : .clear))
            }
        }
    }
}

/// A block of code, in the terminal's face, that slides: to put on the
/// terminal's line, or to copy.
private struct CodeBlock: View {
    let code: String
    let insert: (String) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
        let shown = code.trimmingTrailingWhitespace
        HStack(alignment: .top, spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                Text(verbatim: shown)
                    .type(.code)
                    .textSelection(.enabled)
                    .padding(.horizontal, Space.x12)
                    .padding(.vertical, 14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                IconAction(.squareTerminal, String(localized: "插入终端"), size: 18) { insert(shown) }
                CopyAction(String(localized: "复制"), shown)
            }
            .padding(.vertical, Space.x2)
        }
        .background(Palette.bg)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Palette.line).allowsHitTesting(false) }
    }
}

/// The blocks of a Markdown text, as far as answers use them.
enum MarkdownBlock: Equatable {
    case paragraph(String)
    case heading(level: Int, String)
    /// A list item: its bullet or number, its text, how deep it is nested.
    case item(marker: String, String, depth: Int)
    case quote(String)
    case code(String)
    case rule

    static func parse(_ text: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var quote: [String] = []
        var fence: (marker: String, lines: [String])?

        func endParagraph() {
            if !paragraph.isEmpty {
                blocks.append(.paragraph(paragraph.joined(separator: "\n")))
                paragraph = []
            }
            if !quote.isEmpty {
                blocks.append(.quote(quote.joined(separator: "\n")))
                quote = []
            }
        }

        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if var open = fence {
                if trimmed.hasPrefix(open.marker), trimmed.allSatisfy({ $0 == open.marker.first }) {
                    blocks.append(.code(open.lines.joined(separator: "\n")))
                    fence = nil
                } else {
                    open.lines.append(line)
                    fence = open
                }
                continue
            }
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                endParagraph()
                let marker = String(trimmed.prefix(while: { $0 == trimmed.first }))
                fence = (marker, [])
                continue
            }
            if trimmed.isEmpty {
                endParagraph()
                continue
            }
            if let heading = heading(trimmed) {
                endParagraph()
                blocks.append(heading)
                continue
            }
            if isRule(trimmed) {
                endParagraph()
                blocks.append(.rule)
                continue
            }
            if trimmed.hasPrefix(">") {
                if !paragraph.isEmpty {
                    endParagraph()
                }
                quote.append(String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces))
                continue
            }
            if let item = item(line) {
                endParagraph()
                blocks.append(item)
                continue
            }
            // A table keeps its columns lined up, as a block of code would.
            if trimmed.hasPrefix("|"), trimmed.hasSuffix("|") {
                endParagraph()
                if case .code(let table)? = blocks.last, table.hasPrefix("|") {
                    blocks[blocks.count - 1] = .code(table + "\n" + trimmed)
                } else {
                    blocks.append(.code(trimmed))
                }
                continue
            }
            if !quote.isEmpty {
                endParagraph()
            }
            // A line under a list item goes on with it.
            if paragraph.isEmpty, case .item(let marker, let text, let depth)? = blocks.last,
                line.first?.isWhitespace == true
            {
                blocks[blocks.count - 1] = .item(marker: marker, text + "\n" + trimmed, depth: depth)
                continue
            }
            paragraph.append(line)
        }
        // An answer still streaming may stop inside a block of code.
        if let open = fence {
            blocks.append(.code(open.lines.joined(separator: "\n")))
        }
        endParagraph()
        return blocks
    }

    private static func heading(_ line: String) -> MarkdownBlock? {
        let hashes = line.prefix(while: { $0 == "#" }).count
        guard (1...6).contains(hashes) else { return nil }
        let rest = line.dropFirst(hashes)
        guard rest.first == " " else { return nil }
        return .heading(
            level: hashes,
            rest.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#"))
                .trimmingCharacters(in: .whitespaces))
    }

    private static func isRule(_ line: String) -> Bool {
        let marks = line.filter { !$0.isWhitespace }
        guard marks.count >= 3, let first = marks.first, "-*_".contains(first) else {
            return false
        }
        return marks.allSatisfy { $0 == first }
    }

    private static func item(_ line: String) -> MarkdownBlock? {
        let indent = line.prefix(while: { $0 == " " || $0 == "\t" })
        let depth = indent.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) } / 2
        let rest = line.dropFirst(indent.count)
        if let bullet = rest.first, "-*+".contains(bullet), rest.dropFirst().first == " " {
            var text = String(rest.dropFirst(2))
            var marker = "•"
            // Task lists, as GitHub writes them.
            if text.hasPrefix("[ ] ") {
                marker = "☐"
                text.removeFirst(4)
            } else if text.lowercased().hasPrefix("[x] ") {
                marker = "☑"
                text.removeFirst(4)
            }
            return .item(marker: marker, text, depth: depth)
        }
        let digits = rest.prefix(while: \.isNumber)
        let after = rest.dropFirst(digits.count)
        if !digits.isEmpty, digits.count <= 9, let dot = after.first, dot == "." || dot == ")",
            after.dropFirst().first == " "
        {
            return .item(marker: "\(digits).", String(after.dropFirst(2)), depth: depth)
        }
        return nil
    }
}

extension String {
    /// Without the spaces and line breaks at its end.
    var trimmingTrailingWhitespace: String {
        String(reversed().drop(while: \.isWhitespace).reversed())
    }
}
