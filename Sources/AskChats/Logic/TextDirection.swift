import SwiftUI

/// Direction of a piece of text, taken from its first strongly directional character.
enum TextDirection: Equatable, Sendable {
    case leftToRight, rightToLeft

    init?(firstStrongIn text: String) {
        for scalar in text.unicodeScalars {
            if let direction = Self.strongDirection(of: scalar) {
                self = direction
                return
            }
        }
        return nil
    }

    var layoutDirection: LayoutDirection {
        self == .rightToLeft ? .rightToLeft : .leftToRight
    }

    private static let rightToLeftBlocks: [ClosedRange<UInt32>] = [
        0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF,
        0x10800...0x10FFF, 0x1E800...0x1EFFF,
    ]

    private static func strongDirection(of scalar: Unicode.Scalar) -> TextDirection? {
        switch scalar.value {
        case 0x200E: return .leftToRight
        case 0x200F, 0x061C: return .rightToLeft
        default: break
        }
        // Digits, punctuation, emoji and combining marks are weak or neutral.
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter:
            let isRightToLeft = rightToLeftBlocks.contains { $0.contains(scalar.value) }
            return isRightToLeft ? .rightToLeft : .leftToRight
        default:
            return nil
        }
    }
}
