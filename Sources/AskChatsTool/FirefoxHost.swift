import AskChatsCore
import Darwin

/// `askchats firefox-host`: started by Firefox for the AskChats extension.
enum FirefoxHost {
    /// Returns when Firefox or the app closes, or at once and without a word when the app is not running.
    static func run() {
        // Only the relay may write to Firefox: anything else would break the framing.
        let output = dup(STDOUT_FILENO)
        dup2(open("/dev/null", O_WRONLY), STDOUT_FILENO)
        signal(SIGPIPE, SIG_IGN)
        guard let folders = try? AppFolders.live(), let app = try? LinkSocket.channel(to: folders.link.path) else {
            return
        }
        FirefoxRelay.run(browser: LinkChannel(input: STDIN_FILENO, output: output), app: app)
    }
}
