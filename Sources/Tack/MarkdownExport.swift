import Foundation

enum MarkdownExport {
    static func markdown(_ n: Note, imageURL: (String) -> URL) -> String {
        var out: [String] = []
        let title = n.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { out.append("# \(title)\n") }

        for block in n.blocks {
            if block.isTodo {
                guard !block.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                let indent = String(repeating: " ", count: block.depth * 4)
                out.append(indent + "- [\(block.done ? "x" : " ")] \(block.text)")
            } else {
                let paragraph = block.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !paragraph.isEmpty { out.append(paragraph) }
            }
        }

        if !n.images.isEmpty {
            out.append("")
            out.append(n.images.map { "![image](\(imageURL($0).absoluteString))" }.joined(separator: "\n"))
        }
        return out.joined(separator: "\n")
    }

    static func parse(_ text: String, extractTitle: Bool) -> (title: String?, blocks: [NoteBlock]) {
        var title: String?
        var blocks: [NoteBlock] = []
        var paragraph: [String] = []

        func flushParagraph() {
            let text = paragraph.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { blocks.append(.paragraph(text)) }
            paragraph.removeAll()
        }

        for (index, raw) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
            let leading = raw.prefix { $0 == " " || $0 == "\t" }
            let line = raw.dropFirst(leading.count)
            if extractTitle, index == 0, line.hasPrefix("# ") {
                title = String(line.dropFirst(2))
            } else if let marker = line.range(of: #"^[-*][ \t]+\[([ xX])\](?:[ \t]|$)"#, options: .regularExpression) {
                flushParagraph()
                let spaces = leading.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
                blocks.append(NoteBlock(
                    text: String(line[marker.upperBound...]),
                    done: !line[marker].contains("[ ]"),
                    indentation: min(NoteBlock.maxDepth, spaces / 4)
                ))
            } else {
                paragraph.append(String(raw))
            }
        }
        flushParagraph()
        return (title, blocks)
    }

    static func apply(_ text: String, to n: inout Note) {
        let parsed = parse(text, extractTitle: true)
        if let title = parsed.title { n.title = title }
        n.blocks = parsed.blocks
        if !n.hasItems { n.kind = .text } else if !n.hasBody { n.kind = .checklist }
    }
}
