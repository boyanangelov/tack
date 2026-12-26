import SwiftUI

struct PinButton: View {
    let isPinned: Bool
    var compact: Bool = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: isPinned ? "pin.fill" : "pin")
                .font(.system(size: compact ? 11 : 12, weight: .regular))
                .foregroundStyle(isPinned ? Cyber.paper : Cyber.ink)
                .frame(width: compact ? 26 : 28, height: compact ? 26 : 28)
                .background(isPinned ? Cyber.ink : (isHovered ? Cyber.bg2 : Color.clear))
                .overlay(
                    Rectangle().stroke(
                        isPinned ? Cyber.ink : (isHovered ? Cyber.lineStrong : Cyber.line),
                        lineWidth: 1
                    )
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(isPinned ? "Unpin from desktop" : "Pin to desktop")
        .accessibilityLabel(isPinned ? "Unpin from desktop" : "Pin to desktop")
    }
}

struct ActionIcon: View {
    let systemName: String
    var destructive: Bool = false
    @State private var isHovered = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 11.5, weight: .regular))
            .foregroundStyle(destructive ? Cyber.danger : Cyber.ink)
            .frame(width: 26, height: 26)
            .background(isHovered ? Cyber.bg2 : Color.clear)
            .overlay(
                Rectangle().stroke(isHovered ? Cyber.lineStrong : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }
}

/// Row of square visual color swatches for picking a sticky's paper tint.
struct ColorSwatchRow: View {
    let selected: NoteColor
    var size: CGFloat = 14
    let onSelect: (NoteColor) -> Void

    var body: some View {
        HStack(spacing: 5) {
            ForEach(NoteColor.allCases, id: \.self) { color in
                let isSelected = color == selected
                Button { onSelect(color) } label: {
                    Rectangle()
                        .fill(color.accent)
                        .frame(width: size, height: size)
                        .padding(2)
                        .background(color.color)
                        .overlay(
                            Rectangle().stroke(
                                isSelected ? Cyber.ink : Cyber.line,
                                lineWidth: isSelected ? 1.5 : 1
                            )
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(color.rawValue.capitalized)
                .accessibilityLabel(color.rawValue.capitalized)
            }
        }
    }
}

/// Compact square swatch button that opens a visual color picker popover.
struct ColorSwatchPopoverButton: View {
    let selected: NoteColor
    @Binding var isPresented: Bool
    let onSelect: (NoteColor) -> Void
    @State private var isHovered = false

    var body: some View {
        Button { isPresented.toggle() } label: {
            Rectangle()
                .fill(selected.accent)
                .frame(width: 11, height: 11)
                .padding(2)
                .background(selected.color)
                .overlay(Rectangle().stroke(Cyber.lineStrong, lineWidth: 1))
                .frame(width: 26, height: 26)
                .background(isHovered ? Cyber.bg2 : Color.clear)
                .overlay(Rectangle().stroke(isHovered ? Cyber.lineStrong : Color.clear, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Sticky color")
        .accessibilityLabel("Sticky color")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            ColorSwatchRow(selected: selected, size: 16) { color in
                onSelect(color)
                isPresented = false
            }
            .padding(10)
            .background(Cyber.paper)
        }
    }
}

/// Row of square highlighter swatches plus a clear-highlight button.
struct HighlightSwatchRow: View {
    var active: NoteColor? = nil
    var size: CGFloat = 14
    let onSelect: (NoteColor?) -> Void

    var body: some View {
        HStack(spacing: 5) {
            ForEach(NoteColor.allCases, id: \.self) { color in
                let isSelected = color == active
                Button { onSelect(color) } label: {
                    Rectangle()
                        .fill(color.highlightColor)
                        .frame(width: size, height: size)
                        .overlay(
                            Rectangle().stroke(
                                isSelected ? Cyber.ink : color.accent.opacity(0.75),
                                lineWidth: isSelected ? 1.5 : 1
                            )
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Highlight \(color.rawValue)")
                .accessibilityLabel("Highlight \(color.rawValue)")
            }

            Button { onSelect(nil) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: max(8, size - 5), weight: .medium))
                    .foregroundStyle(Cyber.muted)
                    .frame(width: size, height: size)
                    .overlay(Rectangle().stroke(Cyber.line, lineWidth: 1))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Remove highlight")
            .accessibilityLabel("Remove highlight")
        }
    }
}

/// Compact toolbar highlighter button with a color indicator bar and swatch popover.
struct HighlightPopoverButton: View {
    let activeColor: NoteColor
    @Binding var isPresented: Bool
    let onSelect: (NoteColor?) -> Void
    @State private var isHovered = false

    var body: some View {
        Button { isPresented.toggle() } label: {
            VStack(spacing: 1) {
                Image(systemName: "highlighter")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(Cyber.ink)
                Rectangle()
                    .fill(activeColor.accent)
                    .frame(width: 13, height: 2.5)
            }
            .frame(width: 26, height: 26)
            .background(isHovered ? Cyber.bg2 : Color.clear)
            .overlay(Rectangle().stroke(isHovered ? Cyber.lineStrong : Color.clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Highlight text (⌘⇧H)")
        .accessibilityLabel("Highlight text")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Highlight")
                    .font(Cyber.mono(10.5))
                    .foregroundStyle(Cyber.muted)
                HighlightSwatchRow(active: activeColor, size: 16) { color in
                    onSelect(color)
                    isPresented = false
                }
            }
            .padding(10)
            .background(Cyber.paper)
        }
    }
}

/// Row of square accent color swatches plus a clear/default button for individual task recoloring.
struct TaskColorSwatchRow: View {
    let selected: NoteColor?
    var size: CGFloat = 14
    let onSelect: (NoteColor?) -> Void

    var body: some View {
        HStack(spacing: 5) {
            ForEach(NoteColor.allCases, id: \.self) { color in
                let isSelected = color == selected
                Button { onSelect(isSelected ? nil : color) } label: {
                    Rectangle()
                        .fill(color.accent)
                        .frame(width: size, height: size)
                        .padding(2)
                        .background(color.color)
                        .overlay(
                            Rectangle().stroke(
                                isSelected ? Cyber.ink : Cyber.line,
                                lineWidth: isSelected ? 1.5 : 1
                            )
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(color.rawValue.capitalized)
                .accessibilityLabel(color.rawValue.capitalized)
            }

            Button { onSelect(nil) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: max(8, size - 5), weight: .medium))
                    .foregroundStyle(Cyber.muted)
                    .frame(width: size + 4, height: size + 4)
                    .overlay(Rectangle().stroke(Cyber.line, lineWidth: 1))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Default task color")
            .accessibilityLabel("Default task color")
        }
    }
}
