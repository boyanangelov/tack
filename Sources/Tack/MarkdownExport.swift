import Foundation

enum MarkdownExport {
    static func markdown(_ n: Note, imageURL: (String) -> URL) -> String {
        var out: [String] = []
        let t = n.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { out.append("# \(t)\n") }
        let b = n.body.trimmingCharacters(in: .whitespacesAndNewlines)
        if !b.isEmpty { out.append(b) }
        let lines = n.nonEmptyItems.map {
            String(repeating: " ", count: $0.depth * 4) + "- [\($0.done ? "x" : " ")] \($0.text)"
        }
        if !lines.isEmpty { out.append(lines.joined(separator: "\n")) }
        if !n.images.isEmpty {
            out.append("")
            out.append(n.images.map { "![image](\(imageURL($0).absoluteString))" }.joined(separator: "\n"))
        }
        return out.joined(separator: "\n")
    }

    /// Parses every non-empty line as an item, honouring indentation (4 spaces or a tab per level).
    static func checklistItems(_ markdown: String) -> [TodoItem] {
        markdown.split(whereSeparator: \.isNewline).compactMap { line in
            let leading = line.prefix { $0 == " " || $0 == "\t" }
            let spaces = leading.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
            let body = line.dropFirst(leading.count).trimmingCharacters(in: .whitespaces)
            guard !body.isEmpty else { return nil }
            let marker = body.prefix(6).lowercased()
            let isTask = marker == "- [x] " || marker == "- [ ] "
            let stripped = isTask ? String(body.dropFirst(6)) : body
            return TodoItem(text: stripped, done: marker == "- [x] ", indentation: min(TodoItem.maxDepth, spaces / 4))
        }
    }

    /// Splits Markdown / pasted text into plain body text and `- [ ]` / `- [x]` todo lines.
    /// A leading `# title` line is returned as the title.
    static func parse(_ text: String) -> (title: String?, body: String, items: [TodoItem]) {
        var title: String?
        var body: [String] = []
        var items: [TodoItem] = []
        for (idx, raw) in text.components(separatedBy: .newlines).enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if idx == 0, line.hasPrefix("# ") { title = String(line.dropFirst(2)); continue }
            if let r = line.range(of: #"^[-*]\s+\[([ xX])\]\s?"#, options: .regularExpression) {
                let open = line[r].contains("[ ]")
                items.append(TodoItem(text: String(line[r.upperBound...]), done: !open))
            } else {
                body.append(raw)
            }
        }
        let b = body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return (title, b, items)
    }

    /// Applies pasted Markdown to a note: body gets the text part, items the todo part.
    static func apply(_ text: String, to n: inout Note) {
        let p = parse(text)
        if let t = p.title { n.title = t }
        n.body = p.body
        n.items = p.items
        if p.items.isEmpty { n.kind = .text } else if p.body.isEmpty { n.kind = .checklist }
    }
}
