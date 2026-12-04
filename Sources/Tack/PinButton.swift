import SwiftUI

struct PinButton: View {
    let isPinned: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: isPinned ? "pin.fill" : "pin")
                .font(.system(size: 18, weight: .medium))
                .frame(width: 38, height: 36)
                .background(
                    Color.black.opacity(isHovered || isPinned ? 0.16 : 0.07),
                    in: RoundedRectangle(cornerRadius: 5)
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

    var body: some View {
        Image(systemName: systemName)
            .frame(minWidth: 28, minHeight: 28)
            .contentShape(Rectangle())
    }
}
