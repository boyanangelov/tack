import SwiftUI

struct PinButton: View {
    let isPinned: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ActionIcon(systemName: isPinned ? "pin.fill" : "pin")
                .font(.system(size: 16))
                .background(
                    Color.black.opacity(isHovered ? 0.08 : 0),
                    in: RoundedRectangle(cornerRadius: 5)
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(isPinned ? "Unpin from desktop" : "Pin to desktop")
        .accessibilityLabel(isPinned ? "Unpin from desktop" : "Pin to desktop")
    }
}

struct ActionIcon: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .frame(minWidth: 28, minHeight: 28)
            .contentShape(Rectangle())
    }
}
