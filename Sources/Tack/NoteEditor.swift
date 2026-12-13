import AppKit
import SwiftUI

/// The sticky itself — plain text or a checklist, plus pasted images.
/// Used both in pinned desktop windows and in the menu bar popover.
struct NoteEditor: View {
    @EnvironmentObject var store: NoteStore
    let id: UUID
    var inWindow: Bool
    var onBack: (() -> Void)? = nil

    @FocusState private var focused: UUID?
    @State private var hovered: UUID?
    @State private var copied = false
    @State private var dropTargeted = false

    private var textSize: CGFloat { CGFloat(store.note(id)?.textSize ?? Note.defaultFontSize) }

    var body: some View {
        if let note = store.note(id) {
            VStack(alignment: .leading, spacing: 4) {
                toolbar(note)
                Divider().opacity(0.4)

                content(note)

                if !note.images.isEmpty { imageStrip(note) }
                footer(note)
            }
            .padding(.horizontal, 12)
            .padding(.top, inWindow ? 2 : 6)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(note.color.color)
            .overlay(dropTargeted ? RoundedRectangle(cornerRadius: 6).stroke(Color.black.opacity(0.35), lineWidth: 2).padding(3) : nil)
            .onDrop(of: [.image, .fileURL], isTargeted: $dropTargeted) { PasteRouter.handleDrop($0, into: id) }
            .environment(\.colorScheme, .light)
            .foregroundStyle(Color.black.opacity(0.85))
            .onAppear { if !inWindow { PasteRouter.popoverNote = id } }
            .onDisappear { if !inWindow, PasteRouter.popoverNote == id { PasteRouter.popoverNote = nil } }
        } else {
            Text("This sticky was deleted.").padding()
        }
    }

    // MARK: Toolbar

