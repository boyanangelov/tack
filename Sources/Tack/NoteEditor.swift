import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Shared drag state so block/task drags work synchronously within a note and across pinned windows.
@MainActor
final class BlockDragSession: ObservableObject {
    static let shared = BlockDragSession()
    @Published var dragging: (noteID: UUID, blockID: UUID)?
    private var endMonitor: Any?

    func begin(noteID: UUID, blockID: UUID) {
        dragging = (noteID, blockID)
        installEndMonitor()
    }

    func end() {
        dragging = nil
        if let endMonitor {
            NSEvent.removeMonitor(endMonitor)
            self.endMonitor = nil
        }
    }

    private func installEndMonitor() {
        if let endMonitor { NSEvent.removeMonitor(endMonitor) }
        // During an AppKit drag session, normal mouse-moved / mouse-down events pause until the drag ends.
        endMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .rightMouseDown]) { [weak self] event in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                self?.end()
            }
            return event
        }
    }
}

/// The sticky itself — plain text or a checklist, plus pasted images, text highlights, and draggable tasks.
/// Used both in pinned desktop windows and in the main Tack window.
struct NoteEditor: View {
    @EnvironmentObject var store: NoteStore
    @ObservedObject private var dragSession = BlockDragSession.shared
    let id: UUID
    var inWindow: Bool
    var onBack: (() -> Void)? = nil

    @State private var focused: UUID?
    @State private var lastFocused: UUID?
    @State private var hovered: UUID?
    @State private var copied = false
    @State private var dropTargeted = false
    @State private var windowHovered = false
    @State private var colorPopoverOpen = false
    @State private var highlightPopoverOpen = false
    @State private var taskColorPopoverBlockID: UUID?
    @State private var activeHighlightColor: NoteColor = .yellow
    @State private var selectionBlockID: UUID?
    @State private var selectionRange = NSRange(location: 0, length: 0)
    @State private var dropTarget: BlockDropTarget?
    @State private var rowHeights: [UUID: CGFloat] = [:]

    private var textSize: CGFloat { CGFloat(store.note(id)?.textSize ?? Note.defaultFontSize) }
    private var showWindowActions: Bool { !inWindow || windowHovered || colorPopoverOpen || highlightPopoverOpen }
    private var hasTextSelection: Bool { selectionBlockID != nil && selectionRange.length > 0 }

    var body: some View {
        if let note = store.note(id) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    // Top accent bar: thin muted color rule
                    Rectangle()
                        .fill(note.color.accent)
                        .frame(height: inWindow ? 2 : 3)

                    toolbar(note)
                        .padding(.horizontal, inWindow ? 10 : 20)
                }
                .background {
                    if inWindow { WindowDragRegion() }
                }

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

