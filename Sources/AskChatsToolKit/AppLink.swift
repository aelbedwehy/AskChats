import AskChatsCore
import Foundation

/// Asks the running app, starting it first when the request is worth that.
struct AppLink: Sendable {
    let context: ToolContext

    func request<Answer: Decodable>(
        _ command: AppCommand, _ params: some Encodable, as type: Answer.Type, launching: Bool = true
    ) async throws -> Answer {
        let channel = try await channel(launching: launching)
        let connection = LinkConnection(channel)
        connection.start()
        do {
            let result = try await connection.request(command.rawValue, try JSONValue.encoding(params))
            await connection.close()
            return try result.decoded(as: type)
        } catch {
            await connection.close()
            switch error {
            case LinkError.refused(let reason): throw ToolError(.failed, reason)
            case LinkError.timedOut: throw ToolError(.unreachable, "AskChats did not answer in time. Open the app and try again.")
            case is LinkError: throw ToolError(.unreachable, "The connection to AskChats was lost. Open the app and try again.")
            case is DecodingError:
                throw ToolError(.failed, "AskChats answered in a form this command does not know. Restart the app after an update.")
            default: throw error
            }
        }
    }

    /// Throws `notRunning` only when `launching` is off.
    private func channel(launching: Bool) async throws -> LinkChannel {
        let path = context.folders.link.path
        do {
            return try LinkSocket.channel(to: path)
        } catch LinkError.notRunning where launching {
            try await context.launcher.launch()
            let clock = ContinuousClock()
            let deadline = clock.now + context.launchWait
            while clock.now < deadline {
                try await Task.sleep(for: .milliseconds(200))
                if let channel = try? LinkSocket.channel(to: path) { return channel }
            }
            throw ToolError.unreachable
        }
    }
}

/// For requests without parameters.
struct NoParameters: Codable, Sendable {}
