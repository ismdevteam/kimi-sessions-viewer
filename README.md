# Kimi Sessions Viewer

A simple, read-only web viewer for your **Kimi Code CLI** chat sessions.  
Open one HTML file in your browser, pick your `~/.kimi-code` folder, and instantly browse everything you talked about with Kimi — no uploading, no server, no internet needed after the page loads.

![Kimi Sessions Viewer Screenshot](screenshot.png)

## What this tool does

Imagine you have a big box of letters (your Kimi chats). This viewer is like a tidy bookshelf: it takes those letters out of the box and shows them in a clean list. You can:

- See all your sessions on the left.
- Click one to read the whole conversation on the right.
- Search for a word across every session at once.
- Jump to the first, last, previous, or next message.
- Copy one message or the whole chat with one click.

It is **read-only**, which means it only looks at your chats — it never changes or deletes them.

## Features

- 📂 **Load your whole `~/.kimi-code` folder** — reads `session_index.jsonl`, each session's `state.json`, and the agent `wire.jsonl` files automatically.
- 📄 **Or load files one by one** — pick `wire.jsonl` / `state.json` / `session_index.jsonl` files manually.
- 🔍 **Global search** — find text across all session titles and messages.
- 🔎 **In-chat search** — case-sensitive search inside the current session (min 3 letters).
- 🧭 **Message navigation** — Top / Prev / Next / Bottom buttons, plus arrow keys (↑ ↓).
- 🔗 **Bookmarkable URLs** – the address bar updates with `?session=<id>&message=N` so you can share or reload an exact session and message.
- 📋 **Copy** — copy the current message or the entire session transcript.
- 🧠 **Show thinking & tool blocks** — toggle hidden AI thinking steps and tool calls.
- ⚙️ **Show system messages** — reveal injected system reminders if you want to see them.
- 💾 **Auto-restore** — remembers the last loaded folder/files in IndexedDB so your sessions come back on the next visit.
- ⚡ **Zero-click auto-load** — if you place the HTML file inside `~/.kimi-code`, Firefox can open it and load sessions automatically.
- 🌙 **Dark mode** — easy on the eyes.
- 🔒 **Private** — everything stays on your computer; no data is sent anywhere.

## Requirements

- Any modern browser: Firefox, Chrome, Edge, Brave, Safari.
- The sessions are stored by the Kimi Code CLI in `~/.kimi-code` on your computer.
- No server, no build step, no extra programs needed.

## Getting Started

### 1. Install Kimi Code CLI

You need the Kimi command-line tool first. Open a terminal and run the official installer from Kimi:

```bash
curl -fsSL https://code.kimi.ai/kimi-code/install.sh | bash
```

Official download page: [https://code.kimi.ai/kimi-code/install.sh](https://code.kimi.ai/kimi-code/install.sh)

After installing, restart your terminal (or run `source ~/.bashrc` / `source ~/.zshrc`) and check it works:

```bash
kimi --version
```

### 2. Open the viewer

You have two options:

#### Option A: Use the hosted version (recommended)
Open: **[https://ismdevteam.github.io/kimi-sessions-viewer/](https://ismdevteam.github.io/kimi-sessions-viewer/)**

Nothing to download — it runs right in your browser.

#### Option B: Run locally
1. Download `kimi-sessions-viewer.html` from this repository.
2. Double-click it, or open it in your browser: `File → Open File → kimi-sessions-viewer.html`.

### 3. Load your sessions

Click the **📂 Load ~/.kimi-code folder** button and select your `~/.kimi-code` folder (it usually lives in your home directory).

The viewer will read your sessions and show them in the left panel. Click any session to read it.

**Tip:** After the first load, the viewer remembers the files in IndexedDB, so the next time you open it your sessions come back automatically.

## Usage

### Left panel (session list)

- Lists all your Kimi sessions, newest first.
- Click a session to open it.
- Type in the **global search** box to filter the list.

### Right panel (messages)

- Read the conversation.
- Click **↑ Prev** and **↓ Next** (or press the Up/Down arrow keys) to move between messages.
- Click **⤒ Top** or **⤓ Bottom** to jump to the first or last message.
- Click **📋 Copy Msg** to copy the message you are on.
- Click **📚 Copy All** to copy the whole session.

### Searching inside a session

1. Type a word in the in-chat search box (right panel).
2. Wait a moment — the search needs at least 3 letters.
3. Use **←** and **→** to jump between matches.

### Show hidden parts

- **show system** — shows system/injected messages that are normally hidden.
- **show tools** — shows tool calls and results; click them to expand.

### Bookmarking

- The address bar updates with `?session=<id>&message=N` when you select a session or message.
- Copy the URL or reload the page — the viewer will restore the exact session and message.

## Keyboard Shortcuts

| Action | Key |
|--------|-----|
| Previous message | ↑ (Up Arrow) |
| Next message | ↓ (Down Arrow) |

Shortcuts work when you are not typing in a search box.

## Tools included

This repository includes two helper scripts in the `tools/` folder.

### `tools/install.sh`

This is the **official Kimi Code CLI installer** for Linux and macOS, taken from the Kimi website. It downloads the correct binary for your computer, puts it in `~/.kimi-code/bin`, and adds it to your shell PATH.

You can run it directly from the official link:

```bash
curl -fsSL https://code.kimi.ai/kimi-code/install.sh | bash
```

Or run the copy inside this repository:

```bash
bash tools/install.sh
```

### `tools/uninstall.sh`

This is our own **complete uninstaller** for the Kimi Code CLI. It removes everything the official installer added:

- The `kimi` binary and its backup (`~/.kimi-code/bin/kimi` and `kimi.bak`).
- The PATH line that install.sh added to your shell config file (`.bashrc`, `.zshrc`, etc.).
- The region marker file.
- Your whole Kimi data folder (`~/.kimi-code`) including config, credentials, and sessions.

Run it to fully purge Kimi Code CLI from your system:

```bash
bash tools/uninstall.sh
```

If you want to keep your chat history and settings, add `--keep-data`:

```bash
bash tools/uninstall.sh --keep-data
```

**Warning:** Without `--keep-data`, this deletes every session, config file, and credential stored by Kimi Code CLI.

## Under the Hood

- **Single HTML file** — all HTML, CSS, and JavaScript are inside `kimi-sessions-viewer.html`.
- **Browser File API** — reads files directly from your computer.
- **IndexedDB** — stores a snapshot of the loaded files so they reappear next time.
- **Read-only** — the viewer never writes to `~/.kimi-code`.

## Troubleshooting

### "No sessions loaded yet"

Make sure you selected the `~/.kimi-code` folder, not a subfolder like `~/.kimi-code/sessions`.

### Auto-restore does not work

Some browsers clear IndexedDB in private/incognito mode. Use a normal browser window, or load the folder again.

### Folder picker does not show files

The folder picker uses the browser's directory API. It works best in Firefox and Chromium-based browsers. If it fails, use **📄 Load files** and pick `wire.jsonl` files manually.

## Contributing

Issues and pull requests are welcome. If you find a bug or have an idea, please open an issue.

## License

**GPLv3** — see the [LICENSE](LICENSE) file for details.

## Acknowledgments

- [Kimi](https://kimi.ai/) — for the Kimi Code CLI and the great AI conversations.
- Built with plain HTML/CSS/JS — no external libraries.

---

*Made for Kimi Code CLI users who want a simple, private way to read their session history.*
