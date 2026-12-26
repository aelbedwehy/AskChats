import SwiftUI

/// Which files a sync saves.
struct FilesSection: View {
    let preferences: Preferences
    @State private var chosen: Set<FileChoice> = FileChoice.standard

    var body: some View {
        Section(Strings.Files.section) {
            ForEach(FileChoice.allCases, id: \.self) { choice in
                Toggle(title(choice), isOn: isOn(choice))
            }
            Text(Strings.Files.help).font(.callout).foregroundStyle(.secondary)
        }
        .onAppear { chosen = preferences.fileChoices }
    }

    private func title(_ choice: FileChoice) -> String {
        switch choice {
        case .pictures: Strings.Files.pictures
        case .documents: Strings.Files.documents
        case .voice: Strings.Files.voice
        case .video: Strings.Files.video
        }
    }

    private func isOn(_ choice: FileChoice) -> Binding<Bool> {
        Binding(
            get: { chosen.contains(choice) },
            set: { on in
                if on { chosen.insert(choice) } else { chosen.remove(choice) }
                preferences.setFileChoices(chosen)
            })
    }
}
