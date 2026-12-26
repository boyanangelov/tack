import SwiftUI
import AppKit

/// Muted Cybernetic paper tints for sticky notes in both Light and Dark mode.
/// Keeps all six NoteColor values backwards-compatible with existing notes.json files.
extension NoteColor {
    var nsColor: NSColor {
        switch self {
        case .yellow:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.992, green: 0.980, blue: 0.933, alpha: 1), // warm washi/ochre paper
                dark:  NSColor(srgbRed: 0.125, green: 0.118, blue: 0.094, alpha: 1)
            )
        case .pink:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.988, green: 0.953, blue: 0.953, alpha: 1), // muted rose paper
                dark:  NSColor(srgbRed: 0.133, green: 0.102, blue: 0.106, alpha: 1)
            )
        case .blue:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.949, green: 0.965, blue: 0.988, alpha: 1), // slate blue paper
                dark:  NSColor(srgbRed: 0.098, green: 0.114, blue: 0.137, alpha: 1)
            )
        case .green:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.949, green: 0.976, blue: 0.953, alpha: 1), // sage paper
                dark:  NSColor(srgbRed: 0.098, green: 0.125, blue: 0.106, alpha: 1)
            )
        case .purple:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.969, green: 0.957, blue: 0.988, alpha: 1), // muted plum paper
                dark:  NSColor(srgbRed: 0.122, green: 0.106, blue: 0.137, alpha: 1)
            )
        case .orange:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.992, green: 0.965, blue: 0.937, alpha: 1), // sand paper
                dark:  NSColor(srgbRed: 0.137, green: 0.114, blue: 0.094, alpha: 1)
            )
        }
    }

    /// Muted terminal-inspired accent hue (matching Tasks Desktop's Cybernetic palette) for swatches & edge markers.
    var accentNSColor: NSColor {
        switch self {
        case .yellow:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.490, green: 0.384, blue: 0.110, alpha: 1), // #7D621C
                dark:  NSColor(srgbRed: 0.792, green: 0.706, blue: 0.478, alpha: 1)  // #CAB47A
            )
        case .pink:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.580, green: 0.235, blue: 0.235, alpha: 1), // #943C3C
                dark:  NSColor(srgbRed: 0.812, green: 0.545, blue: 0.545, alpha: 1)  // #CF8B8B
            )
        case .blue:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.216, green: 0.333, blue: 0.510, alpha: 1), // #375582
                dark:  NSColor(srgbRed: 0.561, green: 0.663, blue: 0.812, alpha: 1)  // #8FA9CF
            )
        case .green:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.239, green: 0.420, blue: 0.278, alpha: 1), // #3D6B47
                dark:  NSColor(srgbRed: 0.576, green: 0.741, blue: 0.604, alpha: 1)  // #93BD9A
            )
        case .purple:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.431, green: 0.278, blue: 0.471, alpha: 1), // #6E4778
                dark:  NSColor(srgbRed: 0.733, green: 0.620, blue: 0.773, alpha: 1)  // #BB9EC5
            )
        case .orange:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.580, green: 0.349, blue: 0.165, alpha: 1),
                dark:  NSColor(srgbRed: 0.820, green: 0.624, blue: 0.443, alpha: 1)
            )
        }
    }

    var color: Color { Color(nsColor: nsColor) }
    var accent: Color { Color(nsColor: accentNSColor) }

    /// Translucent highlighter-marker tint for inline text highlights, legible in both Light and Dark mode.
    var highlightNSColor: NSColor {
        switch self {
        case .yellow:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.99, green: 0.87, blue: 0.28, alpha: 0.58),
                dark:  NSColor(srgbRed: 0.76, green: 0.62, blue: 0.14, alpha: 0.44)
            )
        case .pink:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.96, green: 0.62, blue: 0.66, alpha: 0.48),
                dark:  NSColor(srgbRed: 0.76, green: 0.32, blue: 0.38, alpha: 0.44)
            )
        case .blue:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.56, green: 0.78, blue: 0.98, alpha: 0.48),
                dark:  NSColor(srgbRed: 0.24, green: 0.46, blue: 0.76, alpha: 0.46)
            )
        case .green:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.56, green: 0.87, blue: 0.62, alpha: 0.50),
                dark:  NSColor(srgbRed: 0.24, green: 0.56, blue: 0.34, alpha: 0.44)
            )
        case .purple:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.78, green: 0.64, blue: 0.96, alpha: 0.48),
                dark:  NSColor(srgbRed: 0.52, green: 0.34, blue: 0.72, alpha: 0.46)
            )
        case .orange:
            return Cyber.adaptive(
                light: NSColor(srgbRed: 0.99, green: 0.73, blue: 0.44, alpha: 0.52),
                dark:  NSColor(srgbRed: 0.78, green: 0.46, blue: 0.18, alpha: 0.44)
            )
        }
    }

    var highlightColor: Color { Color(nsColor: highlightNSColor) }
}
