import Foundation
import CoreGraphics

struct TextHighlight: Codable, Equatable {
    var start: Int   // UTF-16 offset
    var length: Int  // UTF-16 length
    var color: NoteColor

    var range: NSRange { NSRange(location: start, length: length) }
}

struct NoteBlock: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String = ""
    var done: Bool = false
    var indentation: Int? = nil

    var isText: Bool? = nil
    var highlights: [TextHighlight]? = nil
    var color: NoteColor? = nil

    static func paragraph(_ text: String = "") -> Self {
        Self(text: text, isText: true)
    }

    var isTodo: Bool { isText != true }

    static let maxDepth = 5
    var depth: Int { max(0, min(Self.maxDepth, indentation ?? 0)) }

    var activeHighlights: [TextHighlight] {
        Self.normalizeHighlights(highlights ?? [], textLength: (text as NSString).length)
    }

    mutating func applyHighlight(_ color: NoteColor?, in range: NSRange) {
        let textLength = (text as NSString).length
        let start = max(0, min(textLength, range.location))
        let end = max(start, min(textLength, range.location + range.length))
        guard start < end else { return }

        var updated: [TextHighlight] = []
        for h in activeHighlights {
            let hs = h.start
            let he = h.start + h.length
            if he <= start || hs >= end {
                updated.append(h)
            } else {
                if hs < start {
                    updated.append(TextHighlight(start: hs, length: start - hs, color: h.color))
                }
                if he > end {
                    updated.append(TextHighlight(start: end, length: he - end, color: h.color))
                }
            }
        }
        if let color {
            updated.append(TextHighlight(start: start, length: end - start, color: color))
        }
        let normalized = Self.normalizeHighlights(updated, textLength: textLength)
        highlights = normalized.isEmpty ? nil : normalized
    }

    static func normalizeHighlights(_ input: [TextHighlight], textLength: Int) -> [TextHighlight] {
        guard textLength > 0 else { return [] }
        let clamped: [TextHighlight] = input.compactMap { h in
            let s = max(0, min(textLength, h.start))
            let e = max(s, min(textLength, h.start + h.length))
            guard e > s else { return nil }
            return TextHighlight(start: s, length: e - s, color: h.color)
        }.sorted { a, b in
            if a.start != b.start { return a.start < b.start }
            return a.length < b.length
        }

        var merged: [TextHighlight] = []
        for h in clamped {
            if let last = merged.last, last.color == h.color, last.start + last.length >= h.start {
                let newEnd = max(last.start + last.length, h.start + h.length)
                merged[merged.count - 1].length = newEnd - last.start
            } else {
                merged.append(h)
            }
        }
        return merged
    }
}

enum PinMode: String, Codable, CaseIterable {
    case desktop   // a normal window that stays on every Space; other apps can cover it
    case onTop     // floats above all windows

    var label: String { self == .desktop ? "On desktop" : "Always on top" }
    var symbol: String { self == .desktop ? "menubar.dock.rectangle" : "square.stack.3d.up.fill" }
}

enum NoteColor: String, Codable, CaseIterable {
    case yellow, pink, blue, green, purple, orange
}

struct Rect: Codable, Equatable {
    var x, y, w, h: Double
    init(_ r: CGRect) { x = r.origin.x; y = r.origin.y; w = r.size.width; h = r.size.height }
    var nsRect: CGRect { CGRect(x: x, y: y, width: w, height: h) }
}

enum NoteKind: String, Codable {
    case text, checklist
}

