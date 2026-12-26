import AppKit
import SwiftUI

extension NSAttributedString.Key {
    static let tackHighlight = NSAttributedString.Key("io.github.boyanangelov.tack.highlight")
}

/// Auto-sizing NSTextView wrapper that renders and edits inline color highlights
/// while preserving plain-text paste, placeholder text, selection tracking, and keyboard flow.
struct HighlightedBlockEditor: NSViewRepresentable {
    let blockID: UUID
    let text: String
    let highlights: [TextHighlight]
    let prompt: String
    let fontSize: CGFloat
    let isTodo: Bool
    let isCompleted: Bool
    let isFocused: Bool

    let onChange: (String, [TextHighlight]) -> Void
    let onFocusChange: (Bool) -> Void
    let onSelectionChange: (NSRange) -> Void
    let onApplyHighlight: (NoteColor?, NSRange) -> Void
    let onReturn: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> BlockTextView {
        let view = BlockTextView()
        view.delegate = context.coordinator
        view.isEditable = true
        view.isSelectable = true
        view.isRichText = true
        view.importsGraphics = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.insertionPointColor = Cyber.inkNS
        view.onFocusChange = { focused in
            context.coordinator.parent.onFocusChange(focused)
        }
        view.onMenuHighlight = { color, range in
            context.coordinator.parent.onApplyHighlight(color, range)
        }
        context.coordinator.applyState(to: view, force: true)
        return view
    }

    func updateNSView(_ nsView: BlockTextView, context: Context) {
        let wasFocused = context.coordinator.parent.isFocused
        context.coordinator.parent = self
        nsView.onFocusChange = { focused in
            context.coordinator.parent.onFocusChange(focused)
        }
        nsView.onMenuHighlight = { color, range in
            context.coordinator.parent.onApplyHighlight(color, range)
        }
        context.coordinator.applyState(to: nsView, force: false)

        if isFocused && !wasFocused {
            DispatchQueue.main.async {
                guard let window = nsView.window, window.firstResponder !== nsView else { return }
                window.makeFirstResponder(nsView)
                let end = (nsView.string as NSString).length
                nsView.setSelectedRange(NSRange(location: end, length: 0))
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: BlockTextView, context: Context) -> CGSize? {
        let width = max(40, proposal.width ?? nsView.bounds.width)
        return nsView.measuredSize(forWidth: width)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: HighlightedBlockEditor
        private var isSyncing = false
        private var lastText: String?
        private var lastHighlights: [TextHighlight]?
        private var lastFontSize: CGFloat?
        private var lastCompleted: Bool?

        init(_ parent: HighlightedBlockEditor) {
            self.parent = parent
        }

        func applyState(to textView: BlockTextView, force: Bool) {
            let normalized = NoteBlock.normalizeHighlights(parent.highlights, textLength: (parent.text as NSString).length)
            textView.placeholder = parent.prompt
            textView.baseFont = Cyber.nsFont(parent.fontSize)

            let needsUpdate = force
                || lastText != parent.text
                || lastHighlights != normalized
                || lastFontSize != parent.fontSize
                || lastCompleted != parent.isCompleted
                || textView.string != parent.text

            guard needsUpdate else { return }

            let savedRanges = textView.selectedRanges
            isSyncing = true
            defer { isSyncing = false }

            let attr = buildAttributedString(
                text: parent.text,
                highlights: normalized,
                font: textView.baseFont,
                completed: parent.isCompleted
            )
            textView.textStorage?.setAttributedString(attr)

            let maxLen = (parent.text as NSString).length
            let clampedRanges: [NSValue] = savedRanges.compactMap { val in
                let r = val.rangeValue
                let loc = min(r.location, maxLen)
                let len = min(r.length, maxLen - loc)
                return NSValue(range: NSRange(location: loc, length: len))
            }
            if !clampedRanges.isEmpty {
                textView.selectedRanges = clampedRanges
            }
            updateTypingAttributes(for: textView)

            lastText = parent.text
            lastHighlights = normalized
            lastFontSize = parent.fontSize
            lastCompleted = parent.isCompleted

            textView.needsDisplay = true
            textView.invalidateIntrinsicContentSize()
        }

        private func buildAttributedString(
            text: String,
            highlights: [TextHighlight],
            font: NSFont,
            completed: Bool
        ) -> NSAttributedString {
            var base: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: completed ? Cyber.mutedNS : Cyber.inkNS
            ]
            if completed {
                base[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                base[.strikethroughColor] = Cyber.mutedNS
            }
            let result = NSMutableAttributedString(string: text, attributes: base)
            let totalLen = result.length
            for h in highlights {
                let loc = max(0, min(totalLen, h.start))
                let len = max(0, min(totalLen - loc, h.length))
                guard len > 0 else { continue }
                let range = NSRange(location: loc, length: len)
                result.addAttributes([
                    .backgroundColor: h.color.highlightNSColor,
                    .tackHighlight: h.color.rawValue
                ], range: range)
            }
            return result
        }

        private func extractHighlights(from textView: NSTextView) -> [TextHighlight] {
            guard let storage = textView.textStorage, storage.length > 0 else { return [] }
            var found: [TextHighlight] = []
            storage.enumerateAttribute(.tackHighlight, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
                if let raw = value as? String, let color = NoteColor(rawValue: raw), range.length > 0 {
                    found.append(TextHighlight(start: range.location, length: range.length, color: color))
                }
            }
            return NoteBlock.normalizeHighlights(found, textLength: storage.length)
        }

        private func updateTypingAttributes(for textView: BlockTextView) {
            var attrs: [NSAttributedString.Key: Any] = [
                .font: textView.baseFont,
                .foregroundColor: parent.isCompleted ? Cyber.mutedNS : Cyber.inkNS
            ]
            if parent.isCompleted {
                attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                attrs[.strikethroughColor] = Cyber.mutedNS
            }
            // Keep highlight typing attributes only when the caret sits strictly inside a highlight.
            let sel = textView.selectedRange()
            if sel.length == 0, let storage = textView.textStorage, sel.location > 0, sel.location < storage.length {
                let prev = storage.attribute(.tackHighlight, at: sel.location - 1, effectiveRange: nil) as? String
                let next = storage.attribute(.tackHighlight, at: sel.location, effectiveRange: nil) as? String
                if let raw = prev, raw == next, let color = NoteColor(rawValue: raw) {
                    attrs[.tackHighlight] = raw
                    attrs[.backgroundColor] = color.highlightNSColor
                }
            }
            textView.typingAttributes = attrs
        }

        func textDidChange(_ notification: Notification) {
            guard !isSyncing, let textView = notification.object as? BlockTextView else { return }
            let newText = textView.string
            let newHighlights = extractHighlights(from: textView)
            lastText = newText
            lastHighlights = newHighlights
            textView.needsDisplay = true
            textView.invalidateIntrinsicContentSize()
            parent.onChange(newText, newHighlights)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isSyncing, let textView = notification.object as? BlockTextView else { return }
            updateTypingAttributes(for: textView)
            parent.onSelectionChange(textView.selectedRange())
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)),
               parent.isTodo,
               !NSEvent.modifierFlags.contains(.shift) {
                parent.onReturn?()
                return true
            }
            return false
        }
    }
}

