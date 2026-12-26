import OldNumberCore
import SwiftUI

/// A coloured circle with initials or a symbol. The archive keeps no pictures.
struct Avatar: View {
    let chat: Chat

    var body: some View {
        let color = Theme.Colors.sender(chat.id)
        ZStack {
            Circle().fill(color.opacity(0.18))
            if let symbol {
                Image(systemName: symbol).foregroundStyle(color)
            } else {
                Text(initials).font(.callout.weight(.semibold)).foregroundStyle(color)
            }
        }
        .frame(width: Theme.Size.avatar, height: Theme.Size.avatar)
        .accessibilityHidden(true)
    }

    private var symbol: String? {
        switch chat.kind {
        case .group: "person.2.fill"
        case .channel: "megaphone.fill"
        case .broadcast: "dot.radiowaves.left.and.right"
        case .person, .other: initials.isEmpty ? "person.fill" : nil
        }
    }

    private var initials: String {
        let words = chat.name.split(separator: " ").filter { $0.first?.isLetter == true }
        let letters = words.prefix(2).compactMap(\.first)
        // Two Arabic letters would join into a new shape, so one is enough.
        let isArabic = TextDirection(firstStrongIn: chat.name) == .rightToLeft
        return String(letters.prefix(isArabic ? 1 : 2)).uppercased()
    }
}