struct Note: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String = ""
    var kind: NoteKind = .text
    var blocks: [NoteBlock] = [.paragraph()]
    var images: [String] = []      // file names in ImageStore.dir
    var color: NoteColor = .yellow
    var createdAt = Date()
    var updatedAt = Date()
    var archived = false
    var pinned = false
    var mode: PinMode = .desktop
    var frame: Rect?
    var fontSize: Double? = nil    // nil = default

    static let defaultFontSize: Double = 13
    static let fontSizeStep: Double = 2
    static let fontSizeRange: ClosedRange<Double> = 9...29

    var textSize: Double { Self.clampFontSize(fontSize ?? Self.defaultFontSize) }

    /// Moves the text size by whole steps; 0 goes back to the default.
    mutating func stepFontSize(_ steps: Int) {
        let size = steps == 0 ? Self.defaultFontSize : Self.clampFontSize(textSize + Double(steps) * Self.fontSizeStep)
        fontSize = size == Self.defaultFontSize ? nil : size
    }

    private static func clampFontSize(_ size: Double) -> Double {
        min(fontSizeRange.upperBound, max(fontSizeRange.lowerBound, size))
    }

    init() {}

    private enum LegacyKeys: String, CodingKey { case body, items }

    // Tolerant decoding so notes saved by older versions still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        kind = try c.decodeIfPresent(NoteKind.self, forKey: .kind) ?? (legacy.contains(.body) ? .text : .checklist)
        if let saved = try c.decodeIfPresent([NoteBlock].self, forKey: .blocks) {
            blocks = saved
        } else {
            let body = try legacy.decodeIfPresent(String.self, forKey: .body) ?? ""
            let items = try legacy.decodeIfPresent([NoteBlock].self, forKey: .items) ?? []
            blocks = body.isEmpty && !items.isEmpty ? items : [.paragraph(body)] + items
        }
        images = try c.decodeIfPresent([String].self, forKey: .images) ?? []
        color = try c.decodeIfPresent(NoteColor.self, forKey: .color) ?? .yellow
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        archived = try c.decodeIfPresent(Bool.self, forKey: .archived) ?? false
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        mode = try c.decodeIfPresent(PinMode.self, forKey: .mode) ?? .desktop
        frame = try c.decodeIfPresent(Rect.self, forKey: .frame)
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize)
    }

    var displayTitle: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { return t }
        for block in blocks {
            if let line = block.text.split(whereSeparator: \.isNewline).first(where: {
                !$0.trimmingCharacters(in: .whitespaces).isEmpty
            }) {
                return block.isTodo ? block.text : String(line)
            }
        }
        return "Untitled sticky"
    }

    var body: String { blocks.filter { !$0.isTodo }.map(\.text).joined(separator: "\n") }
    var items: [NoteBlock] { blocks.filter(\.isTodo) }
    var hasBody: Bool { !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var hasItems: Bool { !nonEmptyItems.isEmpty }
    var doneCount: Int { nonEmptyItems.filter(\.done).count }

    func matches(_ query: String) -> Bool {
        let q = query.lowercased()
        return title.lowercased().contains(q) || blocks.contains { $0.text.lowercased().contains(q) }
    }
    var nonEmptyItems: [NoteBlock] { items.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty } }

    /// Index range of a block and (if it is a todo) any immediately following nested subtasks.
    func blockSubtreeRange(for blockID: UUID) -> Range<Int>? {
        guard let start = blocks.firstIndex(where: { $0.id == blockID }) else { return nil }
        var end = start + 1
        if blocks[start].isTodo {
            let baseDepth = blocks[start].depth
            while end < blocks.count && blocks[end].isTodo && blocks[end].depth > baseDepth {
                end += 1
            }
        }
        return start..<end
    }

    /// Moves a block (plus any nested subtasks) before or after `targetID`, or to the end if `targetID == nil`.
    @discardableResult
    mutating func moveBlock(_ blockID: UUID, relativeTo targetID: UUID?, after: Bool = false) -> Bool {
        guard let sourceRange = blockSubtreeRange(for: blockID) else { return false }
        let rawInsertion: Int
        if let targetID {
            guard let targetIndex = blocks.firstIndex(where: { $0.id == targetID }) else { return false }
            if sourceRange.contains(targetIndex) { return false }
            if after {
                rawInsertion = blockSubtreeRange(for: targetID)?.upperBound ?? (targetIndex + 1)
            } else {
                rawInsertion = targetIndex
            }
        } else {
            rawInsertion = blocks.count
        }

        let slice = Array(blocks[sourceRange])
        var adjusted = rawInsertion
        if adjusted > sourceRange.lowerBound {
            adjusted -= slice.count
        }
        adjusted = max(0, min(blocks.count - slice.count, adjusted))
        guard adjusted != sourceRange.lowerBound else { return false }

        blocks.removeSubrange(sourceRange)
        blocks.insert(contentsOf: slice, at: adjusted)
        return true
    }

    /// Shifts a block (and its subtasks) up (-1) or down (+1).
    @discardableResult
    mutating func shiftBlock(_ blockID: UUID, by direction: Int) -> Bool {
        guard direction != 0, let sourceRange = blockSubtreeRange(for: blockID) else { return false }
        if direction < 0 {
            guard sourceRange.lowerBound > 0 else { return false }
            let prevID = blocks[sourceRange.lowerBound - 1].id
            return moveBlock(blockID, relativeTo: prevID, after: false)
        } else {
            guard sourceRange.upperBound < blocks.count else { return false }
            let nextID = blocks[sourceRange.upperBound].id
            return moveBlock(blockID, relativeTo: nextID, after: true)
        }
    }
}
