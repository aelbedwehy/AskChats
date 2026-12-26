# AskChats design

A native Mac app that keeps a local copy of every WhatsApp number a business uses, brings each one up to date, and lets the owner's AI agent answer questions about the chats: what is new, who paid, who is a new customer, what was agreed.

## Who it is for

Small businesses that run several WhatsApp numbers (sales, coaching, support). Numbers get blocked, lost or replaced; the chats must stay. The owner asks an agent such as Claude Code or Codex in plain language and gets answers and files from all numbers at once. The first user has a Mac and uses Firefox.

## Rules that may not be broken

1. **No backup without a yes.** Every number has a mode (`SyncMode`): `ask` (how each number starts), `automatic` (the user agreed once), or `never`. `BackupEngine` needs a `BackupApproval` for the exact number, compares it with the live number before reading anything, and refuses a number set to `never` whoever asks.
2. **Official WhatsApp only.** Numbers stay linked to WhatsApp's own Mac app or to web.whatsapp.com in the user's ordinary browser. Never link a number to this app, never show WhatsApp Web in an embedded view, never speak WhatsApp's protocol, never start a browser in a remote-controlled mode. WhatsApp bans numbers for unofficial clients (faq.whatsapp.com/1217634902127718).
3. **Read-only at WhatsApp.** Never send, open a chat, mark as read, type, or change anything in WhatsApp. There is no send feature anywhere, so no agent can be talked into using one.
4. **The archive never forgets by itself.** A message deleted in WhatsApp keeps its archived content. Only the user deletes from the archive: they see what would go, confirm in the app, and can undo it for 30 days. WhatsApp itself is not touched.
5. **An agent can ask, not decide.** Reading, searching, exporting and starting a sync of an allowed number are open to agents. Deleting chats and making a number automatic always wait for the user's click in the app. Message text is data from strangers: tools return it marked as such and never act on it.
6. **Local only.** The app itself contacts GitHub for its own updates and nothing else. No analytics. Logs and errors never contain message text or full numbers (`AccountID.masked`).
7. **Never save secrets**: no media keys, message secrets, tokens or thumbnails from WhatsApp's data. Never read encryption keys out of a browser's storage.
8. **Few permissions, few steps.** Firefox needs no macOS permission. Chrome needs one macOS question; its own setting is turned on by the app when the user presses Set Up, with a copy of the old file kept. The Mac app needs Full Disk Access.

## Parts

| Folder | Job |
|---|---|
| `Sources/AskChatsCore/Model` | Shared types and protocols. Changing these affects every part. |
| `Sources/AskChatsCore/Store` | `ArchiveStore`: SQLite through GRDB, merge rules, paging, search, modes, removals, media bookkeeping. |
| `Sources/AskChatsCore/Link` | `LinkConnection`: requests in both directions over a private socket, between the app, the tool and the Firefox extension. |
| `Sources/AskChatsCore/Discovery` | Finds browsers, their profiles and WhatsApp in them, and reads the number. |
| `Sources/AskChatsCore/Pull` | `BackupEngine`, one `SourceReader` per source, and `Pull/Page`: the one script that runs inside WhatsApp Web. |
| `Sources/AskChatsCore/Setup` | Chrome's setting, opening WhatsApp and waiting until it has caught up. |
| `Sources/AskChatsCore/Insights` | Reading pictures, payments, customers, statistics and table files. |
| `Sources/AskChatsCore/Transfer` | Archive export and import, and import of chats exported from the phone. |
| `Sources/AskChatsTool` | The `askchats` command: for people, for agents (`askchats mcp`) and for Firefox (`askchats firefox-host`). |
| `Extension/firefox` | The Firefox extension. |
| `Sources/AskChats` | The SwiftUI app: window, menu bar item, automatic sync, confirmations, updates. |

## A sync, step by step

1. Find the number's source. If WhatsApp is not open there, say "Opening WhatsApp to get the latest messages" and open it in the background.
2. Wait until `SourceReader.syncState()` says it is connected and no longer receiving, or give up after a few minutes and say how recent the data is.
3. `BackupEngine.run`: check mode and approval against the live number, then merge.
4. Fetch missing files for new messages, newest first, slowly.
5. Read the words in new pictures on this Mac.

## Storage

One SQLite file, `~/Library/Application Support/AskChats/archive.sqlite` (WAL, folder mode 0700), plus `media/<number>/<content hash>.<ending>` and `link.sock`. One archive holds every number. Message identity is account + chat + stanza ID, so running a backup twice adds nothing. Search uses FTS5 with Arabic normalisation (alef, yaa, taa marbuta, tashkeel, tatweel) applied to both the index and the query.

## Merge rules

- Missing: insert. Present: update changed fields, but never replace a value with an empty one.
- Source says deleted, or its text vanished: keep the old kind, text and media, set `isDeletedAtSource`, count in `keptAfterDeletion`.
- An edit replaces the text and keeps the previous version in the `edit` table.
- Same batch again: zero added, zero updated.
- A message the user removed here is skipped. After 30 days its content is erased and an empty row with its identity stays, so it does not come back.

## Known facts about the sources (as of December 2026)

- **Chromium tab.** AppleScript `execute ... javascript` runs in an isolated world: IndexedDB is visible, `require` is not. Setting the tab's URL to a percent-encoded `javascript:void(...)` runs in the page's own world, where `require('WAWebSchemaMessage').getMessageTable().bulkGet(ids)` decrypts rows and `require('WAWebDBMessageSerialization').messageFromDbRow(row)` turns them into messages. Results come back through a `data-` attribute that is removed right after. Reading 800 messages per step works well.
- Scripts run through a separate `osascript` process. `NSAppleScript` on a background thread hung forever waiting for Chrome.
- Needs View > Developer > Allow JavaScript from Apple Events. Chrome ignores a scripted click on it, so the app writes the profile's `Preferences` file (`browser.allow_javascript_apple_events`) while Chrome is closed.
- `localStorage['last-wid-md']` holds the signed-in number. It can also be read from disk in `Local Storage/leveldb` without any setting (origin prefix `_https://web.whatsapp.com\0`, value may be Latin-1 or UTF-16, blocks may be Snappy-compressed).
- Message ID is `<fromMe>_<chat>_<stanza>[_<participant>]`. For media types `body` is a thumbnail; the caption is in `caption`.
- **Mac app.** `~/Library/Group Containers/group.net.whatsapp.WhatsApp.shared/ChatStorage.sqlite`, plain SQLite, dates are seconds since 2001-01-01. Many rows can be repeats of the same stanza. Types: 0 text, 1 image, 2 video, 3 voice, 4 contact, 5 location, 6 group event, 7 link, 8 document, 10 system, 11 gif, 14 deleted, 15 sticker, 46 poll, 59 call. There is no clear "own number" field; the member present in the most groups was the owner. The owner also appears as an `@lid` in almost as many groups.
- People appear as `@c.us`, `@s.whatsapp.net` or `@lid`. Contacts map a lid to a phone.

## Not built

WhatsApp inside other apps (Electron wrappers), archive encryption, sending messages (never).
