import AppKit
import SwiftUI

/// Cybernetic design tokens shared across Boyan's apps (Tasks Desktop, Apostil, Boyan Terminal):
/// ink-on-paper light/dark palette, square boxes, 1px hairlines, 45° diagonal hatching,
/// Berlin Type regular typography, and Source Code Pro for tabular counts/metadata.
enum Cyber {
    // MARK: Adaptive Colors

    static let paperNS = adaptive(light: NSColor(srgbRed: 1.00, green: 1.00, blue: 1.00, alpha: 1),
                                  dark:  NSColor(srgbRed: 0.067, green: 0.067, blue: 0.067, alpha: 1)) // #FFFFFF / #111111
    static let inkNS   = adaptive(light: NSColor(srgbRed: 0.102, green: 0.102, blue: 0.102, alpha: 1),
                                  dark:  NSColor(srgbRed: 0.863, green: 0.863, blue: 0.863, alpha: 1)) // #1A1A1A / #DCDCDC
    static let mutedNS = adaptive(light: NSColor(srgbRed: 0.400, green: 0.400, blue: 0.400, alpha: 1),
                                  dark:  NSColor(srgbRed: 0.639, green: 0.639, blue: 0.639, alpha: 1)) // #666666 / #A3A3A3
    static let bg2NS   = adaptive(light: NSColor(srgbRed: 0.961, green: 0.961, blue: 0.961, alpha: 1),
                                  dark:  NSColor(srgbRed: 0.106, green: 0.106, blue: 0.106, alpha: 1)) // #F5F5F5 / #1B1B1B
    static let bg3NS   = adaptive(light: NSColor(srgbRed: 0.918, green: 0.918, blue: 0.918, alpha: 1),
                                  dark:  NSColor(srgbRed: 0.169, green: 0.169, blue: 0.169, alpha: 1)) // #EAEAEA / #2B2B2B
    static let lineNS  = adaptive(light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.16),
                                  dark:  NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.15))
    static let lineStrongNS = adaptive(light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.42),
                                       dark:  NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.38))
    static let hatchInkNS = adaptive(light: NSColor(srgbRed: 0.690, green: 0.690, blue: 0.690, alpha: 1),
                                     dark:  NSColor(srgbRed: 0.345, green: 0.345, blue: 0.345, alpha: 1)) // #B0B0B0 / #585858
    static let dangerNS = adaptive(light: NSColor(srgbRed: 0.580, green: 0.235, blue: 0.235, alpha: 1),
                                   dark:  NSColor(srgbRed: 0.812, green: 0.545, blue: 0.545, alpha: 1)) // #943C3C / #CF8B8B
    static let greenNS  = adaptive(light: NSColor(srgbRed: 0.239, green: 0.420, blue: 0.278, alpha: 1),
                                   dark:  NSColor(srgbRed: 0.576, green: 0.741, blue: 0.604, alpha: 1)) // #3D6B47 / #93BD9A

    static var paper: Color { Color(nsColor: paperNS) }
    static var ink: Color { Color(nsColor: inkNS) }
    static var muted: Color { Color(nsColor: mutedNS) }
    static var bg2: Color { Color(nsColor: bg2NS) }
    static var bg3: Color { Color(nsColor: bg3NS) }
    static var line: Color { Color(nsColor: lineNS) }
    static var lineStrong: Color { Color(nsColor: lineStrongNS) }
    static var hatchInk: Color { Color(nsColor: hatchInkNS) }
    static var danger: Color { Color(nsColor: dangerNS) }
    static var green: Color { Color(nsColor: greenNS) }

    static func adaptive(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }
    }

    // MARK: Typography

    private static let hasBerlinType: Bool = {
        NSFont(name: "BerlinType-Regular", size: 13) != nil
    }()

    private static let hasSourceCodePro: Bool = {
        NSFont(name: "SourceCodePro-Regular", size: 12) != nil
    }()

    static func font(_ size: CGFloat) -> Font {
        if hasBerlinType {
            return .custom("BerlinType-Regular", size: size)
        }
        return .system(size: size, weight: .regular)
    }

    static func nsFont(_ size: CGFloat) -> NSFont {
        if hasBerlinType, let f = NSFont(name: "BerlinType-Regular", size: size) {
            return f
        }
        return .systemFont(ofSize: size, weight: .regular)
    }

    static func mono(_ size: CGFloat) -> Font {
        if hasSourceCodePro {
            return .custom("SourceCodePro-Regular", size: size)
        }
        return .system(size: size, weight: .regular, design: .monospaced)
    }
}

/// 45° diagonal hairline hatching — the signature Cybernetic accent (matches --hatch in CSS).
struct HatchView: View {
    var spacing: CGFloat = 5
    var lineWidth: CGFloat = 0.75
    var color: Color = Cyber.hatchInk

    var body: some View {
        Canvas { context, size in
            var path = Path()
            let h = size.height
            var x: CGFloat = -h
            while x < size.width + h {
                path.move(to: CGPoint(x: x, y: h))
                path.addLine(to: CGPoint(x: x + h, y: 0))
                x += spacing
            }
            context.stroke(path, with: .color(color), lineWidth: lineWidth)
        }
        .clipped()
    }
}

/// Small square brand mark echoing the Tack Dock icon (square frame + hatched header).
struct TackBrandMark: View {
    var size: CGFloat = 20

    var body: some View {
        VStack(spacing: 0) {
            HatchView(spacing: 3.5, lineWidth: 0.9, color: Cyber.ink)
                .frame(height: size * 0.30)
            Rectangle().fill(Cyber.ink).frame(height: 1.2)
            Spacer(minLength: 0)
        }
        .frame(width: size, height: size)
        .background(Cyber.paper)
        .overlay(Rectangle().stroke(Cyber.ink, lineWidth: 1.4))
    }
}

/// Square hairline button (primary = inverted ink-on-paper, secondary = hairline outline).
struct CyberButton: View {
    let title: String
    var systemImage: String? = nil
    var primary: Bool = false
    var fullWidth: Bool = false
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .regular))
                }
                Text(title)
                    .font(Cyber.font(13))
            }
            .foregroundStyle(primary ? Cyber.paper : Cyber.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(maxWidth: fullWidth ? .infinity : nil, alignment: fullWidth ? .leading : .center)
            .background(
                primary
                    ? (hovered ? Cyber.muted : Cyber.ink)
                    : (hovered ? Cyber.bg2 : Cyber.paper)
            )
            .overlay(
                Rectangle().stroke(
                    primary ? Color.clear : (hovered ? Cyber.lineStrong : Cyber.line),
                    lineWidth: 1
                )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}
