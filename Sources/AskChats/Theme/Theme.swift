import AppKit
import SwiftUI

/// Colours, spacing, radii and sizes. WhatsApp green is used only for own messages and the main action.
enum Theme {
    enum Colors {
        static let accent = dynamic(light: 0x128C4A, dark: 0x25A95E)
        static let ownBubble = dynamic(light: 0xD8F5CE, dark: 0x0B4F40)
        static let otherBubble = dynamic(light: 0xFFFFFF, dark: 0x2A2C2F)
        static let conversationBackground = dynamic(light: 0xF1EEE9, dark: 0x17181A)
        static let bubbleBorder = Color(nsColor: .separatorColor)
        static let quoteBar = dynamic(light: 0x128C4A, dark: 0x35C77B)
        static let quoteFill = Color.primary.opacity(0.06)
        static let deletedMark = dynamic(light: 0x8A5A00, dark: 0xE0B060)
        static let highlight = dynamic(light: 0xE8A100, dark: 0xF2B632)
        static let demoBadge = dynamic(light: 0x7A4FBF, dark: 0xB794F4)

        private static let senderPalette = [
            dynamic(light: 0x0B6E99, dark: 0x6CC4E8), dynamic(light: 0x9B3F8E, dark: 0xE39BD8),
            dynamic(light: 0xA8501C, dark: 0xF0A778), dynamic(light: 0x4A5DB5, dark: 0xA5B4F5),
            dynamic(light: 0x2F7D32, dark: 0x8FD694), dynamic(light: 0xB23A48, dark: 0xF29AA5),
        ]

        /// The same person keeps the same colour between launches.
        static func sender(_ key: String) -> Color {
            let sum = key.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 10_007 }
            return senderPalette[sum % senderPalette.count]
        }

        private static func dynamic(light: UInt32, dark: UInt32) -> Color {
            Color(nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                return NSColor(hex: isDark ? dark : light)
            })
        }
    }

    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let small: CGFloat = 6
        static let bubble: CGFloat = 11
    }

    enum Size {
        static let avatar: CGFloat = 34
        static let bubbleMaxWidth: CGFloat = 540
        static let bubbleWidthFraction: CGFloat = 0.76
        static let sheetWidth: CGFloat = 440
        static let settingsWidth: CGFloat = 520
        static let settingsScrollHeight: CGFloat = 560
        static let mainWindow = CGSize(width: 1180, height: 760)
        static let mainWindowMinimum = CGSize(width: 900, height: 560)
        static let emojiFont: CGFloat = 36
        static let phoneFont: CGFloat = 34
        static let statusProgress: CGFloat = 160
        static let firstRunWidth: CGFloat = 580
        static let firstRunSymbol: CGFloat = 36
        static let importWidth: CGFloat = 560
        static let importListHeight: CGFloat = 420
    }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1
        )
    }
}
