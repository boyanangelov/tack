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

/// Routes ⌘V with an image on the clipboard, and the text size keys, to whichever sticky is in front.
@MainActor
enum PasteRouter {
    static var popoverNote: UUID?
    private static var monitor: Any?

    static func install() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if let steps = fontSizeSteps(for: e), let id = target() {
                NoteStore.shared.stepFontSize(id, steps)
                return nil
            }
            let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard mods == .command, e.charactersIgnoringModifiers == "v", let id = target() else { return e }
            return pasteImages(into: id) ? nil : e
        }
    }

    /// ⌘+ / ⌘= bigger, ⌘− smaller, ⌘0 default. Shift is allowed because many layouts need it for "+".
    private static func fontSizeSteps(for e: NSEvent) -> Int? {
        let mods = e.modifierFlags.intersection([.command, .shift, .option, .control])
        guard mods == .command || mods == [.command, .shift] else { return nil }
        switch e.charactersIgnoringModifiers {
        case "+", "=": return 1
        case "-", "_": return -1
        case "0": return 0
        default: return nil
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

extension MarkdownExport {
    static func copy(_ n: Note) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown(n, imageURL: ImageStore.url), forType: .string)
    }
}