                if hasTextSelection {
                    Rectangle()
                        .fill(Cyber.line)
                        .frame(height: 1)

                    selectionHighlightBar
                        .padding(.horizontal, inWindow ? 12 : 24)
                        .padding(.vertical, 6)
                        .transition(.opacity)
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
            .onHover { windowHovered = $0 }
            .onAppear {
                if !inWindow { PasteRouter.activeNote = id }
                autoFocusIfEmpty(note)
            }
            .onChange(of: id) { _, newID in
                if !inWindow { PasteRouter.activeNote = newID }
                selectionBlockID = nil
                selectionRange = NSRange(location: 0, length: 0)
                dropTarget = nil
                if let nextNote = store.note(newID) { autoFocusIfEmpty(nextNote) }
            }
            .onDisappear { if !inWindow, PasteRouter.activeNote == id { PasteRouter.activeNote = nil } }
            .onExitCommand { if !inWindow { onBack?() } }
            .animation(.easeOut(duration: 0.12), value: hasTextSelection)
        } else {
            Text("This sticky was deleted.")
                .font(Cyber.font(14))
                .foregroundStyle(Cyber.muted)
                .padding()
        }
    }

    private func autoFocusIfEmpty(_ note: Note) {
        guard note.title.isEmpty, note.blocks.count == 1, note.blocks[0].text.isEmpty,
              let firstID = note.blocks.first?.id else { return }
        DispatchQueue.main.async { focused = firstID }
    }

    // MARK: Toolbar

    @ViewBuilder private func toolbar(_ note: Note) -> some View {
        HStack(spacing: 6) {
            if inWindow {
                Spacer().frame(width: 22) // room for the native close button
                HatchView(spacing: 4, lineWidth: 0.8)
                    .frame(width: 22, height: 14)
                    .overlay(Rectangle().stroke(Cyber.line, lineWidth: 1))
                    .allowsHitTesting(false)
                    .help("Drag note")
            } else if let onBack {
                Button { AppNavigation.shared.showSidebar.toggle() } label: {
                    ActionIcon(systemName: "sidebar.left")
                }
                .buttonStyle(.plain)
                .help("Toggle Sidebar (⌥⌘S)")

                Button(action: onBack) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .regular))
                        Text("Grid")
                            .font(Cyber.font(12.5))
                    }
                    .foregroundStyle(Cyber.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .overlay(Rectangle().stroke(Cyber.line, lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Back to grid (Esc)")
            }

            TextField("Untitled sticky", text: store.titleBinding(id))
                .textFieldStyle(.plain)
                .font(Cyber.font(inWindow ? min(textSize + 1, 16) : 18))
                .foregroundStyle(Cyber.ink)
                .frame(minWidth: 40, maxWidth: .infinity)
                .padding(.leading, inWindow ? 2 : 6)

            if showWindowActions {
                Button { insert(NoteBlock(), after: focused) } label: {
                    ActionIcon(systemName: "checklist")
                }
                .buttonStyle(.plain)
                .help("Add todo")

                HighlightPopoverButton(
                    activeColor: activeHighlightColor,
                    isPresented: $highlightPopoverOpen
                ) { color in
                    applyHighlightToActiveTarget(color)
                }

                if inWindow {
                    ColorSwatchPopoverButton(selected: note.color, isPresented: $colorPopoverOpen) { color in
                        store.update(id) { $0.color = color }
                    }
                }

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
                    if !inWindow && !note.archived {
                        Button("Open in Separate Window") { PinManager.shared.open(id) }
                        Divider()
                    }
                    Button("Paste Markdown") { store.pasteMarkdown(into: id) }
                    Divider()
                    Button("Bigger Text (⌘+)") { store.stepFontSize(id, 1) }
                        .disabled(note.textSize >= Note.fontSizeRange.upperBound)
                    Button("Smaller Text (⌘−)") { store.stepFontSize(id, -1) }
                        .disabled(note.textSize <= Note.fontSizeRange.lowerBound)
                    Button("Default Text Size (⌘0)") { store.stepFontSize(id, 0) }
                        .disabled(note.textSize == Note.defaultFontSize)
                } label: {
                    ActionIcon(systemName: "ellipsis")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Note options")
            }

            if inWindow && (showWindowActions || note.mode == .onTop) {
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
                .help(note.mode == .onTop ? "Floating above all windows (click for normal)" : "Always on top")
                .accessibilityLabel("Always on top")
                .accessibilityAddTraits(note.mode == .onTop ? .isSelected : [])
            }

            if !inWindow {
                PinButton(isPinned: note.pinned, compact: true) {
                    store.update(id, touch: false) { $0.pinned.toggle() }
                }
            }

            if showWindowActions {
                Button {
                    store.setArchived(id, !note.archived)
                    if !inWindow { onBack?() }
                } label: {
                    ActionIcon(systemName: note.archived ? "tray.and.arrow.up" : "archivebox")
                }
                .buttonStyle(.plain)
                .help(note.archived ? "Restore" : "Archive (keeps it in history)")
            }
        }
        .frame(height: inWindow ? 32 : 48)
        .animation(.easeOut(duration: 0.12), value: showWindowActions)
    }

    // MARK: Selection Highlight Bar

    private var selectionHighlightBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "highlighter")
                .font(.system(size: 10.5))
                .foregroundStyle(Cyber.muted)

            HighlightSwatchRow(active: activeHighlightColor, size: 13) { color in
                applyHighlightToActiveTarget(color)
            }

            Spacer(minLength: 4)

            Text("⌘⇧H")
                .font(Cyber.mono(10))
                .foregroundStyle(Cyber.muted)
        }
    }

    // MARK: Note content

    private func content(_ note: Note) -> some View {
        GeometryReader { geo in
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(note.blocks) { block in
                            blockRow(block)
                                .id(block.id)
                                .opacity(isDragging(block.id) ? 0.35 : 1)
                                .overlay(alignment: .top) {
                                    if dropTarget == BlockDropTarget(blockID: block.id, after: false) {
                                        DropInsertionLine()
                                            .padding(.leading, block.isTodo ? CGFloat(block.depth) * 14 : 0)
                                            .offset(y: -4)
                                    }
                                }
                                .overlay(alignment: .bottom) {
                                    if dropTarget == BlockDropTarget(blockID: block.id, after: true) {
                                        DropInsertionLine()
                                            .padding(.leading, block.isTodo ? CGFloat(block.depth) * 14 : 0)
                                            .offset(y: 4)
                                    }
                                }
                                .background(
                                    GeometryReader { rowGeo in
                                        Color.clear
                                            .onAppear { rowHeights[block.id] = rowGeo.size.height }
                                            .onChange(of: rowGeo.size.height) { _, h in rowHeights[block.id] = h }
                                    }
                                )
                                .onDrop(
                                    of: [.plainText],
                                    delegate: BlockDropDelegate(
                                        noteID: id,
                                        targetBlockID: block.id,
                                        rowHeight: { rowHeights[block.id] ?? 24 },
                                        dropTarget: $dropTarget,
                                        store: store
                                    )
                                )
                                .contextMenu {
                                    Button("Add Text Below") { insert(.paragraph(), after: block.id) }
                                    Button("Add Todo Below") { insert(NoteBlock(), after: block.id) }
                                    if block.isTodo {
                                        Button("Convert to Text") { store.convertTodoToParagraph(id, block.id) }
                                        Menu("Task Color") {
                                            ForEach(NoteColor.allCases, id: \.self) { color in
                                                Button {
                                                    store.setBlockColor(id, block.id, color: block.color == color ? nil : color)
                                                } label: {
                                                    HStack {
                                                        Text(color.rawValue.capitalized)
                                                        if block.color == color { Image(systemName: "checkmark") }
                                                    }
                                                }
                                            }
                                            if block.color != nil {
                                                Divider()
                                                Button("Default") { store.setBlockColor(id, block.id, color: nil) }
                                            }
                                        }
                                    } else {
                                        Button("Convert to Todo") { store.convertBlockToTodo(id, block.id, text: block.text) }
                                    }
                                    Divider()
                                    Menu("Highlight Line") {
                                        ForEach(NoteColor.allCases, id: \.self) { color in
                                            Button(color.rawValue.capitalized) {
                                                let len = (block.text as NSString).length
                                                guard len > 0 else { return }
                                                activeHighlightColor = color
                                                store.applyHighlight(id, block.id, color: color, in: NSRange(location: 0, length: len))
                                            }
                                        }
                                        Divider()
                                        Button("Remove Highlight") {
                                            let len = (block.text as NSString).length
                                            guard len > 0 else { return }
                                            store.applyHighlight(id, block.id, color: nil, in: NSRange(location: 0, length: len))
                                        }
                                    }
                                    Button("Move Up (⌃⌘↑)") { store.shiftBlock(id, block.id, by: -1) }
                                    Button("Move Down (⌃⌘↓)") { store.shiftBlock(id, block.id, by: 1) }
                                    Divider()
                                    Button("Remove", role: .destructive) { removeBlock(block.id, focusPrevious: false) }
                                }
                        }

                        VStack(alignment: .leading, spacing: 0) {
                            if dropTarget == BlockDropTarget(blockID: nil, after: true) {
                                DropInsertionLine()
                                    .padding(.bottom, 4)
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

                            // Clicking anywhere on the empty sticky canvas focuses the last block.
                            Color.clear
                                .frame(maxWidth: .infinity, minHeight: 24, maxHeight: .infinity)
                                .contentShape(Rectangle())
                                .onTapGesture { focusLastBlock(note) }
                        }
                        .onDrop(
                            of: [.plainText],
                            delegate: BlockEndDropDelegate(
                                noteID: id,
                                dropTarget: $dropTarget,
                                store: store
                            )
                        )
                    }
                    .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .topLeading)
                }
                .onChange(of: focused) { _, target in
                    if let target { scroll.scrollTo(target) }
                }
            }
        }
        .frame(maxHeight: .infinity)
        .background {
            NoteEditingKeyMonitor(
                indent: { direction in
                    guard let target = focused,
                          store.note(id)?.blocks.first(where: { $0.id == target })?.isTodo == true else { return false }
                    store.indentItem(id, target, by: direction)
                    return true
                },
                deleteLine: { editor in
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
                },
                toggleHighlight: {
                    toggleHighlightShortcut()
                },
                shiftBlock: { direction in
                    guard let target = focused else { return false }
                    store.shiftBlock(id, target, by: direction)
                    return true
                }
            )
        }
    }

    @ViewBuilder
    private func blockRow(_ block: NoteBlock) -> some View {
        if block.isTodo {
            todoRow(block)
        } else {
            paragraphRow(block)
        }
    }

    private func paragraphRow(_ block: NoteBlock) -> some View {
        HStack(alignment: .top, spacing: 4) {
            dragHandle(for: block, alwaysSubtle: false)
                .padding(.top, 2)
            blockField(block, prompt: "Write a note… (type [] for a todo)", onReturn: nil)
        }
        .onHover { hovered = $0 ? block.id : (hovered == block.id ? nil : hovered) }
    }

    private func focusLastBlock(_ note: Note) {
        if let lastID = note.blocks.last?.id {
            focused = lastID
        } else {
            insert(.paragraph(), after: nil)
        }
    }

    private func blockField(_ block: NoteBlock, prompt: String, onReturn: (() -> Void)?) -> some View {
        HighlightedBlockEditor(
            blockID: block.id,
            text: block.text,
            highlights: block.activeHighlights,
            prompt: prompt,
            fontSize: textSize,
            isTodo: block.isTodo,
            isCompleted: block.isTodo && block.done,
            isFocused: focused == block.id,
            onChange: { newText, newHighlights in
                if !block.isTodo, let shortcut = parseTodoShortcut(newText) {
                    store.convertBlockToTodo(id, block.id, text: shortcut.rest, done: shortcut.done)
                    DispatchQueue.main.async { focused = block.id }
                    return
                }
                store.updateBlockContent(id, block.id, text: newText, highlights: newHighlights)
            },
            onFocusChange: { isNowFocused in
                if isNowFocused {
                    focused = block.id
                    lastFocused = block.id
                } else if focused == block.id {
                    focused = nil
                    if !highlightPopoverOpen, selectionBlockID == block.id {
                        selectionBlockID = nil
                        selectionRange = NSRange(location: 0, length: 0)
                    }
                }
            },
            onSelectionChange: { range in
                if range.length > 0 {
                    selectionBlockID = block.id
                    selectionRange = range
                } else if selectionBlockID == block.id {
                    selectionBlockID = nil
                    selectionRange = NSRange(location: 0, length: 0)
                }
            },
            onApplyHighlight: { color, range in
                if let color { activeHighlightColor = color }
                store.applyHighlight(id, block.id, color: color, in: range)
            },
            onReturn: onReturn
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Detects markdown checkbox prefixes typed at the start of a paragraph block.
    private func parseTodoShortcut(_ text: String) -> (done: Bool, rest: String)? {
        let prefixes: [(String, Bool)] = [
            ("- [ ] ", false), ("* [ ] ", false), ("[ ] ", false), ("[] ", false),
            ("- [x] ", true),  ("- [X] ", true),  ("* [x] ", true), ("[x] ", true), ("[X] ", true)
        ]
        for (prefix, done) in prefixes where text.hasPrefix(prefix) {
            return (done, String(text.dropFirst(prefix.count)))
        }
        return nil
    }

    private func todoRow(_ item: NoteBlock) -> some View {
        let taskColor = item.color
        let isPopoverOpen = Binding<Bool>(
            get: { taskColorPopoverBlockID == item.id },
            set: { open in taskColorPopoverBlockID = open ? item.id : (taskColorPopoverBlockID == item.id ? nil : taskColorPopoverBlockID) }
        )

        return HStack(alignment: .top, spacing: 6) {
            dragHandle(for: item, alwaysSubtle: true)
                .padding(.top, 2)

            Button { store.toggleTodo(id, item.id) } label: {
                ZStack {
                    Rectangle()
                        .fill(item.done ? (taskColor?.accent ?? Cyber.ink) : Color.clear)
                        .frame(width: max(13, textSize), height: max(13, textSize))
                        .overlay(Rectangle().stroke(
                            item.done ? (taskColor?.accent ?? Cyber.ink) : (taskColor?.accent ?? Cyber.lineStrong),
                            lineWidth: taskColor != nil ? 1.4 : 1.2
                        ))
                    if item.done {
                        Image(systemName: "checkmark")
                            .font(.system(size: max(8, textSize - 4), weight: .medium))
                            .foregroundStyle(Cyber.paper)
                    }
                }
                .padding(.top, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            blockField(item, prompt: "To do…") {
                if item.text.trimmingCharacters(in: .whitespaces).isEmpty {
                    store.convertTodoToParagraph(id, item.id)
                    DispatchQueue.main.async { focused = item.id }
                } else {
                    insert(NoteBlock(), after: item.id)
                }
            }
            .opacity(item.done ? 0.65 : 1)

            if hovered == item.id || taskColorPopoverBlockID == item.id {
                Button {
                    taskColorPopoverBlockID = taskColorPopoverBlockID == item.id ? nil : item.id
                } label: {
                    Rectangle()
                        .fill(taskColor?.accent ?? Color.clear)
                        .frame(width: 9, height: 9)
                        .overlay(Rectangle().stroke(taskColor?.accent ?? Cyber.muted, lineWidth: 1))
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Task color")
                .popover(isPresented: isPopoverOpen, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Task Color")
                            .font(Cyber.mono(10.5))
                            .foregroundStyle(Cyber.muted)
                        TaskColorSwatchRow(selected: taskColor, size: 15) { chosen in
                            store.setBlockColor(id, item.id, color: chosen)
                            taskColorPopoverBlockID = nil
                        }
                    }
                    .padding(10)
                    .background(Cyber.paper)
                }

                Button { removeBlock(item.id, focusPrevious: false) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .regular))
                        .foregroundStyle(Cyber.muted)
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, taskColor != nil ? 3 : 0)
        .padding(.trailing, taskColor != nil ? 4 : 0)
        .padding(.leading, taskColor != nil ? 5 : 0)
        .background {
            if let taskColor {
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(taskColor.accent)
                        .frame(width: 2.5)
                    Rectangle()
                        .fill(taskColor.accent.opacity(0.11))
                }
            }
        }
        .padding(.leading, CGFloat(item.depth) * 14)
        .onHover { hovered = $0 ? item.id : (hovered == item.id ? nil : hovered) }
    }

    private func dragHandle(for block: NoteBlock, alwaysSubtle: Bool) -> some View {
        let isVisible = hovered == block.id || isDragging(block.id)
        return DragGripView(opacity: isVisible ? 0.85 : (alwaysSubtle ? 0.25 : 0.0))
            .help("Drag to move")
            .onDrag {
                dragSession.begin(noteID: id, blockID: block.id)
                return NSItemProvider(object: "tack-block:\(id.uuidString):\(block.id.uuidString)" as NSString)
            } preview: {
                HStack(spacing: 6) {
                    if block.isTodo {
                        Rectangle()
                            .stroke(Cyber.lineStrong, lineWidth: 1.1)
                            .frame(width: 10, height: 10)
                    }
                    Text(block.text.isEmpty ? (block.isTodo ? "To do" : "Text") : block.text)
                        .font(Cyber.font(12.5))
                        .foregroundStyle(Cyber.ink)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(store.note(id)?.color.color ?? Cyber.paper)
                .overlay(Rectangle().stroke(Cyber.ink, lineWidth: 1))
            }
    }

    private func isDragging(_ blockID: UUID) -> Bool {
        dragSession.dragging?.noteID == id && dragSession.dragging?.blockID == blockID
    }

    // MARK: Highlight Actions

    private func applyHighlightToActiveTarget(_ color: NoteColor?) {
        if let color { activeHighlightColor = color }

        if let blockID = selectionBlockID, selectionRange.length > 0 {
            store.applyHighlight(id, blockID, color: color, in: selectionRange)
            return
        }
        guard let blockID = focused ?? lastFocused,
              let block = store.note(id)?.blocks.first(where: { $0.id == blockID }) else { return }
        let len = (block.text as NSString).length
        guard len > 0 else { return }
        store.applyHighlight(id, blockID, color: color, in: NSRange(location: 0, length: len))
    }

    private func toggleHighlightShortcut() -> Bool {
        let targetBlockID: UUID
        let range: NSRange

        if let blockID = selectionBlockID, selectionRange.length > 0 {
            targetBlockID = blockID
            range = selectionRange
        } else if let blockID = focused,
                  let block = store.note(id)?.blocks.first(where: { $0.id == blockID }) {
            let len = (block.text as NSString).length
            guard len > 0 else { return false }
            targetBlockID = blockID
            range = NSRange(location: 0, length: len)
        } else {
            return false
        }

        guard let block = store.note(id)?.blocks.first(where: { $0.id == targetBlockID }) else { return false }
        let alreadyCovered = block.activeHighlights.contains {
            $0.color == activeHighlightColor && $0.start <= range.location && ($0.start + $0.length) >= NSMaxRange(range)
        }
        store.applyHighlight(id, targetBlockID, color: alreadyCovered ? nil : activeHighlightColor, in: range)
        return true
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
            if !inWindow {
                ColorSwatchRow(selected: note.color, size: 12) { color in
                    store.update(id) { $0.color = color }
                }
            }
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
                Text("⌘V or drop images")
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

// MARK: - Drag & Drop Support

private struct BlockDropTarget: Equatable {
    let blockID: UUID?  // nil = append at end
    let after: Bool
}

private struct DragGripView: View {
    let opacity: Double
    @State private var pushedCursor = false

    var body: some View {
        VStack(spacing: 2.5) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: 2.5) {
                    Rectangle().fill(Cyber.ink).frame(width: 2, height: 2)
                    Rectangle().fill(Cyber.ink).frame(width: 2, height: 2)
                }
            }
        }
        .opacity(opacity)
        .frame(width: 14, height: 18)
        .contentShape(Rectangle())
        .onHover { inside in
            if inside && !pushedCursor {
                NSCursor.openHand.push()
                pushedCursor = true
            } else if !inside && pushedCursor {
                NSCursor.pop()
                pushedCursor = false
            }
        }
        .onDisappear {
            if pushedCursor {
                NSCursor.pop()
                pushedCursor = false
            }
        }
    }
}

private struct DropInsertionLine: View {
    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(Cyber.ink)
                .frame(width: 5, height: 5)
            Rectangle()
                .fill(Cyber.ink)
                .frame(height: 1.5)
        }
        .allowsHitTesting(false)
    }
}