    @ViewBuilder private func toolbar(_ note: Note) -> some View {
        HStack(spacing: 4) {
            if inWindow {
                Spacer().frame(width: 18) // room for the native close button
                Image(systemName: "line.3.horizontal")
                    .foregroundStyle(Color.black.opacity(0.35))
                    .frame(width: 20)
                    .help("Drag note")
            } else if let onBack {
                Button(action: onBack) { Image(systemName: "chevron.left") }
                    .help("Back to all stickies")
            }

            TextField("Title", text: store.titleBinding(id))
                .textFieldStyle(.plain)
                .font(.system(size: min(textSize + 1, 16), weight: .semibold))  // the toolbar height is fixed
                .foregroundStyle(Color.black.opacity(0.85))
                .frame(minWidth: 35, maxWidth: .infinity)

            Button { insert(NoteBlock(), after: focused) } label: {
                Image(systemName: "checklist")
            }
            .help("Add todo")

            Button {
                MarkdownExport.copy(note)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
            } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc") }
                .help("Copy as Markdown (⌘⇧C)")
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .accessibilityLabel("Copy as Markdown")

            Menu {
                Button("Paste Markdown") { store.pasteMarkdown(into: id) }
                Divider()
                Button("Bigger Text (⌘+)") { store.stepFontSize(id, 1) }
                    .disabled(note.textSize >= Note.fontSizeRange.upperBound)
                Button("Smaller Text (⌘−)") { store.stepFontSize(id, -1) }
                    .disabled(note.textSize <= Note.fontSizeRange.lowerBound)
                Button("Default Text Size (⌘0)") { store.stepFontSize(id, 0) }
                    .disabled(note.textSize == Note.defaultFontSize)
                Divider()
                ForEach(NoteColor.allCases, id: \.self) { c in
                    Button(c.rawValue.capitalized) { store.update(id) { $0.color = c } }
                }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help("Note options")

            Button {
                store.update(id, touch: false) { $0.mode = $0.mode == .desktop ? .onTop : .desktop }
            } label: {
                ActionIcon(systemName: note.mode == .onTop ? "square.stack.3d.up.fill" : "square.stack.3d.up")
                    .background(Color.black.opacity(note.mode == .onTop ? 0.13 : 0), in: RoundedRectangle(cornerRadius: 5))
            }
            .help("Always on top")
            .accessibilityLabel("Always on top")
            .accessibilityAddTraits(note.mode == .onTop ? .isSelected : [])

            if !inWindow {
                PinButton(isPinned: note.pinned) {
                    store.update(id, touch: false) { $0.pinned.toggle() }
                }
            }

            Button {
                store.setArchived(id, !note.archived)
                if !inWindow { onBack?() }
            } label: { Image(systemName: note.archived ? "tray.and.arrow.up" : "archivebox") }
                .help(note.archived ? "Restore" : "Archive (keeps it in history)")
        }
        .buttonStyle(.plain)
        .font(.system(size: 12))
        .foregroundStyle(Color.black.opacity(0.6))
        .frame(height: inWindow ? 28 : 36)
    }

    // MARK: Note content

    private func content(_ note: Note) -> some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(note.blocks) { block in
                        Group {
                            if block.isTodo {
                                todoRow(block)
                            } else {
                                blockField(block, prompt: "Write a note…")
                            }
                        }
                        .id(block.id)
                        .contextMenu {
                            Button("Add Text Below") { insert(.paragraph(), after: block.id) }
                            Button("Add Todo Below") { insert(NoteBlock(), after: block.id) }
                            Button("Remove", role: .destructive) { removeBlock(block.id, focusPrevious: false) }
                        }
                    }
                    HStack(spacing: 12) {
                        Button { insert(.paragraph(), after: focused) } label: {
                            Label("Add text", systemImage: "text.alignleft")
                        }
                        Button { insert(NoteBlock(), after: focused) } label: {
                            Label("Add todo", systemImage: "plus")
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity)
            .onChange(of: focused) { _, target in
                if let target { scroll.scrollTo(target) }
            }
        }
        .background {
            NoteEditingKeyMonitor { direction in
                guard let target = focused,
                      store.note(id)?.blocks.first(where: { $0.id == target })?.isTodo == true else { return false }
                store.indentItem(id, target, by: direction)
                return true
            } deleteLine: { editor in
                guard let target = focused, let blocks = store.note(id)?.blocks,
                      let block = blocks.first(where: { $0.id == target }),
                      block.text == editor.string else { return false }
                let selection = editor.selectedRange()
                guard selection.length == 0 else { return false }
                let text = editor.string as NSString
                let line = text.lineRange(for: selection)
                guard selection.location == line.location else { return false }

                if line.length == text.length {
                    guard blocks.count > 1 || block.isTodo || !block.text.isEmpty else { return false }
                    removeBlock(target, focusPrevious: true)
                } else {
                    var removal = line
                    if NSMaxRange(line) == text.length, line.location > 0 {
                        var contentsEnd = 0
                        text.getLineStart(nil, end: nil, contentsEnd: &contentsEnd,
                                          for: NSRange(location: line.location - 1, length: 0))
                        removal = NSRange(location: contentsEnd, length: text.length - contentsEnd)
                    }
                    editor.insertText("", replacementRange: removal)
                }
                return true
            }
        }
    }

    private func blockField(_ block: NoteBlock, prompt: String) -> some View {
        TextField(prompt, text: store.blockTextBinding(id, block.id), axis: .vertical)
            .textFieldStyle(.plain)
            .font(.system(size: textSize))
            .frame(maxWidth: .infinity, alignment: .leading)
            .focused($focused, equals: block.id)

    }

    private func todoRow(_ item: NoteBlock) -> some View {
        // The multiline TextField does not render strikethrough, so draw it with Text outside editing.
        let showsCompletedText = item.done && focused != item.id && !item.text.isEmpty

        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Button { toggle(item.id) } label: {
                Image(systemName: item.done ? "checkmark.square.fill" : "square")
                    .font(.system(size: textSize + 1))
                    .foregroundStyle(item.done ? Color.black.opacity(0.45) : Color.black.opacity(0.7))
            }
            .buttonStyle(.plain)

            blockField(item, prompt: "To do…")
                .foregroundStyle(showsCompletedText ? Color.clear : Color.primary)
                .overlay(alignment: .topLeading) {
                    if showsCompletedText {
                        Text(item.text)
                            .font(.system(size: textSize))
                            .strikethrough()
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .opacity(item.done ? 0.5 : 1)
                .onKeyPress(.return) {
                    insert(NoteBlock(), after: item.id)
                    return .handled
                }

            if hovered == item.id {
                Button { removeBlock(item.id, focusPrevious: false) } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
        .padding(.leading, CGFloat(item.depth) * 12)
        .onHover { hovered = $0 ? item.id : (hovered == item.id ? nil : hovered) }
    }

    // MARK: Images

    private func imageStrip(_ note: Note) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(note.images, id: \.self) { name in ImageThumb(noteID: id, name: name) }
            }
        }
        .frame(height: 72)
    }

