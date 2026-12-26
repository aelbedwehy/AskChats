import Foundation
import os

/// A WhatsApp tab the Firefox extension reported.
public struct FirefoxTab: Sendable, Equatable {
    /// `nil` when the tab is not signed in, still loading or unloaded.
    public var number: AccountID?
    /// Firefox's cookie store, which tells container tabs apart.
    public var container: String?
    let tab: Int
    let connection: Int
}

/// Whether an add-on has ever called in. A Firefox that had it only needs waiting for.
public struct FirefoxMemory: Sendable {
    let recall: @Sendable () -> Bool
    let remember: @Sendable () -> Void

    public init(recall: @escaping @Sendable () -> Bool, remember: @escaping @Sendable () -> Void) {
        self.recall = recall
        self.remember = remember
    }

    /// Forgotten when the process ends.
    public static func inProcess() -> FirefoxMemory {
        let connected = OSAllocatedUnfairLock(initialState: false)
        return FirefoxMemory(recall: { connected.withLock { $0 } }, remember: { connected.withLock { $0 = true } })
    }

    /// Kept across launches.
    public static let defaults = FirefoxMemory(
        recall: { UserDefaults.standard.bool(forKey: "firefox.addOnConnected") },
        remember: { UserDefaults.standard.set(true, forKey: "firefox.addOnConnected") })
}

/// The extensions connected to the app: one for each Firefox profile that has it.
public actor FirefoxBridge {
    /// The app's bridge: `accept` fills it, discovery and the reader ask it.
    public static let shared = FirefoxBridge(memory: .defaults)

    private var connections: [Int: LinkConnection] = [:]
    private var lastConnection = 0
    private let listTimeout: Duration
    private let callTimeout: Duration

    private let memory: FirefoxMemory

    public init(
        listTimeout: Duration = .seconds(10), callTimeout: Duration = .seconds(150), memory: FirefoxMemory = .inProcess()
    ) {
        self.memory = memory
        self.listTimeout = listTimeout
        self.callTimeout = callTimeout
    }

    public var isConnected: Bool { !connections.isEmpty }
    public nonisolated var hasConnectedBefore: Bool { memory.recall() }

    /// Starts listening to a new caller of the app's socket. A caller that says it is Firefox joins the
    /// bridge and may ask nothing more; every other request goes to `otherwise`.
    @discardableResult
    public nonisolated func accept(
        _ channel: LinkChannel,
        otherwise: @escaping LinkConnection.Handler = { method, _ in
            throw LinkError.refused("Unknown request \(method).")
        }
    ) -> LinkConnection {
        let caller = Caller()
        let connection = LinkConnection(channel) { [self] method, params in
            if caller.isFirefox { throw LinkError.refused("The browser extension cannot ask for anything.") }
            guard method == "hello", params["role"]?.text == "firefox" else {
                return try await otherwise(method, params)
            }
            if let connection = caller.joinAsFirefox() { await add(connection) }
            return .object([:])
        }
        caller.connection = connection
        connection.start()
        Task { await connection.whenClosed { caller.connection = nil } }
        return connection
    }

    /// Adds a connection that has said it is Firefox, until it closes.
    public func add(_ connection: LinkConnection) async {
        memory.remember()
        lastConnection += 1
        let id = lastConnection
        connections[id] = connection
        await connection.whenClosed { Task { await self.remove(id) } }
    }

    private func remove(_ id: Int) { connections[id] = nil }

    /// The WhatsApp tabs of every connected profile. A profile that does not answer has none.
    public func tabs() async -> [FirefoxTab] {
        let timeout = listTimeout
        // Every profile is asked at once, so one that is busy does not add its wait to the others'.
        let questions = connections.map { id, connection in
            Task { (try? await Self.tabs(of: connection, id: id, timeout: timeout)) ?? [] }
        }
        var found: [FirefoxTab] = []
        for question in questions { found += await question.value }
        return found.sorted { ($0.connection, $0.tab) < ($1.connection, $1.tab) }
    }

    /// The page signed in as `account`.
    public func page(for account: AccountID) async throws -> any WhatsAppPage {
        guard isConnected else { throw SourceError.notReady(.needsSetting(FirefoxSetup.extensionSteps)) }
        guard let tab = await tabs().first(where: { $0.number == account }), let page = page(of: tab, account: account)
        else { throw SourceError.notReady(.needsWhatsAppTab) }
        return page
    }

    func page(of tab: FirefoxTab, account: AccountID) -> FirefoxPage? {
        connections[tab.connection].map {
            FirefoxPage(connection: $0, tab: tab.tab, account: account, timeout: callTimeout,
                        listTimeout: listTimeout)
        }
    }

    static func tabs(of connection: LinkConnection, id: Int, timeout: Duration) async throws -> [FirefoxTab] {
        let reply = try await connection.request("pages", timeout: timeout)
        return (reply["pages"]?.list ?? []).compactMap { page in
            guard let tab = page["tab"]?.double.flatMap(Int.init(exactly:)) else { return nil }
            return FirefoxTab(
                number: page["number"]?.text.flatMap(AccountID.init(rawValue:)), container: page["container"]?.text,
                tab: tab, connection: id)
        }
    }
}

/// What is known about one caller. Used by the connection's handler, which has no connection of its own.
private final class Caller: @unchecked Sendable {
    private let lock = NSLock()
    private var held: LinkConnection?
    private var firefox = false

    var connection: LinkConnection? {
        get { lock.withLock { held } }
        set { lock.withLock { held = newValue } }
    }

    var isFirefox: Bool { lock.withLock { firefox } }

    /// The connection, once. It is let go here so that it and its handler do not keep each other alive.
    func joinAsFirefox() -> LinkConnection? {
        lock.withLock {
            firefox = true
            defer { held = nil }
            return held
        }
    }
}
