import Foundation
import CoreGraphics

@main
struct NoteTests {
    static func main() {
        let suite = NoteTests()
        let tests: [(String, () throws -> Void)] = [
            ("Text size stepping and JSON", suite.testTextSizeSteppingAndJSON),
            ("Legacy text JSON", suite.testLoadsLegacyTextNote),
            ("Legacy checklist JSON", suite.testLoadsLegacyChecklist),
            ("Legacy mixed JSON", suite.testLoadsLegacyMixedNote),
            ("Mixed note JSON round trip", suite.testMixedNoteJSONRoundTripInEitherMode),
            ("Mixed note display title and search", suite.testDisplayTitleAndSearchOnMixedNotes),
            ("Mixed note Markdown export and paste", suite.testMixedNoteMarkdownExportAndPasteRoundTrip),
            ("Text highlights apply, split, merge, and JSON", suite.testTextHighlightsApplySplitMergeAndJSON),
            ("Move and shift blocks with subtasks", suite.testMoveAndShiftBlocksWithSubtasks)
        ]
        var failures = 0
        for (name, test) in tests {
            do {
                try test()
                print("PASS: \(name)")
            } catch {
                failures += 1
                print("FAIL: \(name): \(error)")
            }
        }
        print("\(tests.count) tests, \(failures) failures")
        if failures > 0 { exit(1) }
    }

    func testTextSizeSteppingAndJSON() throws {
        var note = Note()
        try expectEqual(note.textSize, 13)
        note.stepFontSize(1)
        try expectEqual(note.textSize, 15)
        try expectEqual(try NoteJSON.decode(NoteJSON.encode([note]))[0].fontSize, 15)
        note.stepFontSize(100)
        try expectEqual(note.textSize, 29)
        note.stepFontSize(-100)
        try expectEqual(note.textSize, 9)
        note.stepFontSize(0)
        try expectEqual(note.fontSize, nil)
    }

    func testLoadsLegacyTextNote() throws {
        let json = """
        [{
            "id": "41F21271-D8C5-40A8-B447-10BDCFC31D08",
            "body": "Call the venue",
            "createdAt": "2001-01-01T00:00:00Z"
        }]
        """
        let notes = try NoteJSON.decode(Data(json.utf8))
        try expectEqual(notes.count, 1)
        let note = try unwrap(notes.first)
        try expectEqual(note.id.uuidString, "41F21271-D8C5-40A8-B447-10BDCFC31D08")
        try expectEqual(note.kind, .text)
        try expectEqual(note.body, "Call the venue")
        try expectEqual(note.createdAt, Date(timeIntervalSinceReferenceDate: 0))
        try expect(note.items.isEmpty)
        try expect(note.images.isEmpty)
        try expectEqual(note.color, .yellow)
        try expectFalse(note.archived)
        try expectFalse(note.pinned)
    }

    func testLoadsLegacyChecklist() throws {
        let json = """
        [{
            "title": "Packing",
            "items": [
                {"id": "56A9572C-0700-4C0C-A8CF-0ECCC9CA009E", "text": "Passport", "done": true},
                {"id": "FE367EA2-FC16-402B-96FA-84C58B863BA1", "text": "Charger", "done": false}
            ]
        }]
        """
        let notes = try NoteJSON.decode(Data(json.utf8))
        try expectEqual(notes.count, 1)
        let note = try unwrap(notes.first)
        try expectEqual(note.kind, .checklist)
        try expectEqual(note.title, "Packing")
        try expectEqual(note.body, "")
        try expectEqual(note.items.map(\.id.uuidString), [
            "56A9572C-0700-4C0C-A8CF-0ECCC9CA009E", "FE367EA2-FC16-402B-96FA-84C58B863BA1"
        ])
        try expectEqual(note.items.map(\.text), ["Passport", "Charger"])
        try expectEqual(note.items.map(\.done), [true, false])
        try expectEqual(note.doneCount, 1)
    }

