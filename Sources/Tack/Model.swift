import Foundation
import CoreGraphics

struct NoteBlock: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String = ""
    var done: Bool = false
    var indentation: Int? = nil

    var isText: Bool? = nil

    static func paragraph(_ text: String = "") -> Self {
        Self(text: text, isText: true)
    }

    var isTodo: Bool { isText != true }

    static let maxDepth = 5
    var depth: Int { max(0, min(Self.maxDepth, indentation ?? 0)) }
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
}
