import SwiftUI

/// Text that takes its direction and alignment from its first strong character.
struct DirectionalText: View {
    let text: AttributedString
    let direction: TextDirection?
    @Environment(\.layoutDirection) private var surrounding

    init(_ string: String, linksEnabled: Bool = false) {
        text = linksEnabled ? MessageText.linked(string) : AttributedString(string)
        direction = TextDirection(firstStrongIn: string)
    }

    var body: some View {
        Text(text)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.layoutDirection, direction?.layoutDirection ?? surrounding)
    }
}
