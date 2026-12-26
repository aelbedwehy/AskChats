# AskChats

**Ask your AI agent about your business WhatsApp chats, from every number you have.**

[العربية](README.ar.md) · [Download](https://github.com/aelbedwehy/AskChats/releases/latest) · macOS 14 or later, Apple silicon and Intel

A business on WhatsApp often has several numbers: sales, support, coaching. The answers you need are spread over all of them, and when a number gets blocked or replaced, its chats go with it.

AskChats is a Mac app that keeps a copy of those chats on your own Mac, brings each number up to date, and lets an agent such as Claude Code, Codex or Cursor work with them. You ask in plain words:

- "Sync everything, then tell me what is new."
- "Make a table of all payments this month."
- "Export the new customers with their numbers."
- "Never sync this number."

![AskChats with invented demo chats](docs/screenshots/main-light.png)

## What it does

- **Finds your numbers.** It lists every browser on the Mac, every profile in it, and the WhatsApp Mac app.
- **Keeps each number the way you choose:** automatic, ask every time, or never.
- **Gets the latest messages first.** It opens WhatsApp, waits until it has caught up with your phone, then reads.
- **Finds payments.** It saves pictures, reads the words in them on your Mac, and lists InstaPay, Vodafone Cash and bank receipts. A screenshot is not proof that money arrived, so check your account.
- **Lists customers** across numbers: who is new, who paid, who is waiting for a reply.
- **Exports** to Excel, CSV and contact cards.
- **Brings in old chats** that you export from WhatsApp on your phone.
- **Keeps what WhatsApp deletes.** You can delete from the archive yourself, and undo it for 30 days.
- **Updates itself** from this page's releases when it opens.

AskChats only reads. It has no way to send a message, and it never marks chats as read.

## Status: beta

Version 0.2 is new. **Syncing has been tested with invented data only**, so compare your first sync with WhatsApp before you rely on it.

| Where WhatsApp is open | What it needs | Tried with real chats |
|---|---|---|
| Chrome | One click in AskChats and one macOS question | Not yet |
| WhatsApp for Mac | Full Disk Access, and being in at least 3 groups | Not yet |
| Brave, Edge, Arc, Vivaldi, Opera | Like Chrome | Not yet |
| Safari | Its own "Allow JavaScript from Apple Events" setting, which you turn on yourself | Not yet |
| Firefox | **Not in this version.** It needs an add-on that Mozilla has not signed yet | No |

Web browsers hold only recent messages. For older ones, use **Export chat** on the phone and import the file.

## Will my number be banned?

Nobody can promise that it will not. WhatsApp [bans numbers linked to unofficial apps](https://faq.whatsapp.com/1217634902127718), so AskChats never links a number to itself. Your numbers stay linked to WhatsApp's own website or Mac app, and AskChats reads what is already there. That is less risky than an unofficial client, but WhatsApp has not approved it.

## Install

1. Download the `.dmg` from [Releases](https://github.com/aelbedwehy/AskChats/releases/latest), open it and drag AskChats to Applications.
2. Open the app. macOS will say it cannot check it, because the app is not registered with Apple. Click **Done**.
3. Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**. You only do this once.

## Connect your numbers

1. In your browser, open [web.whatsapp.com](https://web.whatsapp.com) and link the number from your phone. For more numbers, use one browser profile for each.
2. Open AskChats. It shows the numbers it found. Press **Set Up Chrome** if it asks.
3. Turn on the numbers to keep up to date, and press **Start**.
4. In **Settings > Agents**, connect your agent.

**Set Up Chrome** closes and reopens Chrome to turn on its "Allow JavaScript from Apple Events" setting. Other apps that you allow to control Chrome could use that setting too. You can undo it in **Settings > Browsers**.

## Your data

- The archive stays in `~/Library/Application Support/AskChats/`. It is not encrypted, so turn on FileVault.
- **What your agent reads goes to the company that runs it**, such as Anthropic or OpenAI. Nothing else leaves the Mac. The app itself contacts only GitHub, for updates.
- An agent can read, search, export and sync the numbers you allowed. Deleting chats and making a number automatic wait for your click in the app.
- Sync only numbers that are yours or that you have permission to copy, and follow the privacy rules that apply to your customers' messages.

## For developers

```bash
./scripts/test.sh          # tests
./scripts/build-app.sh     # dist/AskChats.app
open -n dist/AskChats.app --args --demo   # invented chats, touches nothing real
AskChats.app/Contents/Helpers/askchats help   # the same tools as commands
```

You need Swift 6.2, which comes with recent Xcode Command Line Tools. [docs/DESIGN.md](docs/DESIGN.md) explains the parts and the rules the code must keep.

## License

[MIT](LICENSE). AskChats uses [GRDB.swift](https://github.com/groue/GRDB.swift) and [Sparkle](https://github.com/sparkle-project/Sparkle).

AskChats is an independent project. It is not made by, connected to or endorsed by WhatsApp or Meta, and an update to WhatsApp can break it.
