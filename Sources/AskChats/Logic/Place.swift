import AskChatsCore

/// One browser profile or app on this Mac, with or without WhatsApp in it.
struct Place: Identifiable, Hashable, Sendable {
    /// The id of the detected source when there is one, else the same form built from the profile.
    var id: String
    /// What WhatsApp is, or would be, here. Made up from the profile when no WhatsApp was found.
    var source: DetectedSource
    var hasWhatsApp: Bool

    var account: AccountID? { source.account }
    var kind: SourceKind { source.kind }

    var title: String { source.profileName ?? source.appName }
    var fullTitle: String { source.title }
}

/// The places of one app.
struct PlaceGroup: Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var places: [Place]

    /// Every installed browser with all its profiles, then the apps WhatsApp was found in.
    static func build(browsers: [InstalledBrowser], sources: [DetectedSource]) -> [PlaceGroup] {
        var remaining = sources
        func take(_ matches: (DetectedSource) -> Bool) -> [DetectedSource] {
            let taken = remaining.filter(matches)
            remaining.removeAll(where: matches)
            return taken
        }

        var groups = browsers.map { browser in
            let kind = kind(of: browser)
            var places: [Place] = []
            for profile in browser.profiles {
                let found = take { source in
                    guard source.kind == kind else { return false }
                    return switch kind {
                    // Safari keeps its profiles to itself, so all its numbers belong to the one entry.
                    case .safari: true
                    // The editions share their profiles, so the bundle ID does not tell them apart.
                    case .firefox: source.profileID == profile.id
                    default: source.bundleID == browser.bundleID && source.profileID == profile.id
                    }
                }
                if found.isEmpty {
                    places.append(empty(browser, profile, kind: kind))
                } else {
                    places += found.map { Place(id: $0.id, source: named($0, profile, kind: kind), hasWhatsApp: true) }
                }
            }
            // A number only the Firefox extension can name has no profile folder.
            places += take { $0.kind == kind && (kind == .firefox || $0.bundleID == browser.bundleID) }
                .map { Place(id: $0.id, source: $0, hasWhatsApp: true) }
            return PlaceGroup(id: browser.bundleID, title: browser.name, places: places)
        }.filter { !$0.places.isEmpty }

        for source in remaining {
            let place = Place(id: source.id, source: source, hasWhatsApp: true)
            if let index = groups.firstIndex(where: { $0.title == source.appName }) {
                groups[index].places.append(place)
            } else {
                groups.append(PlaceGroup(id: "app:\(source.appName)", title: source.appName, places: [place]))
            }
        }
        return groups
    }

    private static func kind(of browser: InstalledBrowser) -> SourceKind {
        if browser.bundleID == BrowserApp.safari.bundleID { return .safari }
        return ChromiumBrowser.known.contains { $0.bundleID == browser.bundleID } ? .chromiumBrowser : .firefox
    }

    private static func named(_ source: DetectedSource, _ profile: BrowserProfile, kind: SourceKind) -> DetectedSource {
        guard kind != .safari else { return source }
        var copy = source
        copy.profileName = profile.name
        return copy
    }

    private static func empty(_ browser: InstalledBrowser, _ profile: BrowserProfile, kind: SourceKind) -> Place {
        let id = "\(kind == .firefox ? "org.mozilla.firefox" : browser.bundleID)/\(profile.id)"
        let source = DetectedSource(
            id: id, kind: kind, appName: browser.name, bundleID: browser.bundleID,
            profileID: kind == .safari ? nil : profile.id, profileName: kind == .safari ? nil : profile.name,
            account: profile.account, readiness: .needsWhatsAppTab)
        return Place(id: id, source: source, hasWhatsApp: profile.hasWhatsApp)
    }
}
