import SwiftUI
import AppKit

extension NoteColor {
    var nsColor: NSColor {
        switch self {
        case .yellow: return NSColor(srgbRed: 1.00, green: 0.95, blue: 0.62, alpha: 1)
        case .pink:   return NSColor(srgbRed: 1.00, green: 0.80, blue: 0.86, alpha: 1)
        case .blue:   return NSColor(srgbRed: 0.76, green: 0.89, blue: 1.00, alpha: 1)
        case .green:  return NSColor(srgbRed: 0.80, green: 0.95, blue: 0.78, alpha: 1)
        case .purple: return NSColor(srgbRed: 0.88, green: 0.82, blue: 1.00, alpha: 1)
        case .orange: return NSColor(srgbRed: 1.00, green: 0.86, blue: 0.70, alpha: 1)
        }
    }
    var color: Color { Color(nsColor: nsColor) }
}
