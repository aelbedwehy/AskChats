# OldNumber

**Your WhatsApp number got blocked. The chats don't have to go with it.**

[العربية](README.ar.md) · [Download](https://github.com/aelbedwehy/OldNumber/releases) · macOS 14 or later, Apple silicon and Intel

If you run a business on WhatsApp, you probably have more than one number, and sooner or later one of them gets blocked, lost or replaced. The orders, prices, addresses and promises in those chats go with it.

OldNumber is a Mac app that keeps a copy of those chats on your own Mac, each number separate. When a number is gone, you open the app, pick the old number and read or search its chats.

![OldNumber with invented demo chats](docs/screenshots/main-light.png)

## What it does

- **Finds your numbers.** It lists the WhatsApp sessions already open on the Mac, in browsers and in WhatsApp for Mac.
- **Asks before every backup.** It shows the number and waits for your yes. If another number is signed in by then, it stops without reading anything.
- **Adds only what is new** after the first backup, looks again at the last 30 days for edits, and can remind you every week.
- **Keeps what WhatsApp deletes.** If a message is deleted after a backup, your copy stays. It also gets a "deleted" mark if it was less than 30 days old at the next backup.
- **Searches all your numbers at once**, in Arabic and English.
- **Moves between Macs** with export and import.

Everything stays on the Mac. OldNumber makes no network connections, never sends messages and never marks chats as read.

![Confirming the number before a backup](docs/screenshots/confirm.png)

## Status: early beta

Version 0.1 is new. Finding numbers has been tried on a real Mac. **Backing up has only been tested with invented data**, so check your first backup before you rely on it.

| Where WhatsApp is open | Finds the number | Backs up |
|---|---|---|
| Chrome | Yes | Built, tested with invented data |
| WhatsApp for Mac | Yes, if you are in at least 3 groups (see below) | Built, tested with invented data |
| Brave, Edge, Arc, Vivaldi, Opera | Built, not tried | Built, not tried |
| Safari | Built, not tried. Needs an open WhatsApp tab | Built, not tried |
| Firefox | Built, not tried | Not yet |

WhatsApp for Mac does not say which number it belongs to, so OldNumber works it out from your groups. If it cannot be sure, it shows the number as unknown and will not back it up. Use Chrome for that number instead.

Photos, voice notes and files are listed with their name, type and size, but the files themselves are not saved yet. OldNumber can only copy the chats WhatsApp has synced to that Mac, and it cannot recover chats from a number that was lost before its first backup.

## Install

1. Download the `.dmg` from [Releases](https://github.com/aelbedwehy/OldNumber/releases), open it and drag OldNumber to Applications.
2. Open the app. macOS will say it cannot check it, because the app is not registered with Apple. Click **Done**.
3. Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**. You only do this once.

## First backup

1. Open [web.whatsapp.com](https://web.whatsapp.com) in Chrome and sign in with the number.
2. In Chrome's menu bar, turn on **View > Developer > Allow JavaScript from Apple Events**.
3. In OldNumber, choose the number under **On this Mac** and click **Back Up**.
4. Check the number and approve.

The Chrome setting lets any app that you allow to control Chrome run scripts in its open tabs. Turn it off between backups if you prefer.

## Your data

The archive is one SQLite file in `~/Library/Application Support/OldNumber/`. It is not encrypted, so turn on FileVault. Back up only numbers that are yours or that you have permission to copy, and follow the privacy rules that apply to your customers' messages.

## Build it yourself

You need Swift 6, which comes with recent Xcode Command Line Tools (`xcode-select --install`). Xcode itself is not needed.

```bash
./scripts/test.sh          # tests
./scripts/build-app.sh     # dist/OldNumber.app
./scripts/package.sh       # dist/OldNumber-<version>.dmg
open -n dist/OldNumber.app --args --demo   # invented chats, touches nothing real
```

[docs/DESIGN.md](docs/DESIGN.md) explains the parts and the rules the code must keep.

## License

[MIT](LICENSE). OldNumber uses [GRDB.swift](https://github.com/groue/GRDB.swift).

OldNumber is an independent project. It is not made by, connected to or endorsed by WhatsApp or Meta, and an update to WhatsApp can break it.
