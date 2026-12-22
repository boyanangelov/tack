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
