import SwiftUI
import ServiceManagement

enum TackSection: String, CaseIterable, Identifiable {
    case stickies, pinned, history
    var id: String { rawValue }

    var title: String {
        switch self {
        case .stickies: return "Stickies"
        case .pinned:   return "Pinned"
        case .history:  return "History"
        }
    }

    var icon: String {
        switch self {
        case .stickies: return "note.text"
        case .pinned:   return "pin"
        case .history:  return "archivebox"
        }
    }
}

/// Shared UI state so menu commands (⌘N, ⇧⌘N, ⌥⌘N, ⌘F) can drive the main window.
@MainActor
final class AppNavigation: ObservableObject {
    static let shared = AppNavigation()
    @Published var section: TackSection = .stickies
    @Published var selected: UUID?
    @Published var showSidebar: Bool = false
    @Published var focusSearchTrigger: Int = 0

    func createNote(
        kind: NoteKind,
        pinned: Bool = false,
        initialText: String = "",
        color: NoteColor? = nil,
        openInEditor: Bool = true,
        openInSeparateWindow: Bool = false
    ) {
        let id = NoteStore.shared.create(kind: kind, pinned: pinned, initialText: initialText, color: color)
        if openInSeparateWindow {
            PinManager.shared.open(id)
        } else if openInEditor {
            if pinned {
                section = .pinned
            } else if section == .history {
                section = .stickies
            }
            selected = id
        }
    }
}

/// The main Tack desktop window: Cybernetic two-pane layout with hairline sidebar and square note grid.
struct MenuContent: View {
    @EnvironmentObject var store: NoteStore
    @ObservedObject private var nav = AppNavigation.shared
    @State private var query = ""
    @State private var launchAtLogin = false
    @State private var loginNeedsApproval = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            if nav.showSidebar {
                sidebar
                    .frame(width: 228)

                Rectangle()
                    .fill(Cyber.line)
                    .frame(width: 1)
            }

            mainPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Cyber.paper)
        .foregroundStyle(Cyber.ink)
        .frame(minWidth: 460, minHeight: 420)
        .onAppear(perform: refreshLoginStatus)
        .onChange(of: nav.focusSearchTrigger) { _, _ in
            nav.showSidebar = true
            nav.selected = nil
            DispatchQueue.main.async { searchFocused = true }
        }
        .animation(.easeOut(duration: 0.14), value: nav.showSidebar)
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand header
            HStack(spacing: 10) {
                TackBrandMark(size: 20)
                Text("Tack")
                    .font(Cyber.font(16))
                    .foregroundStyle(Cyber.ink)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 14)

            // Search box
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(Cyber.muted)
                TextField("Search", text: $query)
                    .textFieldStyle(.plain)
                    .font(Cyber.font(13))
                    .focused($searchFocused)
                    .onChange(of: query) { _, newValue in
                        if !newValue.isEmpty, nav.selected != nil { nav.selected = nil }
                    }
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5))
                            .foregroundStyle(Cyber.muted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(Cyber.paper)
            .overlay(Rectangle().stroke(searchFocused ? Cyber.lineStrong : Cyber.line, lineWidth: 1))
            .padding(.horizontal, 14)
            .padding(.bottom, 14)

            // Navigation items
            VStack(spacing: 2) {
                ForEach(TackSection.allCases) { sec in
                    SidebarNavRow(
                        title: sec.title,
                        icon: sec.icon,
                        count: count(for: sec),
                        isActive: nav.section == sec && nav.selected == nil
                    ) {
                        nav.section = sec
                        nav.selected = nil
                    }
                }
            }
            .padding(.horizontal, 14)

            // Consolidated primary creation split-button
            HStack(spacing: 0) {
                CyberButton(title: "New Sticky", systemImage: "plus", primary: true, fullWidth: true) {
                    nav.createNote(kind: .text, pinned: nav.section == .pinned)
                }

                Rectangle()
                    .fill(Cyber.paper.opacity(0.25))
                    .frame(width: 1)

                Menu {
                    Button("New Sticky (⌘N)") {
                        nav.createNote(kind: .text)
                    }
                    Button("New Checklist (⇧⌘N)") {
                        nav.createNote(kind: .checklist)
                    }
                    Divider()
                    Button("New Separate Sticky (⌥⌘N)") {
                        nav.createNote(kind: .text, openInSeparateWindow: true)
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Cyber.paper)
                        .frame(width: 28, height: 31)
                        .background(Cyber.ink)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More sticky options")
            }
            .padding(.horizontal, 14)
            .padding(.top, 18)

            Spacer(minLength: 12)

            Rectangle()
                .fill(Cyber.line)
                .frame(height: 1)

            // Footer: Launch at login
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Launch at login", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
                    .toggleStyle(.checkbox)
                    .font(Cyber.font(12))
                    .foregroundStyle(Cyber.muted)
                if loginNeedsApproval {
                    Button("Approve in System Settings…") { SMAppService.openSystemSettingsLoginItems() }
                        .buttonStyle(.plain)
                        .font(Cyber.font(11.5))
                        .foregroundStyle(Cyber.ink)
                        .underline()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Cyber.paper)
    }

    // MARK: Main Pane

    @ViewBuilder
    private var mainPane: some View {
        if let selected = nav.selected, store.note(selected) != nil {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    if geo.size.width >= 580 && filtered.count > 1 {
                        NoteListRail(
                            notes: filtered,
                            selectedID: selected,
                            onSelect: { note in
                                nav.selected = note.id
                            }
                        )
                        .frame(width: 210)

                        Rectangle()
                            .fill(Cyber.line)
                            .frame(width: 1)
                    }

                    NoteEditor(id: selected, inWindow: false) {
                        nav.selected = nil
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        } else {
            gridView
        }
    }

    private var filtered: [Note] {
        let base: [Note]
        switch nav.section {
        case .stickies: base = store.active
        case .pinned:   base = store.active.filter(\.pinned)
        case .history:  base = store.archive
        }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return base }
        return base.filter { $0.matches(q) }
    }

    private func count(for sec: TackSection) -> Int {
        switch sec {
        case .stickies: return store.active.count
        case .pinned:   return store.active.filter(\.pinned).count
        case .history:  return store.archive.count
        }
    }

    private var gridView: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(alignment: .center, spacing: 12) {
                Button { nav.showSidebar.toggle() } label: {
                    ActionIcon(systemName: "sidebar.left")
                }
                .buttonStyle(.plain)
                .help(nav.showSidebar ? "Hide Sidebar (⌥⌘S)" : "Show Sidebar (⌥⌘S)")

                HStack(alignment: .lastTextBaseline, spacing: 10) {
                    Text(query.isEmpty ? nav.section.title : "Search")
                        .font(Cyber.font(28))
                        .foregroundStyle(Cyber.ink)
                    Text("\(filtered.count)")
                        .font(Cyber.mono(12))
                        .foregroundStyle(Cyber.muted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .overlay(Capsule().stroke(Cyber.line, lineWidth: 1))
                }

                Spacer()

                if !nav.showSidebar {
                    HStack(spacing: 0) {
                        CyberButton(title: "New Sticky", systemImage: "plus", primary: true) {
                            nav.createNote(kind: .text, pinned: nav.section == .pinned)
                        }

                        Rectangle()
                            .fill(Cyber.paper.opacity(0.25))
                            .frame(width: 1)

                        Menu {
                            Button("New Sticky (⌘N)") {
                                nav.createNote(kind: .text)
                            }
                            Button("New Checklist (⇧⌘N)") {
                                nav.createNote(kind: .checklist)
                            }
                            Divider()
                            Button("New Separate Sticky (⌥⌘N)") {
                                nav.createNote(kind: .text, openInSeparateWindow: true)
                            }
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(Cyber.paper)
                                .frame(width: 26, height: 31)
                                .background(Cyber.ink)
                                .contentShape(Rectangle())
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .help("More sticky options")
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 22)
            .padding(.bottom, 16)

            Rectangle()
                .fill(Cyber.line)
                .frame(height: 1)

            if query.isEmpty && nav.section != .history {
                QuickAddBar(defaultPinned: nav.section == .pinned) { text, isChecklist, pinned, color in
                    nav.createNote(
                        kind: isChecklist ? .checklist : .text,
                        pinned: pinned,
                        initialText: text,
                        color: color,
                        openInEditor: false
                    )
                }
                .padding(.horizontal, 28)
                .padding(.top, 18)
                .padding(.bottom, 4)
            }

            if filtered.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 205, maximum: 280), spacing: 14)],
                        spacing: 14
                    ) {
                        ForEach(filtered) { note in
                            StickyCard(note: note, isArchive: nav.section == .history) {
                                nav.selected = note.id
                            } onDuplicate: { id in
                                nav.section = .stickies
                                nav.selected = id
                            }
                        }
                    }
                    .padding(28)
                }
            }
        }
        .background(Cyber.paper)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            VStack(spacing: 8) {
                Text(emptyMessage)
                    .font(Cyber.font(14))
                    .foregroundStyle(Cyber.muted)
                    .multilineTextAlignment(.center)
                if query.isEmpty && nav.section != .history {
                    CyberButton(
                        title: nav.section == .pinned ? "Pin a new sticky" : "Create a sticky",
                        systemImage: nav.section == .pinned ? "pin" : "plus",
                        primary: true
                    ) {
                        nav.createNote(kind: .text, pinned: nav.section == .pinned)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .overlay(
                Rectangle().strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(Cyber.line)
            )
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(28)
    }

    private var emptyMessage: String {
        if !query.isEmpty { return "No stickies match “\(query)”." }
        switch nav.section {
        case .stickies: return "No stickies yet."
        case .pinned:   return "No pinned stickies yet."
        case .history:  return "Archived stickies show up here."
        }
    }

    // MARK: Login Item

    private func refreshLoginStatus() {
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled || status == .requiresApproval
        loginNeedsApproval = status == .requiresApproval
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Tack: launch at login \(on ? "register" : "unregister") failed: \(error)")
        }
        refreshLoginStatus()
        if loginNeedsApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}

// MARK: - Sidebar Navigation Row

/// Hover draws a hairline box; the active item also gets a hatched right edge (matches Tasks Desktop).
private struct SidebarNavRow: View {
    let title: String
    let icon: String
    let count: Int
    let isActive: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(isActive ? Cyber.ink : Cyber.muted)
                    .frame(width: 16)
                Text(title)
                    .font(Cyber.font(13.5))
                    .foregroundStyle(Cyber.ink)
                Spacer(minLength: 4)
                Text("\(count)")
                    .font(Cyber.mono(11.5))
                    .foregroundStyle(Cyber.muted)
                    .padding(.trailing, isActive ? 14 : 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .trailing) {
                if isActive {
                    HStack(spacing: 0) {
                        Rectangle().fill(Cyber.line).frame(width: 1)
                        HatchView(spacing: 4.5, lineWidth: 0.75)
                            .frame(width: 11)
                    }
                }
            }
            .overlay(
                Rectangle().stroke(
                    (isActive || hovered) ? Cyber.line : Color.clear,
                    lineWidth: 1
                )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

// MARK: - Inline Quick-Add Bar

private struct QuickAddBar: View {
    let defaultPinned: Bool
    let onCreate: (String, Bool, Bool, NoteColor?) -> Void

    @State private var text = ""
    @State private var isChecklist = false
    @State private var pinned = false
    @State private var selectedColor: NoteColor? = nil
    @State private var showColors = false
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isChecklist ? "checklist" : "plus")
                .font(.system(size: 11.5, weight: .regular))
                .foregroundStyle(isFocused ? Cyber.ink : Cyber.muted)
                .frame(width: 16)

            TextField(
                isChecklist ? "Add a quick to-do… (Return to create)" : "Take a quick note… (type [] for a to-do)",
                text: $text
            )
            .textFieldStyle(.plain)
            .font(Cyber.font(13))
            .foregroundStyle(Cyber.ink)
            .focused($isFocused)
            .onChange(of: text) { _, value in
                if !isChecklist {
                    for prefix in ["- [ ] ", "[ ] ", "[] "] where value.hasPrefix(prefix) {
                        isChecklist = true
                        text = String(value.dropFirst(prefix.count))
                        break
                    }
                }
            }
            .onSubmit(submit)

            HStack(spacing: 4) {
                Button { isChecklist.toggle() } label: {
                    Image(systemName: "checklist")
                        .font(.system(size: 11))
                        .foregroundStyle(isChecklist ? Cyber.paper : Cyber.muted)
                        .frame(width: 24, height: 24)
                        .background(isChecklist ? Cyber.ink : Color.clear)
                        .overlay(Rectangle().stroke(isChecklist ? Cyber.ink : Color.clear, lineWidth: 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Start as checklist")

                Button { pinned.toggle() } label: {
                    Image(systemName: pinned ? "pin.fill" : "pin")
                        .font(.system(size: 10.5))
                        .foregroundStyle(pinned ? Cyber.paper : Cyber.muted)
                        .frame(width: 24, height: 24)
                        .background(pinned ? Cyber.ink : Color.clear)
                        .overlay(Rectangle().stroke(pinned ? Cyber.ink : Color.clear, lineWidth: 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(pinned ? "Will add to Pinned" : "Pin new sticky")

                Button { showColors.toggle() } label: {
                    Rectangle()
                        .fill((selectedColor ?? .yellow).accent)
                        .frame(width: 10, height: 10)
                        .padding(2)
                        .background((selectedColor ?? .yellow).color)
                        .overlay(Rectangle().stroke(selectedColor != nil ? Cyber.ink : Cyber.line, lineWidth: 1))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Pick color")
                .popover(isPresented: $showColors, arrowEdge: .bottom) {
                    ColorSwatchRow(selected: selectedColor ?? .yellow, size: 15) { c in
                        selectedColor = c
                        showColors = false
                    }
                    .padding(10)
                    .background(Cyber.paper)
                }

                if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button(action: submit) {
                        Text("Add")
                            .font(Cyber.font(12))
                            .foregroundStyle(Cyber.paper)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Cyber.ink)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(selectedColor?.color ?? Cyber.bg2.opacity(0.6))
        .overlay(Rectangle().stroke(isFocused ? Cyber.lineStrong : Cyber.line, lineWidth: 1))
        .onAppear { pinned = defaultPinned }
        .onChange(of: defaultPinned) { _, newValue in pinned = newValue }
    }

    private func submit() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onCreate(trimmed, isChecklist, pinned, selectedColor)
        text = ""
        isChecklist = false
        selectedColor = nil
        pinned = defaultPinned
    }
}

// MARK: - Master-Detail Sticky Rail

private struct NoteListRail: View {
    let notes: [Note]
    let selectedID: UUID
    let onSelect: (Note) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(notes) { note in
                    NoteRailRow(note: note, isSelected: note.id == selectedID) {
                        onSelect(note)
                    }
                    Rectangle()
                        .fill(Cyber.line)
                        .frame(height: 1)
                }
            }
        }
        .background(Cyber.paper)
    }
}

private struct NoteRailRow: View {
    let note: Note
    let isSelected: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Rectangle()
                    .fill(note.color.accent)
                    .frame(width: isSelected ? 4 : 2)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(note.displayTitle)
                            .font(Cyber.font(13))
                            .foregroundStyle(Cyber.ink)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if note.pinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(Cyber.muted)
                        }
                    }

                    let items = note.nonEmptyItems
                    if !items.isEmpty {
                        let done = items.filter(\.done).count
                        Text("\(done)/\(items.count) done")
                            .font(Cyber.mono(10.5))
                            .foregroundStyle(done == items.count ? Cyber.green : Cyber.muted)
                    } else if note.hasBody {
                        Text(note.body.trimmingCharacters(in: .whitespacesAndNewlines))
                            .font(Cyber.font(11.5))
                            .foregroundStyle(Cyber.muted)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? note.color.color : (hovered ? Cyber.bg2 : Cyber.paper))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

// MARK: - Sticky Card

private struct StickyCard: View {
    @EnvironmentObject var store: NoteStore
    let note: Note
    let isArchive: Bool
    let onOpen: () -> Void
    let onDuplicate: (UUID) -> Void
    @State private var hovered = false

    var body: some View {
        let items = note.nonEmptyItems
        let open = items.filter { !$0.done }
        let both = note.hasBody && note.hasItems
        let preview = note.body.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 0) {
            // Top bar: hatched when pinned, otherwise thin muted color rule
            if note.pinned && !isArchive {
                HatchView(spacing: 4.5, lineWidth: 0.75, color: note.color.accent.opacity(0.65))
                    .frame(height: 7)
                Rectangle().fill(Cyber.line).frame(height: 1)
            } else {
                Rectangle().fill(note.color.accent).frame(height: 2)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(note.displayTitle)
                    .font(Cyber.font(14))
                    .foregroundStyle(Cyber.ink)
                    .lineLimit(1)

                if note.hasBody {
                    Text(preview)
                        .font(Cyber.font(12))
                        .foregroundStyle(Cyber.muted)
                        .lineLimit(both ? 1 : 3)
                }

                if note.hasItems {
                    if open.isEmpty {
                        Text("All done")
                            .font(Cyber.mono(11))
                            .foregroundStyle(Cyber.green)
                    } else {
                        ForEach(open.prefix(note.hasBody ? 2 : 3)) { item in
                            HStack(spacing: 6) {
                                Button {
                                    store.toggleTodo(note.id, item.id)
                                } label: {
                                    Rectangle()
                                        .stroke(item.color?.accent ?? Cyber.lineStrong, lineWidth: item.color != nil ? 1.4 : 1.1)
                                        .frame(width: 10, height: 10)
                                        .padding(2)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help("Mark done")
                                Text(item.text)
                                    .font(Cyber.font(12))
                                    .foregroundStyle(item.color?.accent ?? Cyber.muted)
                                    .lineLimit(1)
                            }
                        }
                    }
                }

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    if !items.isEmpty {
                        Text("\(items.count - open.count)/\(items.count)")
                            .font(Cyber.mono(11))
                            .foregroundStyle(open.isEmpty ? Cyber.green : Cyber.muted)
                    }
                    if !note.images.isEmpty {
                        HStack(spacing: 3) {
                            Image(systemName: "photo").font(.system(size: 10))
                            Text("\(note.images.count)").font(Cyber.mono(11))
                        }
                        .foregroundStyle(Cyber.muted)
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        if isArchive {
                            if hovered {
                                Button { store.setArchived(note.id, false) } label: {
                                    ActionIcon(systemName: "tray.and.arrow.up")
                                }
                                .buttonStyle(.plain)
                                .help("Restore")
                                Button { store.delete(note.id) } label: {
                                    ActionIcon(systemName: "trash", destructive: true)
                                }
                                .buttonStyle(.plain)
                                .help("Delete forever")
                            }
                        } else {
                            if note.pinned || hovered {
                                PinButton(isPinned: note.pinned, compact: true) {
                                    store.update(note.id, touch: false) { $0.pinned.toggle() }
                                }
                            }
                            if hovered {
                                Button { store.setArchived(note.id, true) } label: {
                                    ActionIcon(systemName: "archivebox")
                                }
                                .buttonStyle(.plain)
                                .help("Archive")
                            }
                        }
                    }
                }
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, minHeight: 144, maxHeight: 144, alignment: .topLeading)
        .background(note.color.color)
        .overlay(
            Rectangle().stroke(hovered ? Cyber.lineStrong : Cyber.line, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .help(note.updatedAt.formatted(.relative(presentation: .named)))
        .onHover { hovered = $0 }
        .onTapGesture(perform: onOpen)
        .contextMenu {
            if !isArchive {
                Button(PinManager.shared.isOpen(note.id) ? "Focus Separate Window" : "Open in Separate Window") {
                    PinManager.shared.open(note.id)
                }
                Divider()
            }
            Menu("Color") {
                ForEach(NoteColor.allCases, id: \.self) { c in
                    Button {
                        store.update(note.id) { $0.color = c }
                    } label: {
                        HStack {
                            Text(c.rawValue.capitalized)
                            if note.color == c { Image(systemName: "checkmark") }
                        }
                    }
                }
            }
            Button("Copy as Markdown") { MarkdownExport.copy(note) }
            Button("Paste Markdown") { store.pasteMarkdown(into: note.id) }
            if !isArchive {
                Button(note.pinned ? "Unpin" : "Pin") {
                    store.update(note.id, touch: false) { $0.pinned.toggle() }
                }
                Button("Archive") { store.setArchived(note.id, true) }
            } else {
                Button("Restore") { store.setArchived(note.id, false) }
            }
            Button("Duplicate") {
                if let id = store.duplicate(note.id) { onDuplicate(id) }
            }
            Divider()
            Button("Delete forever", role: .destructive) { store.delete(note.id) }
        }
    }
}