private struct BlockDropDelegate: DropDelegate {
    let noteID: UUID
    let targetBlockID: UUID
    let rowHeight: () -> CGFloat
    @Binding var dropTarget: BlockDropTarget?
    let store: NoteStore

    func validateDrop(info: DropInfo) -> Bool {
        BlockDragSession.shared.dragging != nil
    }

    func dropEntered(info: DropInfo) {
        updateTarget(for: info)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        updateTarget(for: info)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        if dropTarget?.blockID == targetBlockID {
            dropTarget = nil
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        defer {
            dropTarget = nil
            BlockDragSession.shared.end()
        }
        guard let dragged = BlockDragSession.shared.dragging else { return false }
        let after = info.location.y > rowHeight() * 0.5
        store.moveBlock(
            from: dragged.noteID,
            blockID: dragged.blockID,
            to: noteID,
            relativeTo: targetBlockID,
            after: after
        )
        return true
    }

    private func updateTarget(for info: DropInfo) {
        guard let dragged = BlockDragSession.shared.dragging else {
            dropTarget = nil
            return
        }
        if dragged.noteID == noteID && dragged.blockID == targetBlockID {
            dropTarget = nil
            return
        }
        let after = info.location.y > rowHeight() * 0.5
        dropTarget = BlockDropTarget(blockID: targetBlockID, after: after)
    }
}

private struct BlockEndDropDelegate: DropDelegate {
    let noteID: UUID
    @Binding var dropTarget: BlockDropTarget?
    let store: NoteStore