    func testLoadsLegacyMixedNote() throws {
        let json = """
        [{
            "body": "Existing text",
            "items": [
                {"id": "56A9572C-0700-4C0C-A8CF-0ECCC9CA009E", "text": "Existing todo", "done": true}
            ]
        }]
        """
        let note = try unwrap(NoteJSON.decode(Data(json.utf8)).first)
        try expectEqual(note.blocks.map(\.text), ["Existing text", "Existing todo"])
        try expectEqual(note.blocks.map(\.isTodo), [false, true])
        try expectEqual(note.doneCount, 1)
    }

    func testMixedNoteJSONRoundTripInEitherMode() throws {
        var note = mixedNote
        note.images = ["venue.png"]
        note.color = .blue
        note.createdAt = Date(timeIntervalSinceReferenceDate: 0)
        note.updatedAt = Date(timeIntervalSinceReferenceDate: 60)
        note.pinned = true
        note.mode = .onTop
        note.frame = Rect(CGRect(x: 10, y: 20, width: 200, height: 300))

        for kind in [NoteKind.text, .checklist] {
            note.kind = kind
            let data = try NoteJSON.encode([note])
            let loaded = try NoteJSON.decode(data)
            try expectEqual(loaded, [note])
        }
    }

    func testDisplayTitleAndSearchOnMixedNotes() throws {
        var note = mixedNote

        for kind in [NoteKind.text, .checklist] {
            note.kind = kind
            try expectEqual(note.displayTitle, "Weekend plans")
            try expect(note.matches("WEEKEND"))
            try expect(note.matches("VENUE"))
            try expect(note.matches("TICKETS"))
            try expect(note.matches("hotel"))
            try expectFalse(note.matches("airport"))
        }

        note.title = " \n"
        note.blocks = [.paragraph(" \nCall the venue\nConfirm opening hours"), NoteBlock(text: "Book tickets")]
        try expectEqual(note.displayTitle, "Call the venue")
        note.blocks[0].text = " \n"
        try expectEqual(note.displayTitle, "Book tickets")
        note.blocks[1].text = " "
        try expectEqual(note.displayTitle, "Untitled sticky")
    }

    func testMixedNoteMarkdownExportAndPasteRoundTrip() throws {
        let original = mixedNote
        let imageURL: (String) -> URL = { URL(fileURLWithPath: "/images").appendingPathComponent($0) }
        let markdown = MarkdownExport.markdown(original, imageURL: imageURL)
        try expectEqual(markdown, """
        # Weekend plans

        Call the venue
        - [ ] Book tickets
        Confirm opening hours
            - [x] Reserve hotel
        """)

        var pasted = Note()
        MarkdownExport.apply(markdown, to: &pasted)

        try expectEqual(pasted.title, "Weekend plans")
        try expectEqual(pasted.body, original.body)
        try expectEqual(pasted.items.map(\.text), original.nonEmptyItems.map(\.text))
        try expectEqual(pasted.items.map(\.done), original.nonEmptyItems.map(\.done))
        try expectEqual(pasted.items.map(\.depth), [0, 1])
        try expectEqual(pasted.blocks.map(\.isTodo), [false, true, false, true])
        try expectEqual(MarkdownExport.markdown(pasted, imageURL: imageURL), markdown)
    }

    private var mixedNote: Note {
        var note = Note()
        note.title = "  Weekend plans  "
        note.blocks = [
            .paragraph("Call the venue"),
            NoteBlock(text: " "),
            NoteBlock(text: "Book tickets"),
            .paragraph("Confirm opening hours"),
            NoteBlock(text: "Reserve hotel", done: true, indentation: 1)
        ]
        return note
    }