final class BlockTextView: NSTextView {
    var placeholder: String = "" {
        didSet { if oldValue != placeholder { needsDisplay = true } }
    }
    var baseFont: NSFont = Cyber.nsFont(13)
    var onFocusChange: ((Bool) -> Void)?
    var onMenuHighlight: ((NoteColor?, NSRange) -> Void)?

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok { onFocusChange?(true) }
        return ok
    }

    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        if ok { onFocusChange?(false) }
        return ok
    }

    override func paste(_ sender: Any?) {
        pasteAsPlainText(sender)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if string.isEmpty && !placeholder.isEmpty {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: baseFont,
                .foregroundColor: Cyber.mutedNS.withAlphaComponent(0.55)
            ]
            (placeholder as NSString).draw(at: textContainerOrigin, withAttributes: attrs)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        let highlightItem = NSMenuItem(title: "Highlight", action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: "Highlight")

        for color in NoteColor.allCases {
            let item = NSMenuItem(title: color.rawValue.capitalized, action: #selector(applyMenuHighlight(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = color.rawValue
            item.image = swatchImage(for: color)
            submenu.addItem(item)
        }
        submenu.addItem(.separator())
        let clear = NSMenuItem(title: "Remove Highlight", action: #selector(clearMenuHighlight(_:)), keyEquivalent: "")
        clear.target = self
        submenu.addItem(clear)

        highlightItem.submenu = submenu
        menu.insertItem(.separator(), at: 0)
        menu.insertItem(highlightItem, at: 0)
        return menu
    }

    @objc private func applyMenuHighlight(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let color = NoteColor(rawValue: raw) else { return }
        let range = effectiveHighlightRange()
        guard range.length > 0 else { return }
        onMenuHighlight?(color, range)
    }

    @objc private func clearMenuHighlight(_ sender: NSMenuItem) {
        let range = effectiveHighlightRange()
        guard range.length > 0 else { return }
        onMenuHighlight?(nil, range)
    }

    private func effectiveHighlightRange() -> NSRange {
        let sel = selectedRange()
        if sel.length > 0 { return sel }
        return NSRange(location: 0, length: (string as NSString).length)
    }

    private func swatchImage(for color: NoteColor) -> NSImage {
        let size = NSSize(width: 12, height: 12)
        return NSImage(size: size, flipped: false) { rect in
            color.highlightNSColor.setFill()
            rect.fill()
            color.accentNSColor.setStroke()
            let path = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
            path.lineWidth = 1
            path.stroke()
            return true
        }
    }

    func measuredSize(forWidth width: CGFloat) -> CGSize {
        guard let container = textContainer, let manager = layoutManager else {
            return CGSize(width: width, height: ceil(baseFont.ascender - baseFont.descender + baseFont.leading) + 2)
        }
        if abs(container.containerSize.width - width) > 0.5 {
            container.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        }
        manager.ensureLayout(for: container)
        let used = manager.usedRect(for: container)
        let lineHeight = ceil(manager.defaultLineHeight(for: baseFont))
        return CGSize(width: width, height: max(lineHeight, ceil(used.height)))
    }
}
