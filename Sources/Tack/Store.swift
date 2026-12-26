import SwiftUI
import AppKit

@MainActor
final class NoteStore: ObservableObject {
    static let shared = NoteStore()

    @Published private(set) var notes: [Note] = []
    private var saveWork: DispatchWorkItem?

    /// ~/Library/Application Support/Tack, or $TACK_DATA_DIR if set (handy for demos and testing).
    nonisolated static let dataDir: URL = {
        let dir = ProcessInfo.processInfo.environment["TACK_DATA_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Tack", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    let fileURL = NoteStore.dataDir.appendingPathComponent("notes.json")

    private init() { load() }

    // MARK: Queries
    func note(_ id: UUID) -> Note? { notes.first { $0.id == id } }

    var active: [Note] { notes.filter { !$0.archived }.sorted { $0.updatedAt > $1.updatedAt } }
    var archive: [Note] { notes.filter { $0.archived }.sorted { $0.updatedAt > $1.updatedAt } }

    // MARK: Mutations
    func update(_ id: UUID, touch: Bool = true, _ change: (inout Note) -> Void) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        var n = notes[i]
        change(&n)
        if touch { n.updatedAt = Date() }
        guard n != notes[i] else { return }
        notes[i] = n
        scheduleSave()
    }

    @discardableResult
    func create(kind: NoteKind = .text, pinned: Bool = false, initialText: String = "", color: NoteColor? = nil) -> UUID {
        let colors = NoteColor.allCases
        let last = active.first?.color
        var note = Note()
        note.kind = kind
        let trimmed = initialText.trimmingCharacters(in: .whitespacesAndNewlines)
        if kind == .checklist {
            note.blocks = [NoteBlock(text: trimmed)]
        } else if !trimmed.isEmpty {
            note.blocks = [.paragraph(trimmed)]
        }
        if let color {
            note.color = color
        } else {
            note.color = .yellow
            if let last, let idx = colors.firstIndex(of: last) { note.color = colors[(idx + 1) % colors.count] }
        }
        note.pinned = pinned
        notes.append(note)
        scheduleSave()
        return note.id
    }

    func toggleTodo(_ id: UUID, _ itemID: UUID) {
        update(id) { n in
            if let i = n.blocks.firstIndex(where: { $0.id == itemID }) { n.blocks[i].done.toggle() }
        }
    }

    func convertBlockToTodo(_ id: UUID, _ blockID: UUID, text: String, done: Bool = false) {
        update(id) { n in
            if let i = n.blocks.firstIndex(where: { $0.id == blockID }) {
                n.blocks[i].isText = nil
                n.blocks[i].done = done
                n.blocks[i].text = text
            }
        }
    }

    func convertTodoToParagraph(_ id: UUID, _ blockID: UUID) {
        update(id) { n in
            if let i = n.blocks.firstIndex(where: { $0.id == blockID }) {
                n.blocks[i].isText = true
                n.blocks[i].done = false
                n.blocks[i].indentation = nil
            }
        }
    }

    func setArchived(_ id: UUID, _ archived: Bool) {
        update(id) { $0.archived = archived; if archived { $0.pinned = false } }
    }

    func stepFontSize(_ id: UUID, _ steps: Int) {
        update(id, touch: false) { $0.stepFontSize(steps) }
    }

    func indentItem(_ id: UUID, _ itemID: UUID, by amount: Int) {
        guard let block = note(id)?.blocks.first(where: { $0.id == itemID }), block.isTodo else { return }
        let depth = max(0, min(NoteBlock.maxDepth, block.depth + amount))
        guard depth != block.depth else { return }
        update(id) { note in
            if let index = note.blocks.firstIndex(where: { $0.id == itemID }) {
                note.blocks[index].indentation = depth
            }
        }
    }

    func updateBlockContent(_ id: UUID, _ blockID: UUID, text: String, highlights: [TextHighlight]) {
        let normalized = NoteBlock.normalizeHighlights(highlights, textLength: (text as NSString).length)
        update(id) { note in
            guard let index = note.blocks.firstIndex(where: { $0.id == blockID }) else { return }
            note.blocks[index].text = text
            note.blocks[index].highlights = normalized.isEmpty ? nil : normalized
        }
    }

    func applyHighlight(_ id: UUID, _ blockID: UUID, color: NoteColor?, in range: NSRange) {
        update(id) { note in
            guard let index = note.blocks.firstIndex(where: { $0.id == blockID }) else { return }
            note.blocks[index].applyHighlight(color, in: range)
        }
    }

    func setBlockColor(_ id: UUID, _ blockID: UUID, color: NoteColor?) {
        update(id) { note in
            guard let index = note.blocks.firstIndex(where: { $0.id == blockID }) else { return }
            note.blocks[index].color = color
        }
    }

    func shiftBlock(_ id: UUID, _ blockID: UUID, by direction: Int) {
        update(id) { note in
            note.shiftBlock(blockID, by: direction)
        }
    }

    func moveBlock(from sourceNoteID: UUID, blockID: UUID, to destNoteID: UUID, relativeTo targetID: UUID?, after: Bool = false) {
        if sourceNoteID == destNoteID {
            update(sourceNoteID) { note in
                note.moveBlock(blockID, relativeTo: targetID, after: after)
            }
            return
        }

        guard let sourceNote = note(sourceNoteID),
              let sourceRange = sourceNote.blockSubtreeRange(for: blockID),
              note(destNoteID) != nil else { return }

        let slice = Array(sourceNote.blocks[sourceRange])

        update(sourceNoteID) { note in
            guard let range = note.blockSubtreeRange(for: blockID) else { return }
            note.blocks.removeSubrange(range)
            if note.blocks.isEmpty { note.blocks = [.paragraph()] }
        }

        update(destNoteID) { note in
            if note.blocks.count == 1, !note.blocks[0].isTodo, note.blocks[0].text.isEmpty {
                note.blocks = slice
                return
            }
            let insertion: Int
            if let targetID, let targetIndex = note.blocks.firstIndex(where: { $0.id == targetID }) {
                insertion = after ? (note.blockSubtreeRange(for: targetID)?.upperBound ?? (targetIndex + 1)) : targetIndex
            } else {
                insertion = note.blocks.count
            }
            note.blocks.insert(contentsOf: slice, at: max(0, min(note.blocks.count, insertion)))
        }
    }

    func pasteMarkdown(into id: UUID) {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else { return }
        let blocks = MarkdownExport.parse(text, extractTitle: false).blocks
        guard !blocks.isEmpty else { return }
        update(id) { note in
            if note.blocks.count == 1, note.blocks[0].text.isEmpty { note.blocks.removeAll() }
            note.blocks.append(contentsOf: blocks)
        }
    }

    func addImage(_ id: UUID, _ image: NSImage) {
        guard note(id) != nil, let name = ImageStore.save(image) else { return }
        update(id) { $0.images.append(name) }
    }

    func removeImage(_ id: UUID, _ name: String) {
        update(id) { $0.images.removeAll { $0 == name } }
        ImageStore.delete(name)
    }

    func delete(_ id: UUID) {
        note(id)?.images.forEach(ImageStore.delete)
        notes.removeAll { $0.id == id }
        scheduleSave()
    }

    func duplicate(_ id: UUID) -> UUID? {
        guard var copy = note(id) else { return nil }
        copy.id = UUID(); copy.archived = false; copy.pinned = false; copy.frame = nil
        copy.createdAt = Date(); copy.updatedAt = Date()
        for index in copy.blocks.indices {
            copy.blocks[index].id = UUID()
            copy.blocks[index].done = false
        }
        copy.images = copy.images.compactMap { ImageStore.load($0).flatMap(ImageStore.save) }
        notes.append(copy)
        scheduleSave()
        return copy.id
    }

    // MARK: Bindings
    func titleBinding(_ id: UUID) -> Binding<String> {
        Binding(get: { self.note(id)?.title ?? "" },
                set: { v in self.update(id) { $0.title = v } })
    }

    func blockTextBinding(_ id: UUID, _ itemID: UUID) -> Binding<String> {
        Binding(get: { self.note(id)?.blocks.first { $0.id == itemID }?.text ?? "" },
                set: { v in self.update(id) { n in
                    if let i = n.blocks.firstIndex(where: { $0.id == itemID }) { n.blocks[i].text = v }
                } })
    }

    // MARK: Persistence
    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        do { notes = try NoteJSON.decode(data) }
        catch {
            // Keep the unreadable file instead of overwriting it.
            let backup = fileURL.deletingPathExtension().appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.copyItem(at: fileURL, to: backup)
            NSLog("Tack: failed to load notes: \(error)")
        }
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in Task { @MainActor in self?.saveNow() } }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func saveNow() {
        saveWork?.cancel(); saveWork = nil
        do { try NoteJSON.encode(notes).write(to: fileURL, options: .atomic) }
        catch { NSLog("Tack: failed to save notes: \(error)") }
    }
}
