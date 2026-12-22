import AppKit
import SwiftUI

/// The sticky itself — plain text or a checklist, plus pasted images.
/// Used both in pinned desktop windows and in the main Tack window.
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
            VStack(alignment: .leading, spacing: 0) {
                // Top accent bar: thin muted color rule
                Rectangle()
                    .fill(note.color.accent)
                    .frame(height: inWindow ? 2 : 3)

                toolbar(note)
                    .padding(.horizontal, inWindow ? 10 : 20)

                Rectangle()
                    .fill(Cyber.line)
                    .frame(height: 1)

                content(note)
                    .padding(.horizontal, inWindow ? 12 : 24)
                    .padding(.top, inWindow ? 10 : 16)
                    .padding(.bottom, 8)

                if !note.images.isEmpty {
                    imageStrip(note)
                        .padding(.horizontal, inWindow ? 12 : 24)
                        .padding(.bottom, 8)
                }

                Rectangle()
                    .fill(Cyber.line)
                    .frame(height: 1)

                footer(note)
                    .padding(.horizontal, inWindow ? 12 : 24)
                    .padding(.vertical, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(note.color.color)
            .overlay(
                Rectangle().stroke(
                    dropTargeted ? Cyber.ink : (inWindow ? Cyber.line : Color.clear),
                    lineWidth: dropTargeted ? 2 : 1
                )
            )
            .onDrop(of: [.image, .fileURL], isTargeted: $dropTargeted) { PasteRouter.handleDrop($0, into: id) }
            .foregroundStyle(Cyber.ink)
            .onAppear { if !inWindow { PasteRouter.activeNote = id } }
            .onDisappear { if !inWindow, PasteRouter.activeNote == id { PasteRouter.activeNote = nil } }
            .onExitCommand { if !inWindow { onBack?() } }
        } else {
            Text("This sticky was deleted.")
                .font(Cyber.font(14))
                .foregroundStyle(Cyber.muted)
                .padding()
        }
    }

    // MARK: Toolbar

    @ViewBuilder private func toolbar(_ note: Note) -> some View {
        HStack(spacing: 6) {
            if inWindow {
                Spacer().frame(width: 22) // room for the native close button
                HatchView(spacing: 4, lineWidth: 0.8)
                    .frame(width: 24, height: 14)
                    .overlay(Rectangle().stroke(Cyber.line, lineWidth: 1))
                    .help("Drag note")
            } else if let onBack {
                Button(action: onBack) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .regular))
                        Text("Back")
                            .font(Cyber.font(12.5))
                    }
                    .foregroundStyle(Cyber.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .overlay(Rectangle().stroke(Cyber.line, lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Back to all stickies (Esc)")
            }

            TextField("Untitled sticky", text: store.titleBinding(id))
                .textFieldStyle(.plain)
                .font(Cyber.font(inWindow ? min(textSize + 1, 16) : 18))
                .foregroundStyle(Cyber.ink)
                .frame(minWidth: 40, maxWidth: .infinity)
                .padding(.leading, inWindow ? 2 : 6)

            Button { insert(NoteBlock(), after: focused) } label: {
                ActionIcon(systemName: "checklist")
            }
            .buttonStyle(.plain)
            .help("Add todo")

            Button {
                MarkdownExport.copy(note)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
            } label: {
                ActionIcon(systemName: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(.plain)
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
                    Button {
                        store.update(id) { $0.color = c }
                    } label: {
                        HStack {
                            Text(c.rawValue.capitalized)
                            if note.color == c { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: {
                ActionIcon(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Note options")

            Button {
                store.update(id, touch: false) { $0.mode = $0.mode == .desktop ? .onTop : .desktop }
            } label: {
                Image(systemName: note.mode == .onTop ? "square.stack.3d.up.fill" : "square.stack.3d.up")
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(note.mode == .onTop ? Cyber.paper : Cyber.ink)
                    .frame(width: 26, height: 26)
                    .background(note.mode == .onTop ? Cyber.ink : Color.clear)
                    .overlay(Rectangle().stroke(note.mode == .onTop ? Cyber.ink : Color.clear, lineWidth: 1))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Always on top")
            .accessibilityLabel("Always on top")
            .accessibilityAddTraits(note.mode == .onTop ? .isSelected : [])

            if !inWindow {
                PinButton(isPinned: note.pinned, compact: true) {
                    store.update(id, touch: false) { $0.pinned.toggle() }
                }
            }

            Button {
                store.setArchived(id, !note.archived)
                if !inWindow { onBack?() }
            } label: {
                ActionIcon(systemName: note.archived ? "tray.and.arrow.up" : "archivebox")
            }
            .buttonStyle(.plain)
            .help(note.archived ? "Restore" : "Archive (keeps it in history)")
        }
        .frame(height: inWindow ? 32 : 48)
    }

    // MARK: Note content

    private func content(_ note: Note) -> some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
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
                    HStack(spacing: 14) {
                        Button { insert(.paragraph(), after: focused) } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "text.alignleft").font(.system(size: 10.5))
                                Text("Add text").font(Cyber.font(12))
                            }
                        }
                        Button { insert(NoteBlock(), after: focused) } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus").font(.system(size: 10.5))
                                Text("Add todo").font(Cyber.font(12))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Cyber.muted)
                    .padding(.top, 8)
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
            .font(Cyber.font(textSize))
            .foregroundStyle(Cyber.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .focused($focused, equals: block.id)
    }

    private func todoRow(_ item: NoteBlock) -> some View {
        let showsCompletedText = item.done && focused != item.id && !item.text.isEmpty

        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button { toggle(item.id) } label: {
                ZStack {
                    Rectangle()
                        .fill(item.done ? Cyber.ink : Color.clear)
                        .frame(width: max(13, textSize), height: max(13, textSize))
                        .overlay(Rectangle().stroke(item.done ? Cyber.ink : Cyber.lineStrong, lineWidth: 1.2))
                    if item.done {
                        Image(systemName: "checkmark")
                            .font(.system(size: max(8, textSize - 4), weight: .medium))
                            .foregroundStyle(Cyber.paper)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            blockField(item, prompt: "To do…")
                .foregroundStyle(showsCompletedText ? Color.clear : Cyber.ink)
                .overlay(alignment: .topLeading) {
                    if showsCompletedText {
                        Text(item.text)
                            .font(Cyber.font(textSize))
                            .foregroundStyle(Cyber.muted)
                            .strikethrough()
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .opacity(item.done ? 0.6 : 1)
                .onKeyPress(.return) {
                    insert(NoteBlock(), after: item.id)
                    return .handled
                }

            if hovered == item.id {
                Button { removeBlock(item.id, focusPrevious: false) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .regular))
                        .foregroundStyle(Cyber.muted)
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, CGFloat(item.depth) * 14)
        .onHover { hovered = $0 ? item.id : (hovered == item.id ? nil : hovered) }
    }

    // MARK: Images

    private func imageStrip(_ note: Note) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(note.images, id: \.self) { name in ImageThumb(noteID: id, name: name) }
            }
        }
        .frame(height: 76)
    }

    // MARK: Footer

    @ViewBuilder private func footer(_ note: Note) -> some View {
        HStack(spacing: 10) {
            if note.hasItems {
                let total = note.nonEmptyItems.count
                let done = note.nonEmptyItems.filter(\.done).count
                Text("\(done)/\(total) done")
                    .font(Cyber.mono(11))
                    .foregroundStyle(done == total && total > 0 ? Cyber.green : Cyber.muted)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Cyber.line)
                        Rectangle()
                            .fill(Cyber.ink)
                            .frame(width: total > 0 ? geo.size.width * CGFloat(done) / CGFloat(total) : 0)
                    }
                }
                .frame(width: 60, height: 3)
            } else if note.images.isEmpty {
                Text("⌘V or drop to add images")
                    .font(Cyber.mono(11))
                    .foregroundStyle(Cyber.muted)
            }
            Spacer()
            if note.items.contains(where: \.done) {
                Button("Clear done") { store.update(id) { $0.blocks.removeAll { $0.isTodo && $0.done } } }
                    .buttonStyle(.plain)
                    .font(Cyber.font(11.5))
                    .foregroundStyle(Cyber.muted)
            }
        }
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

/// A square-cornered thumbnail: click to open full size in Preview, hover to remove.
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
                    .clipped()
                    .overlay(Rectangle().stroke(Cyber.line, lineWidth: 1))
                    .onTapGesture { NSWorkspace.shared.open(ImageStore.url(name)) }
                    .help("Click to open")
            } else {
                Rectangle()
                    .fill(Cyber.bg2)
                    .frame(width: 72, height: 72)
                    .overlay(Rectangle().stroke(Cyber.line, lineWidth: 1))
            }
            if hover {
                Button { store.removeImage(noteID, name) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Cyber.paper)
                        .frame(width: 18, height: 18)
                        .background(Cyber.ink)
                }
                .buttonStyle(.plain)
                .padding(2)
            }
        }
        .onHover { hover = $0 }
    }
}
