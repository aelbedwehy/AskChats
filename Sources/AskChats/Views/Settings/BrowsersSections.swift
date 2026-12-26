import AskChatsCore
import SwiftUI

/// Undo for Chrome's setting, and where Firefox stands.
struct BrowsersSections: View {
    let model: AppModel

    private var places: PlacesModel { model.places }

    var body: some View {
        Section(Strings.Browsers.chromiumSection) {
            if places.browsersAllowing.isEmpty {
                note(Strings.Browsers.none)
            }
            ForEach(places.browsersAllowing) { browser in
                LabeledContent {
                    if places.restarting == browser.id {
                        ProgressView().controlSize(.small)
                    } else {
                        Button(Strings.Browsers.turnOff) { Task { await places.turnOffChromium(browser.id) } }
                            .disabled(places.restarting != nil)
                            .help(Strings.Browsers.turnOffHelp(browser.title))
                            .accessibilityLabel("\(Strings.Browsers.turnOff) \(browser.title)")
                    }
                } label: {
                    Text(browser.title)
                    Text(Strings.Browsers.allowed(browser.places.map(\.title).joined(separator: ", ")))
                    Text(Strings.Browsers.turnOffHelp(browser.title))
                }
            }
            if let problem = places.problem {
                note(problem.message)
            }
        }
        Section(Strings.Browsers.firefoxSection) {
            LabeledContent(
                Strings.Browsers.helper,
                value: places.firefox.helperInstalled ? Strings.Browsers.installed : Strings.Browsers.notInstalled)
            LabeledContent(
                Strings.Browsers.addOn,
                value: places.firefox.connected ? Strings.Setup.firefoxConnected : Strings.Setup.firefoxNotConnected)
            if places.firefox.helperInstalled {
                Button(Strings.Browsers.removeHelper) { Task { await places.removeFirefoxHelper() } }
            }
        }
        .task {
            while !Task.isCancelled {
                await places.refreshFirefox()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