    func validateDrop(info: DropInfo) -> Bool {
        BlockDragSession.shared.dragging != nil
    }

    func dropEntered(info: DropInfo) {
        if BlockDragSession.shared.dragging != nil {
            dropTarget = BlockDropTarget(blockID: nil, after: true)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        if BlockDragSession.shared.dragging != nil {
            dropTarget = BlockDropTarget(blockID: nil, after: true)
            return DropProposal(operation: .move)
        }
        return DropProposal(operation: .cancel)
    }

    func dropExited(info: DropInfo) {
        if dropTarget?.blockID == nil {
            dropTarget = nil
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        defer {
            dropTarget = nil
            BlockDragSession.shared.end()
        }
        guard let dragged = BlockDragSession.shared.dragging else { return false }
        store.moveBlock(
            from: dragged.noteID,
            blockID: dragged.blockID,
            to: noteID,
            relativeTo: nil,
            after: true
        )
        return true
    }
}

/// Handle row editing keys before the native field editor processes them.
private struct NoteEditingKeyMonitor: NSViewRepresentable {
    let indent: (Int) -> Bool
    let deleteLine: (NSTextView) -> Bool
    let toggleHighlight: () -> Bool
    let shiftBlock: (Int) -> Bool

    func makeNSView(context: Context) -> KeyMonitorView { KeyMonitorView(frame: .zero) }

    func updateNSView(_ view: KeyMonitorView, context: Context) {
        view.indent = indent
        view.deleteLine = deleteLine
        view.toggleHighlight = toggleHighlight
        view.shiftBlock = shiftBlock
    }

    final class KeyMonitorView: NSView {
        var indent: ((Int) -> Bool)?
        var deleteLine: ((NSTextView) -> Bool)?
        var toggleHighlight: (() -> Bool)?
        var shiftBlock: ((Int) -> Bool)?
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
                case 4 where modifiers == [.command, .shift]: // ⌘⇧H
                    return self.toggleHighlight?() == true ? nil : event
                case 126 where modifiers == [.control, .command]: // ⌃⌘↑
                    return self.shiftBlock?(-1) == true ? nil : event
                case 125 where modifiers == [.control, .command]: // ⌃⌘↓
                    return self.shiftBlock?(1) == true ? nil : event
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

/// Transparent NSView placed behind the pinned window's top bar so dragging any non-interactive
/// header area moves the sticky smoothly across all displays.
private struct WindowDragRegion: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView(frame: .zero) }
    func updateNSView(_ nsView: DragView, context: Context) {}

    final class DragView: NSView {
        override func mouseDown(with event: NSEvent) {
            if let noteWindow = window as? NoteWindow {
                noteWindow.beginDrag(with: event)
            } else {
                super.mouseDown(with: event)
            }
        }
    }
}