    func testTextHighlightsApplySplitMergeAndJSON() throws {
        var block = NoteBlock.paragraph("Hello bright world")
        try expectEqual(block.highlights, nil)

        // Highlight entire "Hello bright" (0..<12) in yellow
        block.applyHighlight(.yellow, in: NSRange(location: 0, length: 12))
        try expectEqual(block.highlights, [TextHighlight(start: 0, length: 12, color: .yellow)])

        // Overwrite middle "bright" (6..<12) with blue -> splits cleanly
        block.applyHighlight(.blue, in: NSRange(location: 6, length: 6))
        try expectEqual(block.highlights, [
            TextHighlight(start: 0, length: 6, color: .yellow),
            TextHighlight(start: 6, length: 6, color: .blue)
        ])

        // Extend blue adjacent to " world" (12..<18) -> merges into single blue span (6..<18)
        block.applyHighlight(.blue, in: NSRange(location: 12, length: 6))
        try expectEqual(block.highlights, [
            TextHighlight(start: 0, length: 6, color: .yellow),
            TextHighlight(start: 6, length: 12, color: .blue)
        ])

        // JSON round-trip preserves highlights
        var note = Note()
        note.blocks = [block]
        let loaded = try NoteJSON.decode(NoteJSON.encode([note]))[0]
        try expectEqual(loaded.blocks[0].highlights, block.highlights)

        // Punch a hole in the middle of blue (10..<14)
        block.applyHighlight(nil, in: NSRange(location: 10, length: 4))
        try expectEqual(block.highlights, [
            TextHighlight(start: 0, length: 6, color: .yellow),
            TextHighlight(start: 6, length: 4, color: .blue),
            TextHighlight(start: 14, length: 4, color: .blue)
        ])

        // Clear all -> highlights becomes nil
        block.applyHighlight(nil, in: NSRange(location: 0, length: 100))
        try expectEqual(block.highlights, nil)

        // Task color persists across JSON round-trip
        var task = NoteBlock(text: "Urgent task", color: .pink)
        var coloredNote = Note()
        coloredNote.blocks = [task]
        let decodedTask = try NoteJSON.decode(NoteJSON.encode([coloredNote]))[0].blocks[0]
        try expectEqual(decodedTask.color, .pink)
        task.color = nil
        try expectEqual(task.color, nil)
    }

    func testMoveAndShiftBlocksWithSubtasks() throws {
        let a = NoteBlock(text: "A")
        let a1 = NoteBlock(text: "A1", indentation: 1)
        let b = NoteBlock(text: "B")
        let c = NoteBlock(text: "C")

        var note = Note()
        note.blocks = [a, a1, b, c]

        // Dropping parent onto its own child is a no-op
        try expectFalse(note.moveBlock(a.id, relativeTo: a1.id, after: false))
        try expectEqual(note.blocks.map(\.text), ["A", "A1", "B", "C"])

        // Moving parent A after B moves [A, A1] together
        try expect(note.moveBlock(a.id, relativeTo: b.id, after: true))
        try expectEqual(note.blocks.map(\.text), ["B", "A", "A1", "C"])

        // Moving C before B puts C first
        try expect(note.moveBlock(c.id, relativeTo: b.id, after: false))
        try expectEqual(note.blocks.map(\.text), ["C", "B", "A", "A1"])

        // Moving C to end (targetID == nil)
        try expect(note.moveBlock(c.id, relativeTo: nil, after: true))
        try expectEqual(note.blocks.map(\.text), ["B", "A", "A1", "C"])

        // Shifting B down moves it after [A, A1]
        try expect(note.shiftBlock(b.id, by: 1))
        try expectEqual(note.blocks.map(\.text), ["A", "A1", "B", "C"])

        // Shifting top item up is a no-op
        try expectFalse(note.shiftBlock(a.id, by: -1))
        // Shifting bottom item down is a no-op
        try expectFalse(note.shiftBlock(c.id, by: 1))
    }
}

private struct TestFailure: Error, CustomStringConvertible {
    let description: String

    init(_ message: String, line: UInt) {
        description = "NoteTests.swift:\(line): \(message)"
    }
}

private func expectEqual<T: Equatable>(_ actual: T, _ expected: T, line: UInt = #line) throws {
    guard actual == expected else {
        throw TestFailure("Expected \(String(reflecting: expected)), got \(String(reflecting: actual))", line: line)
    }
}

private func expect(_ condition: Bool, line: UInt = #line) throws {
    try expectEqual(condition, true, line: line)
}

private func expectFalse(_ condition: Bool, line: UInt = #line) throws {
    try expectEqual(condition, false, line: line)
}

private func unwrap<T>(_ value: T?, line: UInt = #line) throws -> T {
    guard let value else { throw TestFailure("Expected a value, got nil", line: line) }
    return value
}
