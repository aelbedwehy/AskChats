# OldNumber design

A native Mac app that finds every WhatsApp signed in on this Mac, backs up the ones the user approves, and lets them read the chats later, even after a number is lost.

## Who it is for

Small businesses that run several WhatsApp numbers. A number gets blocked, lost or replaced, and its chats (orders, prices, addresses, promises) must stay readable afterwards.

## Rules that may not be broken

1. **No backup without a yes.** Every backup needs a `BackupApproval` for the exact number, and `BackupEngine` compares it with the live number before reading anything. The weekly job only asks; it never pulls on its own.
2. **Read-only at the source.** Never open a chat, mark as read, send, or change WhatsApp or browser settings. If a setting is missing, say where it is.
3. **The archive never forgets.** A message deleted or emptied at the source keeps its archived content and gets a "deleted in WhatsApp" mark.
4. **Local only.** No network calls, no analytics. Logs never contain message text or full numbers.
5. **Never save secrets**: no media keys, message secrets, tokens or thumbnails from WhatsApp's data.

## Parts

| Folder | Job |
|---|---|
| `Sources/OldNumberCore/Model` | Shared types and protocols. Changing these affects every part. |
| `Sources/OldNumberCore/Store` | `ArchiveStore`: SQLite through GRDB, merge rules, paging, search. |
| `Sources/OldNumberCore/Transfer` | Export and import. |
| `Sources/OldNumberCore/Discovery` | Finds WhatsApp in browsers and the Mac app, and reads the number. |
| `Sources/OldNumberCore/Pull` | `BackupEngine` and one `SourceReader` per source. |
| `Sources/OldNumber` | SwiftUI app, menu bar item, weekly reminder. |

## Storage

One SQLite file, `~/Library/Application Support/OldNumber/archive.sqlite` (WAL, folder mode 0700), plus `media/`. One archive holds every number. Message identity is account + chat + stanza ID, so running a backup twice adds nothing. Search uses FTS5 with Arabic normalisation (alef, yaa, taa marbuta, tashkeel, tatweel) applied to both the index and the query.

## Merge rules

- Missing: insert. Present: update changed fields, but never replace a value with an empty one.
- Source says deleted, or its text vanished: keep the old kind, text and media, set `isDeletedAtSource`, count in `keptAfterDeletion`.
- An edit replaces the text and keeps the previous version in the `edit` table.
- Same batch again: zero added, zero updated.

## Known facts about the sources (as of December 2026)

- **Chromium tab.** AppleScript `execute ... javascript` runs in an isolated world: IndexedDB is visible, `require` is not. Setting the tab's URL to a percent-encoded `javascript:void(...)` runs in the page's own world, where `require('WAWebSchemaMessage').getMessageTable().bulkGet(ids)` decrypts rows and `require('WAWebDBMessageSerialization').messageFromDbRow(row)` turns them into messages. Results come back through a `data-` attribute that is removed right after. Reading 800 messages per step works well.
- Scripts run through a separate `osascript` process. `NSAppleScript` on a background thread hung forever waiting for Chrome.
- Needs View > Developer > Allow JavaScript from Apple Events. Chrome ignores a scripted click on it, so the user turns it on.
- `localStorage['last-wid-md']` holds the signed-in number. It can also be read from disk in `Local Storage/leveldb` without any setting (origin prefix `_https://web.whatsapp.com\0`, value may be Latin-1 or UTF-16, blocks may be Snappy-compressed).
- Message ID is `<fromMe>_<chat>_<stanza>[_<participant>]`. For media types `body` is a thumbnail; the caption is in `caption`.
- **Mac app.** `~/Library/Group Containers/group.net.whatsapp.WhatsApp.shared/ChatStorage.sqlite`, plain SQLite, dates are seconds since 2001-01-01. Many rows can be repeats of the same stanza. Types: 0 text, 1 image, 2 video, 3 voice, 4 contact, 5 location, 6 group event, 7 link, 8 document, 10 system, 11 gif, 14 deleted, 15 sticker, 46 poll, 59 call. There is no clear "own number" field; the member present in the most groups was the owner. The owner also appears as an `@lid` in almost as many groups.
- People appear as `@c.us`, `@s.whatsapp.net` or `@lid`. Contacts map a lid to a phone.

## Not in version 1

Downloading media from WhatsApp Web, Firefox, Electron wrappers, archive encryption, sending messages.
