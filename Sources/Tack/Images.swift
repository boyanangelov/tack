import AppKit
import UniformTypeIdentifiers

/// Pasted / dropped images are stored as PNG files next to notes.json.
enum ImageStore {
    static let dir: URL = {
        let d = NoteStore.dataDir.appendingPathComponent("images", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    private static var cache: [String: NSImage] = [:]

    static func url(_ name: String) -> URL { dir.appendingPathComponent(name) }

    static func save(_ image: NSImage) -> String? {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return nil }
        let name = UUID().uuidString + ".png"
        do { try png.write(to: url(name), options: .atomic) } catch { return nil }
        cache[name] = image
        return name
    }

    static func load(_ name: String) -> NSImage? {
        if let img = cache[name] { return img }
        let img = NSImage(contentsOf: url(name))
        cache[name] = img
        return img
    }

    static func delete(_ name: String) {
        cache[name] = nil
        try? FileManager.default.removeItem(at: url(name))
    }
}

/// Routes ⌘V with an image on the clipboard to whichever sticky is in front.
@MainActor
enum PasteRouter {
    static var popoverNote: UUID?
    private static var monitor: Any?

    static func install() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard mods == .command, e.charactersIgnoringModifiers == "v", let id = target() else { return e }
            return pasteImages(into: id) ? nil : e
        }
    }

    private static func target() -> UUID? {
        if let w = NSApp.keyWindow as? NoteWindow { return w.noteID }
        return popoverNote
    }

    /// Returns true if the clipboard held images (and they were added); false lets normal text paste run.
    static func pasteImages(into id: UUID) -> Bool {
        let pb = NSPasteboard.general
        // Image files copied in Finder
        if let urls = pb.readObjects(forClasses: [NSURL.self],
                                     options: [.urlReadingFileURLsOnly: true,
                                               .urlReadingContentsConformToTypes: [UTType.image.identifier]]) as? [URL],
           !urls.isEmpty {
            urls.compactMap(NSImage.init(contentsOf:)).forEach { NoteStore.shared.addImage(id, $0) }
            return true
        }
        let hasImage = pb.availableType(from: [.png, .tiff]) != nil
        guard hasImage else { return false }
        // Plain text wins, unless the "text" is just the image's web address.
        if let str = pb.string(forType: .string), !str.hasPrefix("http") { return false }
        guard let imgs = pb.readObjects(forClasses: [NSImage.self]) as? [NSImage], !imgs.isEmpty else { return false }
        imgs.forEach { NoteStore.shared.addImage(id, $0) }
        return true
    }

    /// Drag-and-drop of images or image files onto a sticky.
    static func handleDrop(_ providers: [NSItemProvider], into id: UUID) -> Bool {
        var handled = false
        for p in providers where p.canLoadObject(ofClass: NSImage.self) {
            handled = true
            _ = p.loadObject(ofClass: NSImage.self) { obj, _ in
                guard let img = obj as? NSImage else { return }
                DispatchQueue.main.async { NoteStore.shared.addImage(id, img) }
            }
        }
        return handled
    }
}

enum MarkdownExport {
    static func markdown(_ n: Note) -> String {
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
            out.append(n.images.map { "![image](\(ImageStore.url($0).absoluteString))" }.joined(separator: "\n"))
        }
        return out.joined(separator: "\n")
    }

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

    static func copy(_ n: Note) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown(n), forType: .string)
    }
}
