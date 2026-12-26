import AskChatsCore
import AskChatsToolKit
import Darwin
import Foundation

// Firefox starts this command for its extension; nothing but the relay may write to it.
switch FirefoxRelay.start(arguments: Array(CommandLine.arguments.dropFirst())) {
case .firefox: FirefoxHost.run(); exit(0)
case .refused: exit(0)
case .other: break
}

let arguments = Array(CommandLine.arguments.dropFirst())
// A reader that stops early, such as `head`, must end the command quietly.
signal(SIGPIPE, SIG_DFL)

let context: ToolContext
do {
    context = try ToolContext.live()
} catch {
    FileHandle.standardError.write(Data("askchats: the AskChats folder could not be opened. Open the app once.\n".utf8))
    exit(1)
}

if arguments.first == "mcp" {
    await MCPServer.serveStandardIO(context: context)
    exit(0)
}
exit(await CommandLineTool.run(
    arguments, context: context,
    output: { FileHandle.standardOutput.write(Data(($0 + "\n").utf8)) },
    errorOutput: { FileHandle.standardError.write(Data(($0 + "\n").utf8)) }))
