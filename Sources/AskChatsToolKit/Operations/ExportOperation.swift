import AskChatsCore
import Foundation

/// Writes an answer to a file in the export folder. Nothing there is ever replaced.
struct ExportOperation: Sendable {
    let context: ToolContext

    private static let previewRows = 3

    private static let formats: [String: [String]] = [
        "payments": ["xlsx", "csv"], "customers": ["xlsx", "csv", "vcf"], "contacts": ["xlsx", "csv", "vcf"],
        "chat": ["txt", "html"],
    ]

    func run(_ arguments: Arguments) throws -> Reply {
        let what = try arguments.required("what")
        guard let allowed = Self.formats[what] else {
            throw ToolError.usage("what must be payments, customers, contacts or chat.")
        }
        let format = try arguments.string("format")?.lowercased() ?? allowed[0]
        guard allowed.contains(format) else {
            throw ToolError.usage("\(what) can be exported as \(allowed.joined(separator: " or ")).")
        }
        let store = try context.openStore()
        let book = try NumberBook.of(store)
        if what == "chat" { return try chat(store, book, arguments, format: format) }

        let insights = InsightOperations(context: context)
        let table: ExportTable
        var cards: [ContactCard] = []
        var extra: Fields = [:]
        var note = ""
        switch what {
        case "payments":
            let report = try insights.paymentReport(store, book, arguments)
            table = .payments(report)
            extra = ["coverage": InsightOperations.coverage(report), "note": .string(report.note)]
            note = InsightOperations.coverageSentence(report)
        case "customers":
            let list = try insights.customerList(store, book, arguments, limit: .max)
            table = .customers(list.customers)
            cards = list.customers.compactMap(ContactCard.init)
        default:
            cards = try ContactCard.list(store, accounts: context.account(arguments, book).map { [$0] })
            table = .contacts(cards)
        }
        let target = try folder().appendingPathComponent("AskChats \(what) \(timeInName()).\(format)")
        let written: URL
        let rows: Int
        switch format {
        case "vcf":
            written = try VCard.write(cards, to: target)
            rows = cards.count
        default:
            written = try TableFile.write(table, as: format == "csv" ? .csv : .xlsx, to: target, timeZone: context.timeZone)
            rows = table.rows.count
        }
        let preview = table.rows.prefix(Self.previewRows).map { row in JSONValue.array(row.map(cell)) }
        var data = extra
        data["path"] = .string(written.path)
        data["format"] = .string(format)
        data["rows"] = .int(rows)
        data["columns"] = .array(table.columns.map { .string($0) })
        data["untrusted_preview_rows"] = .array(Array(preview))
        let account = try context.account(arguments, book)
        let fresh = Freshness.of(book, account, context)
        data["data_as_of"] = fresh.data
        var summary = "Saved \(rows) row(s) to \(written.path)."
        if format == "vcf", what == "customers", rows < table.rows.count {
            summary += " \(table.rows.count - rows) without a known phone were left out."
        }
        if !note.isEmpty { summary += " \(note)" }
        return Reply(data: data, summary: "\(summary) \(fresh.sentence)")
    }

    private func chat(_ store: ArchiveStore, _ book: NumberBook, _ arguments: Arguments, format: String) throws -> Reply {
        let chats = ChatOperations(context: context)
        let account: AccountID, chat: Chat
        switch try chats.choose(store, book, arguments) {
        case .several(let reply): return reply
        case .one(let number, let found): (account, chat) = (number, found)
        }
        // The name comes from a stranger, so it stays out of the file name.
        let target = try free(try folder(), "AskChats chat \(account.rawValue.suffix(4)) \(timeInName())", format)
        if format == "html" {
            try ChatExporter.writeHTML(store: store, account: account, chatID: chat.id, to: target, timeZone: context.timeZone)
        } else {
            try ChatExporter.writeText(store: store, account: account, chatID: chat.id, to: target, timeZone: context.timeZone)
        }
        let messages = try store.chats(account: account, nameFilter: "").first { $0.chat.id == chat.id }?.messageCount ?? 0
        let fresh = Freshness.of(book, account, context)
        var data: Fields = [
            "path": .string(target.path), "format": .string(format), "messages": .int(messages),
            "number": .string(account.rawValue), "chat_id": .string(chat.id), "data_as_of": fresh.data,
        ]
        data["untrusted_name"] = .untrusted(chat.name, limit: 120)
        return Reply(data: data, summary: "Saved \(messages) message(s) to \(target.path). \(fresh.sentence)")
    }

    private func folder() throws -> URL {
        do {
            try FileManager.default.createDirectory(
                at: context.exports, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch {
            throw ToolError(.failed, "The folder \(context.exports.path) could not be made. Check that Downloads can be written.")
        }
        return context.exports
    }

    /// The chat writer replaces an existing file, so a free name is chosen first.
    private func free(_ folder: URL, _ stem: String, _ ending: String) throws -> URL {
        for attempt in 1...1_000 {
            let name = attempt == 1 ? "\(stem).\(ending)" : "\(stem) \(attempt).\(ending)"
            let url = folder.appendingPathComponent(name)
            if (try? FileManager.default.attributesOfItem(atPath: url.path)) == nil { return url }
        }
        throw ToolError(.failed, "Too many exports with the same name. Move some out of \(folder.path).")
    }

    /// `2026-12-26 1405`.
    private func timeInName() -> String {
        String(context.stamp(context.now()).prefix(16)).replacingOccurrences(of: "T", with: " ")
            .replacingOccurrences(of: ":", with: "")
    }

    private func cell(_ cell: ExportCell) -> JSONValue {
        switch cell {
        case .text(let text): .untrusted(text, limit: 120) ?? .string("")
        case .phone(let phone): .string(phone)
        case .number(let number): .amount(number)
        case .date(let date): .string(context.stamp(date))
        case .empty: .null
        }
    }
}
