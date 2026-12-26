import AskChatsCore

/// Which files a sync saves. Pictures and documents by default; voice and video would fill the disk.
enum FileChoice: String, CaseIterable, Sendable {
    case pictures, documents, voice, video

    static let standard: Set<FileChoice> = [.pictures, .documents]

    var kinds: Set<MessageKind> {
        switch self {
        case .pictures: [.image]
        case .documents: [.document]
        case .voice: [.voice, .audio]
        case .video: [.video, .gif]
        }
    }
}

extension Preferences {
    var fileChoices: Set<FileChoice> {
        strings(.files).map { Set($0.compactMap(FileChoice.init(rawValue:))) } ?? FileChoice.standard
    }

    func setFileChoices(_ choices: Set<FileChoice>) {
        set(choices.map(\.rawValue).sorted(), for: .files)
    }

    /// Read at the start of each sync, so a change in Settings counts for the next one.
    var syncSettings: SyncSettings {
        SyncSettings(fileKinds: fileChoices.reduce(into: []) { $0.formUnion($1.kinds) })
    }
}