    // MARK: Footer

    @ViewBuilder private func footer(_ note: Note) -> some View {
        HStack {
            if note.hasItems {
                let total = note.nonEmptyItems.count
                let done = note.nonEmptyItems.filter(\.done).count
                Text("\(done) of \(total) done")
                ProgressView(value: Double(done), total: Double(total))
                    .progressViewStyle(.linear).frame(width: 50).tint(.black.opacity(0.5))
            } else if note.images.isEmpty {
                Text("⌘V or drop to add images")
            }
            Spacer()
            if note.items.contains(where: \.done) {
                Button("Clear done") { store.update(id) { $0.blocks.removeAll { $0.isTodo && $0.done } } }
                    .buttonStyle(.plain)
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(Color.black.opacity(0.45))
    }

    // MARK: Actions

    private func toggle(_ itemID: UUID) {
        store.update(id) { n in
            if let i = n.blocks.firstIndex(where: { $0.id == itemID }) { n.blocks[i].done.toggle() }
        }
    }

    private func insert(_ block: NoteBlock, after blockID: UUID?) {
        store.update(id) { note in
            if let blockID, let index = note.blocks.firstIndex(where: { $0.id == blockID }) {
                var inserted = block
                if block.isTodo && note.blocks[index].isTodo {
                    inserted.indentation = note.blocks[index].depth
                }
                note.blocks.insert(inserted, at: index + 1)
            } else if note.blocks.count == 1, note.blocks[0].text.isEmpty {
                note.blocks = [block]
            } else {
                note.blocks.append(block)
            }
        }
        DispatchQueue.main.async { focused = block.id }
    }

    private func removeBlock(_ blockID: UUID, focusPrevious: Bool) {
        var nextFocus: UUID?
        store.update(id) { note in
            guard let index = note.blocks.firstIndex(where: { $0.id == blockID }) else { return }
            note.blocks.remove(at: index)
            if note.blocks.isEmpty { note.blocks = [.paragraph()] }
            nextFocus = note.blocks[max(0, index - 1)].id
        }
        if focusPrevious, let nextFocus { DispatchQueue.main.async { focused = nextFocus } }
    }

}

/// Handle row editing keys before the native field editor processes them.
private struct NoteEditingKeyMonitor: NSViewRepresentable {
    let indent: (Int) -> Bool
    let deleteLine: (NSTextView) -> Bool

    func makeNSView(context: Context) -> KeyMonitorView { KeyMonitorView(frame: .zero) }

    func updateNSView(_ view: KeyMonitorView, context: Context) {
        view.indent = indent
        view.deleteLine = deleteLine
    }

    final class KeyMonitorView: NSView {
        var indent: ((Int) -> Bool)?
        var deleteLine: ((NSTextView) -> Bool)?
        private var monitor: Any?

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            super.viewWillMove(toWindow: newWindow)
            guard newWindow != nil else { return }

            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, event.window === window,
                      let editor = window.firstResponder as? NSTextView,
                      !editor.hasMarkedText() else { return event }
                let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
                switch event.keyCode {
                case 48 where modifiers.isEmpty || modifiers == .shift:
                    return self.indent?(modifiers == .shift ? -1 : 1) == true ? nil : event
                case 51 where modifiers.isEmpty && !event.isARepeat:
                    return self.deleteLine?(editor) == true ? nil : event
                default:
                    return event
                }
            }
        }
    }
}

/// A thumbnail: click to open full size in Preview, hover to remove.
struct ImageThumb: View {
    @EnvironmentObject var store: NoteStore
    let noteID: UUID
    let name: String
    @State private var hover = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if let img = ImageStore.load(name) {
                Image(nsImage: img)
                    .resizable().scaledToFill()
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .onTapGesture { NSWorkspace.shared.open(ImageStore.url(name)) }
                    .help("Click to open")
            } else {
                RoundedRectangle(cornerRadius: 5).fill(.black.opacity(0.1)).frame(width: 72, height: 72)
            }
            if hover {
                Button { store.removeImage(noteID, name) } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 14))
                        .foregroundStyle(.white, .black.opacity(0.6))
                }
                .buttonStyle(.plain).padding(3)
            }
        }
        .onHover { hover = $0 }
    }
}
